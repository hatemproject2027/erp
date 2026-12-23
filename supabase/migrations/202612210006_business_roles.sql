begin;
-- New business model. Existing memberships are retained; review them before granting access.
create or replace function public.has_permission(p_permission text,p_project uuid default null) returns boolean language sql stable security definer set search_path='' as $$
select case when public.erp_role_for(p_project) is null then false
when public.erp_role_for(p_project)='owner' then p_permission in ('read','report','chat')
when public.erp_role_for(p_project)='manager' then p_permission in ('read','draft','post','chat')
when public.erp_hq() and public.erp_role_for(p_project) in ('accountant','finance') then true
else false end $$;
create or replace function public.save_journal(p_project uuid,p_id uuid,p_date date,p_description text,p_lines jsonb,p_version integer default 0) returns uuid language plpgsql security definer set search_path='' as $$
declare r public.erp_role; old public.journal_entries; n integer; d numeric; c numeric;
begin
 r:=public.erp_role_for(p_project); if r is null or r='owner' then raise exception 'Permission denied'; end if;
 perform 1 from public.projects where id=p_project for update;
 if exists(select 1 from public.fiscal_locks where project_id=p_project and p_date<=locked_through) then raise exception 'Fiscal period locked'; end if;
 select * into old from public.journal_entries where id=p_id for update;
 if found then
 if r='manager' then raise exception 'Managers cannot edit saved entries';end if;
 if old.project_id<>p_project or old.status<>'draft' or old.version<>p_version then raise exception 'Conflict or immutable entry'; end if;
 if exists(select 1 from public.fiscal_locks where project_id=p_project and old.date<=locked_through) then raise exception 'Fiscal period locked'; end if;
 else
 if p_version<>0 then raise exception 'Entry not found'; end if;
 end if;
 if jsonb_typeof(p_lines)<>'array' or jsonb_array_length(p_lines)<2 then raise exception 'Two lines required'; end if;
 -- Reject precision loss before casting to numeric(18,2).
 if exists(select 1 from jsonb_array_elements(p_lines) l where coalesce(l->>'debit','') !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' or coalesce(l->>'credit','') !~ '^[0-9]{1,16}([.][0-9]{1,2})?$') then raise exception 'Invalid monetary precision'; end if;
 select sum((l->>'debit')::numeric),sum((l->>'credit')::numeric) into d,c from jsonb_array_elements(p_lines) l;
 if d is null or d<=0 or d<>c then raise exception 'Unbalanced entry'; end if;
 if exists(select 1 from jsonb_array_elements(p_lines) l left join public.accounts a on a.id=(l->>'account_id')::uuid and a.project_id=p_project and a.active where a.id is null) then raise exception 'Invalid account'; end if;
 if old.id is null then insert into public.journal_entries(id,project_id,date,description,created_by) values(p_id,p_project,p_date,p_description,auth.uid());
 else delete from public.journal_lines where entry_id=p_id; update public.journal_entries set date=p_date,description=p_description,version=version+1 where id=p_id; end if;
 insert into public.journal_lines(entry_id,project_id,account_id,debit,credit) select p_id,p_project,(l->>'account_id')::uuid,(l->>'debit')::numeric,(l->>'credit')::numeric from jsonb_array_elements(p_lines) l;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(p_project,auth.uid(),'save',p_id,to_jsonb(old),jsonb_build_object('date',p_date,'description',p_description,'lines',p_lines));
 return p_id;
end $$;
create or replace function public.journal_action(p_id uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
declare e public.journal_entries; r public.erp_role; seq bigint; d numeric; c numeric; n integer;
begin
 -- All journal operations and fiscal locks serialize on the project row.
 select * into e from public.journal_entries where id=p_id;
 if not found then raise exception 'Entry not found'; end if;
 perform 1 from public.projects where id=e.project_id for update;
 select * into e from public.journal_entries where id=p_id for update;
 r:=public.erp_role_for(e.project_id);
 if r is null or r not in ('manager','accountant','finance') then raise exception 'Permission denied'; end if;
 if exists(select 1 from public.fiscal_locks where project_id=e.project_id and e.date<=locked_through) then raise exception 'Fiscal period locked'; end if;
 if p_action='post' and e.status='draft' then
 select count(*),sum(debit),sum(credit) into n,d,c from public.journal_lines where entry_id=p_id;
 if n<2 or d<>c or coalesce(d,0)=0 then raise exception 'Unbalanced entry'; end if;
 if e.entry_no is null then
 insert into public.entry_counters(project_id,last_no) values(e.project_id,1) on conflict(project_id) do update set last_no=public.entry_counters.last_no+1 returning last_no into seq;
 else seq:=e.entry_no; end if;
 update public.journal_entries set status='posted',entry_no=seq,posted_by=auth.uid(),posted_at=now(),version=version+1 where id=p_id;
 elsif p_action in ('unpost','delete') and public.erp_hq() and r in ('accountant','finance') and e.status<>'deleted' then
 update public.journal_entries set status=case when p_action='delete' then 'deleted' else 'draft' end,posted_by=null,posted_at=null,version=version+1 where id=p_id;
 else raise exception 'Invalid transition'; end if;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) select e.project_id,auth.uid(),p_action,p_id,to_jsonb(e),to_jsonb(j) from public.journal_entries j where id=p_id;
end $$;
create or replace function public.admin_assign_user(p_email text,p_role public.erp_role,p_projects uuid[],p_permissions text[],p_headquarters boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid;before_roles jsonb;
begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') or not public.has_permission('users') then raise exception 'Permission denied';end if;
 select id into target from auth.users where lower(email)=lower(trim(p_email));
 if target is null then raise exception 'Create user in Supabase Authentication first';end if;
 if target=auth.uid() then raise exception 'Cannot change your own administrative access';end if;
 if p_role='manager' and (p_headquarters or cardinality(p_projects)<>1) then raise exception 'Manager requires exactly one project and no headquarters access';end if;
 if p_role in ('accountant','finance','owner') and not p_headquarters then raise exception 'Administrators and owners require headquarters access';end if;
 if p_projects is null or cardinality(p_projects)=0 then raise exception 'Select at least one project';end if;
 if p_permissions is null or not p_permissions <@ array['read','draft','post','users'] then raise exception 'Invalid permissions';end if;
 if p_role='owner' and p_permissions<>array['read']::text[] then raise exception 'Owner is read only';end if;
 if p_role='manager' and p_permissions && array['users'] then raise exception 'Manager cannot post or administer users';end if;
 if 'users'=any(p_permissions) and (not p_headquarters or p_role not in ('accountant','finance')) then raise exception 'User administration requires headquarters finance role';end if;
 select jsonb_agg(to_jsonb(r)) into before_roles from public.user_project_roles r where user_id=target;
 delete from public.user_project_roles where user_id=target;
 insert into public.user_project_roles(user_id,project_id,role) select target,p,p_role from (select distinct unnest(p_projects) p) x;
 delete from public.headquarters_users where user_id=target;
 if p_headquarters then insert into public.headquarters_users values(target,p_role);end if;
 insert into public.user_permissions values(target,p_permissions) on conflict(user_id) do update set permissions=excluded.permissions;
 insert into public.users_profile values(target,split_part(p_email,'@',1)) on conflict do nothing;
 insert into public.audit_log(actor,action,entity_id,before_data,after_data) values(auth.uid(),'assign_user',target,before_roles,jsonb_build_object('role',p_role,'projects',p_projects,'permissions',p_permissions,'headquarters',p_headquarters));
 return target;
end $$;
create or replace function public.admin_list_users() returns table(id uuid,email text,role text,projects uuid[],permissions text[],headquarters boolean) language plpgsql stable security definer set search_path='' as $$
begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') or not public.has_permission('users') then raise exception 'Permission denied';end if;
 return query select u.id,u.email::text,coalesce(h.role::text,(select r.role::text from public.user_project_roles r where r.user_id=u.id limit 1)),array(select r.project_id from public.user_project_roles r where r.user_id=u.id),coalesce(p.permissions,'{}'),h.user_id is not null from auth.users u left join public.headquarters_users h on h.user_id=u.id left join public.user_permissions p on p.user_id=u.id order by u.email;
end $$;
create or replace function public.set_fiscal_lock(p_project uuid,p_date date) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied'; end if;
 perform 1 from public.projects where id=p_project for update;
 insert into public.fiscal_locks values(p_project,p_date) on conflict(project_id) do update set locked_through=excluded.locked_through;
 insert into public.audit_log(project_id,actor,action,after_data) values(p_project,auth.uid(),'fiscal_lock',jsonb_build_object('date',p_date));
end $$;
commit;
