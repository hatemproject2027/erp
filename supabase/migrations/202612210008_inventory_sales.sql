begin;
alter table public.journal_lines add column item_id uuid;
alter table public.journal_lines add column quantity numeric(18,3);
alter table public.journal_lines add column unit_price numeric(18,2);
alter table public.journal_lines add column unit_type text;
alter table public.journal_lines add foreign key(item_id,project_id) references public.inventory_items(id,project_id);
create function public.save_inventory_priced(p_project uuid,p_id uuid,p_item uuid,p_operation text,p_quantity text,p_unit_price text,p_date date,p_description text,p_stock_account uuid,p_contra_account uuid,p_revenue_account uuid default null) returns uuid language plpgsql security definer set search_path='' as $$
declare q numeric;price numeric;total numeric;item public.inventory_items;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 if p_operation not in ('purchase','sale','issue') then raise exception 'Invalid operation';end if;
 if p_quantity is null or p_quantity !~ '^[0-9]{1,15}([.][0-9]{1,3})?$' then raise exception 'Invalid quantity precision';end if;
 if p_unit_price is null or p_unit_price !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid price precision';end if;
 q:=p_quantity::numeric;price:=p_unit_price::numeric;total:=round(q*price,2);
 if q<=0 or (p_operation<>'issue' and total<=0) then raise exception 'Positive quantity and price required';end if;
 perform 1 from public.projects where id=p_project for update;
 select * into item from public.inventory_items where id=p_item and project_id=p_project for update;
 if not found then raise exception 'Invalid item';end if;
 if not exists(select 1 from public.accounts where id=p_stock_account and project_id=p_project and active and category='asset') then raise exception 'Inventory account must be an active asset account';end if;
 if p_operation='sale' then
 if not exists(select 1 from public.accounts where id=p_revenue_account and project_id=p_project and active and category='revenue') then raise exception 'Select an active revenue account';end if;
 if not exists(select 1 from public.accounts where id=p_contra_account and project_id=p_project and active and category='asset') then raise exception 'Select a cash, bank or receivable account';end if;
 -- Cost account is the project cost-of-activity account, distinct from settlement.
 if not exists(select 1 from public.accounts where project_id=p_project and code='5110' and active and category='expense') then raise exception 'Cost account 5110 required';end if;
 perform public.save_inventory_draft(p_project,p_id,p_item,'out',p_quantity,'0',p_date,p_description,p_stock_account,(select id from public.accounts where project_id=p_project and code='5110'));
 insert into public.journal_lines(entry_id,project_id,account_id,debit,credit,item_id,quantity,unit_price,unit_type) values
 (p_id,p_project,p_contra_account,total,0,p_item,q,price,item.unit),(p_id,p_project,p_revenue_account,0,total,p_item,q,price,item.unit);
 else
 perform public.save_inventory_draft(p_project,p_id,p_item,case when p_operation='purchase' then 'in' else 'out' end,p_quantity,total::text,p_date,p_description,p_stock_account,p_contra_account);
 end if;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'priced_inventory_draft',p_id,jsonb_build_object('operation',p_operation,'quantity',q::text,'unit_price',price::text,'total',total::text));
 return p_id;
end $$;
create view public.inventory_item_card with(security_invoker=true) as select m.id,m.project_id,m.item_id,m.entry_id,e.entry_no,e.date,e.description,m.quantity::text quantity,m.value::text value,m.reversed_at,m.created_at from public.inventory_movements m join public.journal_entries e on e.id=m.entry_id;
grant select on public.inventory_item_card to authenticated;
revoke all on function public.save_inventory_priced(uuid,uuid,uuid,text,text,text,date,text,uuid,uuid,uuid) from public,anon;
grant execute on function public.save_inventory_priced(uuid,uuid,uuid,text,text,text,date,text,uuid,uuid,uuid) to authenticated;
create or replace function public.save_inventory_draft(p_project uuid,p_id uuid,p_item uuid,p_direction text,p_quantity text,p_value text,p_date date,p_description text,p_stock_account uuid,p_contra_account uuid) returns uuid language plpgsql security definer set search_path='' as $$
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
 update public.journal_lines set item_id=p_item,quantity=q,unit_price=round(v/q,2),unit_type=item.unit where entry_id=p_id and account_id=p_stock_account;
 insert into public.inventory_intents values(p_id,p_project,p_item,p_direction,q,v);
 return p_id;
end $$;
commit;
