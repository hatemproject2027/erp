begin;
create table public.account_groups(project_id uuid not null references public.projects(id),code text not null check(code ~ '^[1-8][0-9]{0,2}$'),name text not null check(length(trim(name)) between 1 and 150),parent_code text,primary key(project_id,code),foreign key(project_id,parent_code) references public.account_groups(project_id,code));
do $$ declare level integer;begin for level in 1..3 loop insert into public.account_groups(project_id,code,name,parent_code) select distinct project_id,left(code,level),'مجموعة '||left(code,level),case when level=1 then null else left(code,level-1) end from public.accounts on conflict do nothing;end loop;end $$;
alter table public.account_groups enable row level security;
revoke all on public.account_groups from public,anon,authenticated;
grant select on public.account_groups to authenticated;
create policy project_read on public.account_groups for select to authenticated using(public.erp_role_for(project_id) is not null);
create function public.save_chart_account(p_project uuid,p_code text,p_name text,p_active boolean default true) returns uuid language plpgsql security definer set search_path='' as $$
declare category_name text;result uuid;level integer;before_account public.accounts;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_code is null or p_code !~ '^[1234568][0-9]{3}$' or p_name is null or length(trim(p_name)) not between 1 and 150 or p_active is null then raise exception 'Valid four digit code and account name required';end if;
 category_name:=case left(p_code,1) when '1' then 'asset' when '2' then 'liability' when '3' then 'equity' when '4' then 'revenue' when '8' then 'oci' else 'expense' end;
 perform 1 from public.projects where id=p_project for update;
 for level in 1..3 loop insert into public.account_groups(project_id,code,name,parent_code) values(p_project,left(p_code,level),'مجموعة '||left(p_code,level),case when level=1 then null else left(p_code,level-1) end) on conflict do nothing;end loop;
 select * into before_account from public.accounts where project_id=p_project and code=p_code;
 if found and before_account.category<>category_name then raise exception 'Existing classification differs; review accounting history before changing';end if;
 insert into public.accounts(project_id,code,name,category,active) values(p_project,p_code,trim(p_name),category_name,p_active) on conflict(project_id,code) do update set name=excluded.name,active=excluded.active returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(p_project,auth.uid(),'save_chart_account',result,to_jsonb(before_account),jsonb_build_object('code',p_code,'name',p_name,'active',p_active));return result;
end $$;
create function public.rename_chart_group(p_project uuid,p_code text,p_name text) returns void language plpgsql security definer set search_path='' as $$
declare before_name text;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 if p_name is null or length(trim(p_name)) not between 1 and 150 then raise exception 'Invalid group name';end if;
 select name into before_name from public.account_groups where project_id=p_project and code=p_code for update;
 if not found then raise exception 'Group not found';end if;
 update public.account_groups set name=trim(p_name) where project_id=p_project and code=p_code;
 insert into public.audit_log(project_id,actor,action,before_data,after_data) values(p_project,auth.uid(),'rename_chart_group',jsonb_build_object('code',p_code,'name',before_name),jsonb_build_object('name',p_name));end $$;
create function public.delete_chart_account(p_account uuid) returns void language plpgsql security definer set search_path='' as $$
declare a public.accounts;
begin
 select * into a from public.accounts where id=p_account;
 if not found or not public.erp_hq() or public.erp_role_for(a.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=a.project_id for update;
 if exists(select 1 from public.journal_lines where account_id=a.id) then raise exception 'Account has journal activity; deactivate it instead';end if;
 delete from public.accounts where id=a.id;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data) values(a.project_id,auth.uid(),'delete_chart_account',a.id,to_jsonb(a));end $$;
revoke all on function public.save_chart_account(uuid,text,text,boolean),public.rename_chart_group(uuid,text,text),public.delete_chart_account(uuid) from public,anon;
grant execute on function public.save_chart_account(uuid,text,text,boolean),public.rename_chart_group(uuid,text,text),public.delete_chart_account(uuid) to authenticated;
commit;
