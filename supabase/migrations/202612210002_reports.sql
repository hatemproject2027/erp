begin;
-- Security invoker preserves table RLS and never trusts client project selection.
create function public.report_lines(p_project uuid,p_to date)
returns table(date date,description text,account_id uuid,debit text,credit text)
language sql stable security invoker set search_path='' as $$
 select e.date,e.description,l.account_id,l.debit::text,l.credit::text
 from public.journal_entries e join public.journal_lines l on l.entry_id=e.id
 where e.project_id=p_project and e.status='posted' and e.date<=p_to
 order by e.date,e.entry_no,l.id
$$;
revoke all on function public.report_lines(uuid,date) from public,anon;
grant execute on function public.report_lines(uuid,date) to authenticated;
-- Serialize first, then validate the final entry state before accepting a post.
create function public.check_posted_balance() returns trigger language plpgsql set search_path='' as $$
declare d numeric;c numeric;n integer;
begin
 if new.status='posted' then
 select count(*),coalesce(sum(debit),0),coalesce(sum(credit),0) into n,d,c from public.journal_lines where entry_id=new.id;
 if n<2 or d<>c or d=0 then raise exception 'Unbalanced posted journal';end if;
 end if;
 return new;
end $$;
create trigger verify_posted_balance before insert or update on public.journal_entries for each row execute function public.check_posted_balance();
revoke all on function public.check_posted_balance() from public,anon,authenticated;
commit;
