begin;
alter table public.journal_entries add column is_opening boolean not null default false;
create function public.validate_opening_lines() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if exists(select 1 from public.journal_entries where id=new.entry_id and is_opening) and exists(select 1 from public.accounts where id=new.account_id and category not in ('asset','liability','equity')) then raise exception 'Opening entries allow balance sheet accounts only';end if;return new;
end $$;
create trigger opening_line_categories before insert or update on public.journal_lines for each row execute function public.validate_opening_lines();
create function public.validate_opening_entry() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if new.is_opening and exists(select 1 from public.journal_lines l join public.accounts a on a.id=l.account_id where l.entry_id=new.id and a.category not in ('asset','liability','equity')) then raise exception 'Opening entries allow balance sheet accounts only';end if;return new;
end $$;
create trigger opening_entry_categories before insert or update on public.journal_entries for each row execute function public.validate_opening_entry();
create function public.save_opening_journal(p_project uuid,p_id uuid,p_date date,p_description text,p_lines jsonb,p_version integer default 0) returns uuid language plpgsql security definer set search_path='' as $$
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 if exists(select 1 from public.inventory_intents where entry_id=p_id) then raise exception 'Stock entries cannot be converted to opening entries';end if;
 if exists(select 1 from public.journal_entries where project_id=p_project and status='posted' and not is_opening and date<=p_date and id<>p_id) then raise exception 'Opening must precede posted operating activity';end if;
 perform public.save_journal(p_project,p_id,p_date,p_description,p_lines,p_version);
 update public.journal_entries set is_opening=true where id=p_id;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'mark_opening',p_id,jsonb_build_object('date',p_date));return p_id;
end $$;
create function public.report_lines_v2(p_project uuid,p_to date) returns table(date date,description text,account_id uuid,debit text,credit text,is_opening boolean) language plpgsql stable security invoker set search_path='' as $$
begin
 if not public.has_permission('report',p_project) then raise exception 'Report permission denied';end if;
 return query select e.date,e.description,l.account_id,l.debit::text,l.credit::text,e.is_opening from public.journal_entries e join public.journal_lines l on l.entry_id=e.id where e.project_id=p_project and e.status='posted' and e.date<=p_to order by e.date,e.entry_no,l.id;
end $$;
revoke all on function public.save_opening_journal(uuid,uuid,date,text,jsonb,integer),public.report_lines_v2(uuid,date),public.validate_opening_lines(),public.validate_opening_entry() from public,anon;
grant execute on function public.save_opening_journal(uuid,uuid,date,text,jsonb,integer),public.report_lines_v2(uuid,date) to authenticated;
commit;
