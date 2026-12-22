begin;
create table public.warehouses(id uuid primary key default gen_random_uuid(),project_id uuid not null references public.projects(id),code text not null check(length(trim(code)) between 1 and 20),name text not null check(length(trim(name)) between 1 and 150),active boolean not null default true,unique(project_id,code),unique(id,project_id));
create table public.warehouse_locations(id uuid primary key default gen_random_uuid(),project_id uuid not null,warehouse_id uuid not null,name text not null check(length(trim(name)) between 1 and 150),foreign key(warehouse_id,project_id) references public.warehouses(id,project_id),unique(warehouse_id,name));
do $$ declare t text;begin foreach t in array array['warehouses','warehouse_locations'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select on public.%I to authenticated',t);execute format('create policy project_read on public.%I for select to authenticated using(public.erp_role_for(project_id) is not null)',t);end loop;end $$;
create function public.create_warehouse(p_project uuid,p_code text,p_name text) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 insert into public.warehouses(project_id,code,name) values(p_project,trim(p_code),trim(p_name)) returning id into result;
 insert into public.warehouse_locations(project_id,warehouse_id,name) values(p_project,result,'المخزون الرئيسي');
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'create_warehouse',result,jsonb_build_object('code',p_code,'name',p_name));return result;
end $$;
create function public.create_warehouse_location(p_warehouse uuid,p_name text) returns uuid language plpgsql security definer set search_path='' as $$
declare w public.warehouses;result uuid;
begin
 select * into w from public.warehouses where id=p_warehouse;
 if not found or not w.active or not public.erp_hq() or public.erp_role_for(w.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 insert into public.warehouse_locations(project_id,warehouse_id,name) values(w.project_id,w.id,trim(p_name)) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(w.project_id,auth.uid(),'create_location',result,jsonb_build_object('warehouse',w.id,'name',p_name));return result;
end $$;
revoke all on function public.create_warehouse(uuid,text,text),public.create_warehouse_location(uuid,text) from public,anon;
grant execute on function public.create_warehouse(uuid,text,text),public.create_warehouse_location(uuid,text) to authenticated;
commit;
