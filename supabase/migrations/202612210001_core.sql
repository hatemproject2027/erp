-- Supabase PostgreSQL. Apply using the migration owner, never an application user.
begin;
create type public.erp_role as enum ('manager','accountant','finance','owner');
create table public.projects(id uuid primary key default gen_random_uuid(), code text unique not null, name text not null);
create table public.users_profile(id uuid primary key references auth.users(id), display_name text not null);
create table public.user_project_roles(user_id uuid references auth.users(id), project_id uuid references public.projects(id), role public.erp_role not null, primary key(user_id,project_id));
create table public.headquarters_users(user_id uuid primary key references auth.users(id), role public.erp_role not null);
create table public.accounts(id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id), code text not null check(code ~ '^[1-8][0-9]{3}$'), name text not null, category text not null check(category in ('asset','liability','equity','revenue','expense','oci')), active boolean not null default true, unique(project_id,code), unique(id,project_id));
create table public.fiscal_locks(project_id uuid primary key references public.projects(id), locked_through date not null);
create table public.entry_counters(project_id uuid primary key references public.projects(id), last_no bigint not null default 0);
create table public.journal_entries(id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id), entry_no bigint, date date not null, description text not null check(length(trim(description))>0), status text not null default 'draft' check(status in ('draft','posted','deleted')), version integer not null default 1, created_by uuid not null references auth.users(id), posted_by uuid references auth.users(id), posted_at timestamptz, created_at timestamptz not null default now(), unique(project_id,entry_no), unique(id,project_id));
create table public.journal_lines(id uuid primary key default gen_random_uuid(), entry_id uuid not null, project_id uuid not null, account_id uuid not null, debit numeric(18,2) not null default 0, credit numeric(18,2) not null default 0, foreign key(entry_id,project_id) references public.journal_entries(id,project_id), foreign key(account_id,project_id) references public.accounts(id,project_id), check((debit>0 and credit=0) or (credit>0 and debit=0)));
create table public.audit_log(id bigint generated always as identity primary key, project_id uuid references public.projects(id), actor uuid references auth.users(id), action text not null, entity_id uuid, before_data jsonb, after_data jsonb, created_at timestamptz not null default now());
create table public.chat_messages(id uuid primary key default gen_random_uuid(), project_id uuid not null references public.projects(id), sender uuid not null references auth.users(id), text text not null check(length(trim(text)) between 1 and 10000), created_at timestamptz not null default now());
create table public.settings(id text primary key, value jsonb not null);
create table public.role_permissions(role public.erp_role primary key, permissions jsonb not null);
create table public.attachments(id uuid primary key default gen_random_uuid(), project_id uuid not null, entry_id uuid not null, storage_path text not null unique, created_by uuid not null references auth.users(id), foreign key(entry_id,project_id) references public.journal_entries(id,project_id));
create index on public.journal_entries(project_id,date,status);
create index on public.journal_lines(project_id,account_id,entry_id);
create index on public.chat_messages(project_id,created_at);
create function public.erp_role_for(p uuid) returns public.erp_role language sql stable security definer set search_path='' as $$ select coalesce((select role from public.headquarters_users where user_id=auth.uid()),(select role from public.user_project_roles where user_id=auth.uid() and project_id=p)) $$;
create function public.erp_hq() returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.headquarters_users where user_id=auth.uid()) $$;
-- No direct journal mutation: all writes go through transactional RPCs.
do $$ declare t text; begin foreach t in array array['projects','users_profile','user_project_roles','headquarters_users','accounts','fiscal_locks','entry_counters','journal_entries','journal_lines','audit_log','chat_messages','settings','role_permissions','attachments'] loop execute format('alter table public.%I enable row level security',t); execute format('revoke all on public.%I from anon, authenticated',t); end loop; end $$;
grant select on public.projects,public.accounts,public.fiscal_locks,public.journal_entries,public.journal_lines,public.audit_log,public.chat_messages,public.attachments,public.settings,public.role_permissions,public.users_profile,public.user_project_roles,public.headquarters_users to authenticated;
create policy project_read on public.projects for select to authenticated using(public.erp_role_for(id) is not null);
do $$ declare t text; begin foreach t in array array['accounts','fiscal_locks','journal_entries','journal_lines','audit_log','chat_messages','attachments'] loop execute format('create policy scoped_read on public.%I for select to authenticated using(public.erp_role_for(project_id) is not null)',t); end loop; end $$;
create policy profile_read on public.users_profile for select to authenticated using(id=auth.uid() or public.erp_hq());
create policy membership_read on public.user_project_roles for select to authenticated using(user_id=auth.uid() or public.erp_hq());
create policy hq_read on public.headquarters_users for select to authenticated using(user_id=auth.uid());
create policy settings_read on public.settings for select to authenticated using(public.erp_hq());
create policy permissions_read on public.role_permissions for select to authenticated using(true);
create function public.save_journal(p_project uuid,p_id uuid,p_date date,p_description text,p_lines jsonb,p_version integer default 0) returns uuid language plpgsql security definer set search_path='' as $$
declare r public.erp_role; old public.journal_entries; n integer; d numeric; c numeric;
begin
 r:=public.erp_role_for(p_project); if r is null or r='owner' then raise exception 'Permission denied'; end if;
 perform 1 from public.projects where id=p_project for update;
 if exists(select 1 from public.fiscal_locks where project_id=p_project and p_date<=locked_through) then raise exception 'Fiscal period locked'; end if;
 select * into old from public.journal_entries where id=p_id for update;
 if found then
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
create function public.journal_action(p_id uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
declare e public.journal_entries; r public.erp_role; seq bigint; d numeric; c numeric; n integer;
begin
 -- All journal operations and fiscal locks serialize on the project row.
 select * into e from public.journal_entries where id=p_id;
 if not found then raise exception 'Entry not found'; end if;
 perform 1 from public.projects where id=e.project_id for update;
 select * into e from public.journal_entries where id=p_id for update;
 r:=public.erp_role_for(e.project_id);
 if r is null or r not in ('accountant','finance') then raise exception 'Permission denied'; end if;
 if exists(select 1 from public.fiscal_locks where project_id=e.project_id and e.date<=locked_through) then raise exception 'Fiscal period locked'; end if;
 if p_action='post' and e.status='draft' then
 select count(*),sum(debit),sum(credit) into n,d,c from public.journal_lines where entry_id=p_id;
 if n<2 or d<>c or coalesce(d,0)=0 then raise exception 'Unbalanced entry'; end if;
 if e.entry_no is null then
 insert into public.entry_counters(project_id,last_no) values(e.project_id,1) on conflict(project_id) do update set last_no=public.entry_counters.last_no+1 returning last_no into seq;
 else seq:=e.entry_no; end if;
 update public.journal_entries set status='posted',entry_no=seq,posted_by=auth.uid(),posted_at=now(),version=version+1 where id=p_id;
 elsif p_action in ('unpost','delete') and public.erp_hq() and e.status<>'deleted' then
 update public.journal_entries set status=case when p_action='delete' then 'deleted' else 'draft' end,posted_by=null,posted_at=null,version=version+1 where id=p_id;
 else raise exception 'Invalid transition'; end if;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) select e.project_id,auth.uid(),p_action,p_id,to_jsonb(e),to_jsonb(j) from public.journal_entries j where id=p_id;
