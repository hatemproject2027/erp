begin;
create function public.post_project_drafts(p_project uuid) returns integer language plpgsql security definer set search_path='' as $$
declare item record;n integer:=0;
begin
 if public.erp_role_for(p_project) is null or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 for item in select id from public.journal_entries where project_id=p_project and status='draft' order by created_at,id loop
 perform public.journal_action(item.id,'post');n:=n+1;
 end loop;
 return n;
end $$;
revoke all on function public.post_project_drafts(uuid) from public,anon;
grant execute on function public.post_project_drafts(uuid) to authenticated;
commit;
