-- Run in Supabase SQL Editor as database owner AFTER the user signs up
-- and confirms their email. Never expose this operation to public signup.
begin;
do $$
declare target uuid;
begin
 select id into target from auth.users
 where lower(email)='mohamed@hatem.com' and email_confirmed_at is not null;
 if target is null then
  raise exception 'Create and confirm mohamed@hatem.com in Supabase Auth first';
 end if;
 insert into public.headquarters_users(user_id,role) values(target,'finance')
 on conflict(user_id) do update set role=excluded.role;
 insert into public.users_profile(id,display_name) values(target,'محمد')
 on conflict(id) do nothing;
 insert into public.audit_log(actor,action,after_data)
 values(target,'trusted_admin_bootstrap',jsonb_build_object('role','finance','scope','headquarters'));
end $$;
commit;



