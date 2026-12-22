begin;
create function public.partner_statement(p_project uuid,p_partner uuid,p_to date) returns table(entry_id uuid,date date,description text,kind text,debit text,credit text)
language plpgsql stable security invoker set search_path='' as $$
begin
 if not public.has_permission('report',p_project) then raise exception 'Report permission denied';end if;
 return query
 select v.entry_id,v.date,v.description,v.kind,v.debit::text,v.credit::text from (
 select i.entry_id,e.date,'فاتورة '||i.reference description,i.kind,
 case when i.kind='sale' then i.net+i.tax else 0 end debit,case when i.kind='purchase' then i.net+i.tax else 0 end credit
 from public.invoices i join public.journal_entries e on e.id=i.entry_id
 where i.project_id=p_project and i.partner_id=p_partner and e.status='posted' and e.date<=p_to
 union all
 select p.entry_id,e.date,e.description,i.kind,case when i.kind='purchase' then p.amount else 0 end,case when i.kind='sale' then p.amount else 0 end
 from public.invoice_payments p join public.invoices i on i.id=p.invoice_id join public.journal_entries e on e.id=p.entry_id join public.journal_entries original on original.id=i.entry_id
 where p.project_id=p_project and i.partner_id=p_partner and e.status='posted' and original.status='posted' and e.date<=p_to
 ) v order by v.date,v.entry_id;
end $$;
create function public.invoice_aging(p_project uuid,p_as_of date) returns table(invoice_id uuid,partner_id uuid,partner_name text,reference text,kind text,due_date date,total text,paid text,outstanding text,age_days integer,bucket text)
language plpgsql stable security invoker set search_path='' as $$
begin
 if not public.has_permission('report',p_project) then raise exception 'Report permission denied';end if;
 return query
 select i.id,i.partner_id,partner.name,i.reference,i.kind,i.due_date,(i.net+i.tax)::text,coalesce(pay.amount,0)::text,(i.net+i.tax-coalesce(pay.amount,0))::text,greatest(p_as_of-i.due_date,0),case when i.due_date>=p_as_of then 'current' when p_as_of-i.due_date<=30 then '1-30' when p_as_of-i.due_date<=60 then '31-60' when p_as_of-i.due_date<=90 then '61-90' else '90+' end
 from public.invoices i join public.partners partner on partner.id=i.partner_id join public.journal_entries e on e.id=i.entry_id
 left join lateral(select sum(p.amount) amount from public.invoice_payments p join public.journal_entries pe on pe.id=p.entry_id where p.invoice_id=i.id and pe.status='posted' and pe.date<=p_as_of) pay on true
 where i.project_id=p_project and e.status='posted' and e.date<=p_as_of and i.net+i.tax-coalesce(pay.amount,0)>0 order by i.due_date,i.reference,i.id;
end $$;
revoke all on function public.partner_statement(uuid,uuid,date),public.invoice_aging(uuid,date) from public,anon;
grant execute on function public.partner_statement(uuid,uuid,date),public.invoice_aging(uuid,date) to authenticated;
commit;
