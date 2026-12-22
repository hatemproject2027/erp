begin;
create table public.invoice_payments(entry_id uuid primary key references public.journal_entries(id),invoice_id uuid not null references public.invoices(id),project_id uuid not null references public.projects(id),amount numeric(18,2) not null check(amount>0),cash_account uuid not null references public.accounts(id));
alter table public.invoice_payments enable row level security;
revoke all on public.invoice_payments from public,anon,authenticated;
grant select on public.invoice_payments to authenticated;
create policy project_read on public.invoice_payments for select to authenticated using(public.erp_role_for(project_id) is not null);
create function public.save_invoice_payment(p_id uuid,p_invoice uuid,p_date date,p_amount text,p_cash_account uuid,p_description text) returns uuid language plpgsql security definer set search_path='' as $$
declare invoice public.invoices;original public.journal_entries;control uuid;v numeric;paid numeric;lines jsonb;
begin
 select * into invoice from public.invoices where id=p_invoice;
 if not found or not public.has_permission('draft',invoice.project_id) then raise exception 'Permission denied or invoice not found';end if;
 perform 1 from public.projects where id=invoice.project_id for update;
 select * into original from public.journal_entries where id=invoice.entry_id;
 if original.status<>'posted' or p_date<original.date then raise exception 'Posted invoice and valid payment date required';end if;
 if p_amount is null or p_amount !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 v:=p_amount::numeric;if v<=0 then raise exception 'Positive payment required';end if;
 select coalesce(sum(p.amount),0) into paid from public.invoice_payments p join public.journal_entries e on e.id=p.entry_id where p.invoice_id=p_invoice and e.status='posted';
 if v>invoice.net+invoice.tax-paid then raise exception 'Payment exceeds invoice outstanding';end if;
 if not exists(select 1 from public.accounts where id=p_cash_account and project_id=invoice.project_id and active and code in ('1710','1720')) then raise exception 'Select project cash or bank account';end if;
 select l.account_id into control from public.journal_lines l join public.accounts a on a.id=l.account_id where l.entry_id=invoice.entry_id and a.category=case when invoice.kind='sale' then 'asset' else 'liability' end order by l.id limit 1;
 if control is null or control=p_cash_account then raise exception 'Invalid control or settlement account';end if;
 lines:=jsonb_build_array(jsonb_build_object('account_id',p_cash_account,'debit',case when invoice.kind='sale' then v::text else '0' end,'credit',case when invoice.kind='purchase' then v::text else '0' end),jsonb_build_object('account_id',control,'debit',case when invoice.kind='purchase' then v::text else '0' end,'credit',case when invoice.kind='sale' then v::text else '0' end));
 perform public.save_journal(invoice.project_id,p_id,p_date,p_description,lines,0);
 insert into public.invoice_payments values(p_id,p_invoice,invoice.project_id,v,p_cash_account);
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(invoice.project_id,auth.uid(),'payment_draft',p_id,jsonb_build_object('invoice',p_invoice,'amount',v::text));return p_id;
end $$;
create function public.validate_invoice_settlement() returns trigger language plpgsql security definer set search_path='' as $$
declare payment public.invoice_payments;invoice public.invoices;paid numeric;original public.journal_entries;
begin
 if old.status='posted' and new.status<>'posted' and exists(select 1 from public.invoices i join public.invoice_payments p on p.invoice_id=i.id join public.journal_entries e on e.id=p.entry_id where i.entry_id=new.id and e.status<>'deleted') then raise exception 'Remove linked payment drafts or reverse payments before changing invoice';end if;
 select * into payment from public.invoice_payments where entry_id=new.id;
 if found and new.status='posted' and old.status<>'posted' then
 select * into invoice from public.invoices where id=payment.invoice_id;
 select * into original from public.journal_entries where id=invoice.entry_id;
 if original.status<>'posted' or new.date<original.date then raise exception 'Original invoice must remain posted';end if;
 select coalesce(sum(p.amount),0) into paid from public.invoice_payments p join public.journal_entries e on e.id=p.entry_id where p.invoice_id=invoice.id and e.status='posted' and p.entry_id<>new.id;
 if paid+payment.amount>invoice.net+invoice.tax then raise exception 'Concurrent payment exceeds outstanding invoice balance';end if;
 end if;return new;
end $$;
create trigger validate_invoice_payment before update of status on public.journal_entries for each row execute function public.validate_invoice_settlement();
create or replace function public.protect_invoice_lines() returns trigger language plpgsql security definer set search_path='' as $$ begin
if exists(select 1 from public.invoices where entry_id=old.entry_id) or exists(select 1 from public.invoice_payments where entry_id=old.entry_id) then raise exception 'Invoice and payment lines are immutable; recreate the draft';end if;
if tg_op='DELETE' then return old;else return new;end if;end $$;
create view public.invoice_balances with(security_invoker=true) as select i.id,i.project_id,i.entry_id,i.kind,i.reference,partner.name partner_name,i.net::text net,i.tax::text tax,(i.net+i.tax)::text total,i.due_date,e.date,e.status,coalesce(pay.paid,0)::text paid,(i.net+i.tax-coalesce(pay.paid,0))::text outstanding,case when e.status<>'posted' then e.status when coalesce(pay.paid,0)>=i.net+i.tax then 'paid' when i.due_date<current_date then 'overdue' when coalesce(pay.paid,0)>0 then 'partial' else 'unpaid' end payment_status from public.invoices i join public.partners partner on partner.id=i.partner_id join public.journal_entries e on e.id=i.entry_id left join lateral (select sum(p.amount) paid from public.invoice_payments p join public.journal_entries pe on pe.id=p.entry_id where p.invoice_id=i.id and pe.status='posted') pay on true where e.status<>'deleted';
grant select on public.invoice_balances to authenticated;
revoke all on function public.save_invoice_payment(uuid,uuid,date,text,uuid,text),public.validate_invoice_settlement() from public,anon,authenticated;
grant execute on function public.save_invoice_payment(uuid,uuid,date,text,uuid,text) to authenticated;
commit;