end $$;
create function public.set_fiscal_lock(p_project uuid,p_date date) returns void language plpgsql security definer set search_path='' as $$ begin
 if not public.erp_hq() or public.erp_role_for(p_project)<>'finance' then raise exception 'Permission denied'; end if;
 perform 1 from public.projects where id=p_project for update;
 insert into public.fiscal_locks values(p_project,p_date) on conflict(project_id) do update set locked_through=excluded.locked_through;
 insert into public.audit_log(project_id,actor,action,after_data) values(p_project,auth.uid(),'fiscal_lock',jsonb_build_object('date',p_date));
end $$;
create view public.posted_balances with(security_invoker=true) as select l.project_id,l.account_id,sum(l.debit) debit,sum(l.credit) credit,sum(l.debit-l.credit) balance from public.journal_lines l join public.journal_entries e on e.id=l.entry_id where e.status='posted' group by l.project_id,l.account_id;
grant select on public.posted_balances to authenticated;
-- Functions are not executable by PUBLIC (PostgreSQL default is otherwise permissive).
revoke all on function public.erp_role_for(uuid),public.erp_hq(),public.save_journal(uuid,uuid,date,text,jsonb,integer),public.journal_action(uuid,text),public.set_fiscal_lock(uuid,date) from public,anon;
grant execute on function public.erp_role_for(uuid),public.erp_hq(),public.save_journal(uuid,uuid,date,text,jsonb,integer),public.journal_action(uuid,text),public.set_fiscal_lock(uuid,date) to authenticated;
commit;
