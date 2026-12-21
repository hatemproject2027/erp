begin;
create table public.inventory_sale_returns(entry_id uuid primary key references public.journal_entries(id),original_entry_id uuid not null references public.journal_entries(id),project_id uuid not null references public.projects(id),voided boolean not null default false);
create unique index one_active_full_sale_return on public.inventory_sale_returns(original_entry_id) where not voided;
alter table public.inventory_sale_returns enable row level security;
revoke all on public.inventory_sale_returns from public,anon,authenticated;
grant select on public.inventory_sale_returns to authenticated;
create policy project_read on public.inventory_sale_returns for select to authenticated using(public.erp_role_for(project_id) is not null);
create function public.save_full_sale_return(p_id uuid,p_original uuid,p_date date,p_description text) returns uuid language plpgsql security definer set search_path='' as $$
declare original public.journal_entries;intent public.inventory_intents;lines jsonb;
begin
 select * into original from public.journal_entries where id=p_original;
 if not found or original.status<>'posted' or not public.has_permission('draft',original.project_id) then raise exception 'Posted sale required and permission denied otherwise';end if;
 perform 1 from public.projects where id=original.project_id for update;
 select * into original from public.journal_entries where id=p_original for update;
 if original.status<>'posted' or p_date<original.date then raise exception 'Return date cannot precede posted sale';end if;
 select * into intent from public.inventory_intents where entry_id=p_original and direction='out';
 if not found or not exists(select 1 from public.journal_lines l join public.accounts a on a.id=l.account_id where l.entry_id=p_original and a.category='revenue' and l.credit>0) then raise exception 'Original entry is not an inventory sale';end if;
 if exists(select 1 from public.inventory_sale_returns where original_entry_id=p_original and not voided) then raise exception 'Full return already exists';end if;
 if exists(select 1 from public.inventory_sale_returns where entry_id=p_original) then raise exception 'Cannot return a return';end if;
 select jsonb_agg(jsonb_build_object('account_id',account_id,'debit',credit::text,'credit',debit::text)) into lines from public.journal_lines where entry_id=p_original;
 perform public.save_journal(original.project_id,p_id,p_date,p_description,lines,0);
 insert into public.inventory_intents values(p_id,original.project_id,intent.item_id,'in',intent.quantity,intent.value);
 insert into public.inventory_sale_returns(entry_id,original_entry_id,project_id) values(p_id,p_original,original.project_id);
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(original.project_id,auth.uid(),'full_sale_return_draft',p_id,jsonb_build_object('original_entry',p_original));
 return p_id;
end $$;
create function public.protect_sale_returns() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if old.status='posted' and new.status<>'posted' and exists(select 1 from public.inventory_sale_returns where original_entry_id=new.id and not voided) then raise exception 'Delete or reverse linked return before changing original sale';end if;
 if new.status='posted' and exists(select 1 from public.inventory_sale_returns r join public.journal_entries e on e.id=r.original_entry_id where r.entry_id=new.id and (r.voided or e.status<>'posted')) then raise exception 'Original sale must remain posted';end if;
 if new.status='deleted' then update public.inventory_sale_returns set voided=true where entry_id=new.id;end if;
 return new;
end $$;
create trigger protect_return_relationship before update of status on public.journal_entries for each row execute function public.protect_sale_returns();
revoke all on function public.save_full_sale_return(uuid,uuid,date,text),public.protect_sale_returns() from public,anon,authenticated;
grant execute on function public.save_full_sale_return(uuid,uuid,date,text) to authenticated;
commit;
