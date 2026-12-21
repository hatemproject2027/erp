begin;
alter table public.projects add column budget numeric(18,2) not null default 0 check(budget>=0);
create view public.project_configuration with(security_invoker=true) as select p.id,p.name,p.budget::text budget,l.locked_through from public.projects p left join public.fiscal_locks l on l.project_id=p.id;
grant select on public.project_configuration to authenticated;
create function public.configure_project(p_project uuid,p_name text,p_budget text,p_lock date default null) returns void language plpgsql security definer set search_path='' as $$
declare before_project public.projects;before_lock date;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_name is null or length(trim(p_name)) not between 1 and 150 then raise exception 'Invalid project name';end if;
 if p_budget is null or p_budget !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid budget precision';end if;
 select * into before_project from public.projects where id=p_project for update;
 if not found then raise exception 'Project not found';end if;
 select locked_through into before_lock from public.fiscal_locks where project_id=p_project;
 update public.projects set name=trim(p_name),budget=p_budget::numeric where id=p_project;
 if p_lock is null then delete from public.fiscal_locks where project_id=p_project;
 else insert into public.fiscal_locks(project_id,locked_through) values(p_project,p_lock) on conflict(project_id) do update set locked_through=excluded.locked_through;end if;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(p_project,auth.uid(),'configure_project',p_project,jsonb_build_object('name',before_project.name,'budget',before_project.budget::text,'lock',before_lock),jsonb_build_object('name',p_name,'budget',p_budget,'lock',p_lock));
end $$;
revoke all on function public.configure_project(uuid,text,text,date) from public,anon;
grant execute on function public.configure_project(uuid,text,text,date) to authenticated;
commit;
