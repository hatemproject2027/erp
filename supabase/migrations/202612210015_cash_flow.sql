begin;
alter table public.accounts add column cash_flow text check(cash_flow in ('operating','investing','financing'));
create function public.set_account_cash_flow(p_account uuid,p_flow text) returns void language plpgsql security definer set search_path='' as $$
declare a public.accounts;
begin
 select * into a from public.accounts where id=p_account;
 if not found or not public.erp_hq() or public.erp_role_for(a.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_flow is not null and p_flow not in ('operating','investing','financing') then raise exception 'Invalid flow category';end if;
 update public.accounts set cash_flow=p_flow where id=p_account;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(a.project_id,auth.uid(),'classify_cash_flow',p_account,jsonb_build_object('flow',a.cash_flow),jsonb_build_object('flow',p_flow));
end $$;
create function public.report_lines_v3(p_project uuid,p_to date) returns table(entry_id uuid,date date,description text,account_id uuid,debit text,credit text,is_opening boolean) language plpgsql stable security invoker set search_path='' as $$
begin
 if not public.has_permission('report',p_project) then raise exception 'Report permission denied';end if;
 return query select e.id,e.date,e.description,l.account_id,l.debit::text,l.credit::text,e.is_opening from public.journal_entries e join public.journal_lines l on l.entry_id=e.id where e.project_id=p_project and e.status='posted' and e.date<=p_to order by e.date,e.entry_no,l.id;
end $$;
revoke all on function public.set_account_cash_flow(uuid,text),public.report_lines_v3(uuid,date) from public,anon;
grant execute on function public.set_account_cash_flow(uuid,text),public.report_lines_v3(uuid,date) to authenticated;
commit;
