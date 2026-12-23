begin;
-- Keep business documents while deleting authentication identities.
do $$ declare r record;column_name text;mode text;begin
 for r in select c.conname,t.relname,a.attname from pg_constraint c join pg_class t on t.oid=c.conrelid join pg_namespace n on n.oid=t.relnamespace join pg_attribute a on a.attrelid=t.oid and a.attnum=c.conkey[1] where c.contype='f' and c.confrelid='auth.users'::regclass and n.nspname='public' loop
 mode:=case when r.relname in ('users_profile','user_project_roles','headquarters_users','user_permissions') then 'CASCADE' else 'SET NULL' end;
 if mode='SET NULL' then execute format('alter table public.%I alter column %I drop not null',r.relname,r.attname);end if;
 execute format('alter table public.%I drop constraint %I',r.relname,r.conname);
 execute format('alter table public.%I add constraint %I foreign key (%I) references auth.users(id) on delete %s',r.relname,r.conname,r.attname,mode);
 end loop;
end $$;
-- Only server-side service-role calls can detach ERP document ownership.
create function public.release_deleted_user_documents(p_user uuid) returns void language plpgsql security definer set search_path='' as $$ begin
 if not exists(select 1 from public.users_profile where id=p_user and deleted_at is not null and not active) then raise exception 'Archive ERP access first';end if;
 if exists(select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner_id') then execute 'update storage.objects set owner_id=null where bucket_id=$1 and owner_id=$2' using 'erp-documents',p_user::text;end if;
 if exists(select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner') then execute 'update storage.objects set owner=null where bucket_id=$1 and owner=$2' using 'erp-documents',p_user;end if;
end $$;
revoke all on function public.release_deleted_user_documents(uuid) from public,anon,authenticated;
grant execute on function public.release_deleted_user_documents(uuid) to service_role;
commit;
