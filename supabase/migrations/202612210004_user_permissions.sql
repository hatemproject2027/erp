begin;
create table public.user_permissions(user_id uuid primary key references auth.users(id), permissions text[] not null default '{}');
alter table public.user_permissions enable row level security;
revoke all on public.user_permissions from anon,authenticated;
grant select on public.user_permissions to authenticated;
create policy own_permissions on public.user_permissions for select to authenticated using(user_id=auth.uid() or (public.erp_hq() and public.erp_role_for(null)='finance'));
create function public.has_permission(p_permission text,p_project uuid default null) returns boolean language sql stable security definer set search_path='' as $$
 select case when public.erp_role_for(p_project) is null then false
 when public.erp_role_for(p_project)='owner' then p_permission='read'
 else coalesce((select p_permission=any(permissions) from public.user_permissions where user_id=auth.uid()),case p_permission when 'read' then true when 'draft' then true when 'post' then public.erp_role_for(p_project) in ('accountant','finance') when 'users' then public.erp_hq() and public.erp_role_for(null)='finance' else false end) end
$$;
create function public.admin_assign_user(p_email text,p_role public.erp_role,p_projects uuid[],p_permissions text[],p_headquarters boolean default false) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid;before_roles jsonb;
begin
 if not public.erp_hq() or public.erp_role_for(null)<>'finance' or not public.has_permission('users') then raise exception 'Permission denied';end if;
 select id into target from auth.users where lower(email)=lower(trim(p_email));
 if target is null then raise exception 'Create user in Supabase Authentication first';end if;
 if target=auth.uid() then raise exception 'Cannot change your own administrative access';end if;
 if p_projects is null or cardinality(p_projects)=0 then raise exception 'Select at least one project';end if;
 if p_permissions is null or not p_permissions <@ array['read','draft','post','users'] then raise exception 'Invalid permissions';end if;
 if p_role='owner' and p_permissions<>array['read']::text[] then raise exception 'Owner is read only';end if;
 if p_role='manager' and p_permissions && array['post','users'] then raise exception 'Manager cannot post or administer users';end if;
 if 'users'=any(p_permissions) and (not p_headquarters or p_role<>'finance') then raise exception 'User administration requires headquarters finance role';end if;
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
create function public.admin_list_users() returns table(id uuid,email text,role text,projects uuid[],permissions text[],headquarters boolean) language plpgsql stable security definer set search_path='' as $$
begin
 if not public.erp_hq() or public.erp_role_for(null)<>'finance' or not public.has_permission('users') then raise exception 'Permission denied';end if;
 return query select u.id,u.email::text,coalesce(h.role::text,(select r.role::text from public.user_project_roles r where r.user_id=u.id limit 1)),array(select r.project_id from public.user_project_roles r where r.user_id=u.id),coalesce(p.permissions,'{}'),h.user_id is not null from auth.users u left join public.headquarters_users h on h.user_id=u.id left join public.user_permissions p on p.user_id=u.id order by u.email;
end $$;
-- Enforce checkbox permissions even when clients call journal RPCs directly.
create function public.enforce_entry_permission() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null then return new;end if;
 if tg_op='INSERT' then
 if not public.has_permission('draft',new.project_id) then raise exception 'Draft permission denied';end if;
 elsif old.status='draft' and new.status='draft' then
 if not public.has_permission('draft',new.project_id) then raise exception 'Draft permission denied';end if;
 elsif new.status='posted' then
 if not public.has_permission('post',new.project_id) then raise exception 'Posting permission denied';end if;
 elsif not public.has_permission('post',new.project_id) or not public.erp_hq() then raise exception 'Headquarters posting permission required';end if;
 return new;
end $$;
create trigger enforce_user_permissions before insert or update on public.journal_entries for each row execute function public.enforce_entry_permission();
revoke all on function public.has_permission(text,uuid),public.admin_assign_user(text,public.erp_role,uuid[],text[],boolean),public.admin_list_users(),public.enforce_entry_permission() from public,anon;
grant execute on function public.has_permission(text,uuid),public.admin_assign_user(text,public.erp_role,uuid[],text[],boolean),public.admin_list_users() to authenticated;
commit;
