begin;
alter table public.users_profile add column active boolean not null default true;
create or replace function public.erp_role_for(p uuid) returns public.erp_role language sql stable security definer set search_path='' as $$ select case when coalesce((select active from public.users_profile where id=auth.uid()),true) then coalesce((select role from public.headquarters_users where user_id=auth.uid()),(select role from public.user_project_roles where user_id=auth.uid() and project_id=p)) else null end $$;
create or replace function public.erp_hq() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.headquarters_users where user_id=auth.uid()) and coalesce((select active from public.users_profile where id=auth.uid()),true) $$;
create function public.set_user_active(p_user uuid,p_active boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_user=auth.uid() then raise exception 'Cannot disable your own account';end if;
 if p_active is null or not exists(select 1 from auth.users where id=p_user) then raise exception 'Invalid user';end if;
 insert into public.users_profile(id,display_name,active) values(p_user,'مستخدم',p_active) on conflict(id) do update set active=excluded.active;
 insert into public.audit_log(actor,action,entity_id,after_data) values(auth.uid(),'set_user_active',p_user,jsonb_build_object('active',p_active));end $$;
create function public.admin_users_v2() returns table(id uuid,email text,role text,projects uuid[],permissions text[],headquarters boolean,active boolean) language plpgsql stable security definer set search_path='' as $$ begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 return query select u.id,u.email,u.role,u.projects,u.permissions,u.headquarters,coalesce(p.active,true) from public.admin_list_users() u left join public.users_profile p on p.id=u.id;
end $$;
revoke all on function public.set_user_active(uuid,boolean),public.admin_users_v2() from public,anon;
grant execute on function public.set_user_active(uuid,boolean),public.admin_users_v2() to authenticated;
commit;
