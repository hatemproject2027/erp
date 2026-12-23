begin;
alter table public.users_profile add column deleted_at timestamptz;
create function public.delete_erp_user(p_user uuid) returns void language plpgsql security definer set search_path='' as $$
declare before_profile jsonb;before_projects jsonb;before_hq jsonb;
begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_user=auth.uid() then raise exception 'Cannot delete your own account';end if;
 if not exists(select 1 from auth.users where id=p_user) then raise exception 'User not found';end if;
 perform 1 from auth.users where id=p_user for update;
 select to_jsonb(p) into before_profile from public.users_profile p where id=p_user;
 select jsonb_agg(to_jsonb(r)) into before_projects from public.user_project_roles r where user_id=p_user;
 select to_jsonb(h) into before_hq from public.headquarters_users h where user_id=p_user;
 insert into public.users_profile(id,display_name,active,deleted_at) values(p_user,'مستخدم محذوف',false,now()) on conflict(id) do update set active=false,deleted_at=coalesce(public.users_profile.deleted_at,excluded.deleted_at);
 delete from public.user_project_roles where user_id=p_user;
 delete from public.headquarters_users where user_id=p_user;
 delete from public.user_permissions where user_id=p_user;
 insert into public.audit_log(actor,action,entity_id,before_data,after_data) values(auth.uid(),'delete_erp_user',p_user,jsonb_build_object('profile',before_profile,'projects',before_projects,'headquarters',before_hq),jsonb_build_object('archived',true,'access_revoked',true));
end $$;
create or replace function public.admin_users_v2() returns table(id uuid,email text,role text,projects uuid[],permissions text[],headquarters boolean,active boolean) language plpgsql stable security definer set search_path='' as $$ begin
 if not public.erp_hq() or public.erp_role_for(null) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 return query select u.id,u.email,u.role,u.projects,u.permissions,u.headquarters,coalesce(p.active,true) from public.admin_list_users() u left join public.users_profile p on p.id=u.id where p.deleted_at is null;
end $$;
revoke all on function public.delete_erp_user(uuid) from public,anon;
grant execute on function public.delete_erp_user(uuid) to authenticated;
commit;
