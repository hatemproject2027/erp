begin;
create function public.group_project_summary() returns table(project_id uuid,project_name text,assets text,cash text,revenue text,expenses text,profit text,budget text,draft_count bigint)
language plpgsql stable security invoker set search_path='' as $$
begin
 if not public.erp_hq() or public.erp_role_for(null)='manager' then raise exception 'Headquarters access required';end if;
 return query
 select p.id,p.name,
 coalesce(sum(l.debit-l.credit) filter(where a.category='asset'),0)::text,
 coalesce(sum(l.debit-l.credit) filter(where a.code in ('1710','1720')),0)::text,
 coalesce(sum(l.credit-l.debit) filter(where a.category='revenue'),0)::text,
 coalesce(sum(l.debit-l.credit) filter(where a.category='expense'),0)::text,
 (coalesce(sum(l.credit-l.debit) filter(where a.category='revenue'),0)-coalesce(sum(l.debit-l.credit) filter(where a.category='expense'),0))::text,
 p.budget::text,(select count(*) from public.journal_entries d where d.project_id=p.id and d.status='draft')
 from public.projects p left join public.journal_entries e on e.project_id=p.id and e.status='posted'
 left join public.journal_lines l on l.entry_id=e.id left join public.accounts a on a.id=l.account_id
 group by p.id,p.name,p.budget order by p.code;
end $$;
revoke all on function public.group_project_summary() from public,anon;
grant execute on function public.group_project_summary() to authenticated;
commit;
