begin;
create table public.inventory_items(id uuid primary key default gen_random_uuid(),project_id uuid not null references public.projects(id),name text not null check(length(trim(name))>0),unit text not null check(length(trim(unit))>0),quantity numeric(18,3) not null default 0 check(quantity>=0),value numeric(18,2) not null default 0 check(value>=0),unique(id,project_id));
create table public.inventory_intents(entry_id uuid primary key references public.journal_entries(id),project_id uuid not null,item_id uuid not null,direction text not null check(direction in ('in','out')),quantity numeric(18,3) not null check(quantity>0),value numeric(18,2) not null check(value>0),foreign key(item_id,project_id) references public.inventory_items(id,project_id),foreign key(entry_id,project_id) references public.journal_entries(id,project_id));
create table public.inventory_movements(id bigint generated always as identity primary key,entry_id uuid not null references public.journal_entries(id),project_id uuid not null,item_id uuid not null,quantity numeric(18,3) not null,value numeric(18,2) not null,reversed_at timestamptz,created_at timestamptz not null default now(),foreign key(item_id,project_id) references public.inventory_items(id,project_id));
create unique index inventory_active_entry on public.inventory_movements(entry_id) where reversed_at is null;
do $$ declare t text;begin foreach t in array array['inventory_items','inventory_intents','inventory_movements'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select on public.%I to authenticated',t);execute format('create policy project_read on public.%I for select to authenticated using(public.erp_role_for(project_id) is not null)',t);end loop;end $$;
create function public.create_inventory_item(p_project uuid,p_name text,p_unit text) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 insert into public.inventory_items(project_id,name,unit) values(p_project,trim(p_name),trim(p_unit)) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'create_item',result,jsonb_build_object('name',p_name,'unit',p_unit));return result;
end $$;
create function public.save_inventory_draft(p_project uuid,p_id uuid,p_item uuid,p_direction text,p_quantity text,p_value text,p_date date,p_description text,p_stock_account uuid,p_contra_account uuid) returns uuid language plpgsql security definer set search_path='' as $$
declare item public.inventory_items;q numeric;v numeric;debit_account uuid;credit_account uuid;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 if exists(select 1 from public.journal_entries where id=p_id) then raise exception 'Draft already exists';end if;
 select * into item from public.inventory_items where id=p_item and project_id=p_project for update;
 if not found then raise exception 'Invalid item';end if;
 if p_quantity is null or p_quantity !~ '^[0-9]{1,15}([.][0-9]{1,3})?$' then raise exception 'Invalid quantity precision';end if;
 q:=p_quantity::numeric;if q<=0 then raise exception 'Quantity must be positive';end if;
 if p_direction='in' then
 if p_value is null or p_value !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid value precision';end if;
 v:=p_value::numeric;debit_account:=p_stock_account;credit_account:=p_contra_account;
 elsif p_direction='out' then
 if q>item.quantity then raise exception 'Insufficient stock';end if;
 v:=case when q=item.quantity then item.value else round(item.value*q/item.quantity,2) end;debit_account:=p_contra_account;credit_account:=p_stock_account;
 else raise exception 'Invalid direction';end if;
 if v<=0 or p_stock_account=p_contra_account then raise exception 'Positive value and distinct accounts required';end if;
 perform public.save_journal(p_project,p_id,p_date,p_description,jsonb_build_array(jsonb_build_object('account_id',debit_account,'debit',v::text,'credit','0'),jsonb_build_object('account_id',credit_account,'debit','0','credit',v::text)),0);
 insert into public.inventory_intents values(p_id,p_project,p_item,p_direction,q,v);
 return p_id;
end $$;
create function public.apply_inventory_posting() returns trigger language plpgsql security definer set search_path='' as $$
declare intent public.inventory_intents;item public.inventory_items;movement public.inventory_movements;q numeric;v numeric;expected numeric;
begin
 select * into intent from public.inventory_intents where entry_id=new.id;if not found then return new;end if;
 select * into item from public.inventory_items where id=intent.item_id for update;
 if old.status<>'posted' and new.status='posted' then
 q:=intent.quantity;v:=intent.value;
 if intent.direction='out' then
 if q>item.quantity then raise exception 'Insufficient stock';end if;
 expected:=case when q=item.quantity then item.value else round(item.value*q/item.quantity,2) end;
 if expected<>v then raise exception 'Average cost changed: recreate the stock draft';end if;
 q:=-q;v:=-v;
 end if;
 update public.inventory_items set quantity=quantity+q,value=value+v where id=item.id;
 insert into public.inventory_movements(entry_id,project_id,item_id,quantity,value) values(new.id,new.project_id,item.id,q,v);
 elsif old.status='posted' and new.status<>'posted' then
 select * into movement from public.inventory_movements where entry_id=new.id and reversed_at is null;
 if not found or movement.id<>(select max(id) from public.inventory_movements where item_id=item.id and reversed_at is null) then raise exception 'Reverse later item movements first';end if;
 update public.inventory_items set quantity=quantity-movement.quantity,value=value-movement.value where id=item.id;
 update public.inventory_movements set reversed_at=now() where id=movement.id;
 end if;
 return new;
end $$;
create trigger inventory_posting after update of status on public.journal_entries for each row execute function public.apply_inventory_posting();
create function public.protect_stock_lines() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if exists(select 1 from public.inventory_intents where entry_id=old.entry_id) then raise exception 'Stock-linked lines cannot be edited; recreate the draft';end if;return old;end $$;
create trigger immutable_stock_lines before delete or update on public.journal_lines for each row execute function public.protect_stock_lines();
create view public.inventory_item_balances with(security_invoker=true) as select id,project_id,name,unit,quantity::text quantity,value::text value from public.inventory_items;
grant select on public.inventory_item_balances to authenticated;
revoke all on function public.create_inventory_item(uuid,text,text),public.save_inventory_draft(uuid,uuid,uuid,text,text,text,date,text,uuid,uuid),public.apply_inventory_posting(),public.protect_stock_lines() from public,anon,authenticated;
grant execute on function public.create_inventory_item(uuid,text,text),public.save_inventory_draft(uuid,uuid,uuid,text,text,text,date,text,uuid,uuid) to authenticated;
commit;
