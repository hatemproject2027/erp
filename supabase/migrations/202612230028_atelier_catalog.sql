begin;
create table public.atelier_catalog(
 item_id uuid primary key,
 project_id uuid not null,
 code text not null check(length(trim(code)) between 1 and 60),
 kind text not null check(kind in ('dress','bag','accessory')),
 purpose text not null check(purpose in ('rental','sale')),
 size text not null default '' check(length(size)<=80),
 color text not null default '' check(length(color)<=80),
 description text not null default '' check(length(description)<=2000),
 rental_price numeric(18,2) not null default 0 check(rental_price>=0),
 sale_price numeric(18,2) not null default 0 check(sale_price>=0),
 active boolean not null default true,
 version integer not null default 1,
 updated_at timestamptz not null default now(),
 foreign key(item_id,project_id) references public.inventory_items(id,project_id),
 unique(project_id,code)
);
alter table public.atelier_catalog enable row level security;
revoke all on public.atelier_catalog from public,anon,authenticated;
grant select on public.atelier_catalog to authenticated;
create policy project_read on public.atelier_catalog for select to authenticated using(public.erp_role_for(project_id) is not null);
create view public.atelier_catalog_list with(security_invoker=true) as
select c.item_id,c.project_id,c.code,i.name,c.kind,c.purpose,c.size,c.color,c.description,c.rental_price::text rental_price,c.sale_price::text sale_price,c.active,c.version,
 exists(select 1 from public.rental_bookings b join public.atelier_booking_details d on d.booking_id=b.id where b.item_id=c.item_id and b.project_id=c.project_id and b.status='confirmed' and d.stage in ('out','returned','cleaning')) unavailable
from public.atelier_catalog c join public.inventory_items i on i.id=c.item_id and i.project_id=c.project_id;
grant select on public.atelier_catalog_list to authenticated;
create view public.rental_resources with(security_invoker=true) as
select i.id,i.project_id,i.name,c.code,c.size,c.color,c.rental_price::text rental_price
from public.inventory_items i join public.projects p on p.id=i.project_id and p.code in ('atelier','football')
left join public.atelier_catalog c on c.item_id=i.id and c.project_id=i.project_id
where c.item_id is null or (c.active and c.purpose='rental');
grant select on public.rental_resources to authenticated;

create function public.save_atelier_model(p_project uuid,p_item uuid,p_data jsonb,p_version integer default 0) returns uuid language plpgsql security definer set search_path='' as $$
declare target uuid; old public.atelier_catalog; rental_text text; sale_text text;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 if p_data is null or nullif(trim(p_data->>'name'),'') is null or length(p_data->>'name')>200 then raise exception 'Model name required (maximum 200 characters)';end if;
 rental_text:=coalesce(p_data->>'rental_price','0');sale_text:=coalesce(p_data->>'sale_price','0');
 if rental_text !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' or sale_text !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 target:=p_item;
 if target is null then
  if p_version<>0 then raise exception 'Invalid model version';end if;
  insert into public.inventory_items(project_id,name,unit) values(p_project,trim(p_data->>'name'),'قطعة') returning id into target;
 else
  perform 1 from public.inventory_items where id=target and project_id=p_project for update;
  if not found then raise exception 'Item does not belong to project';end if;
 end if;
 select * into old from public.atelier_catalog where item_id=target for update;
 if (found and old.version<>p_version) or (not found and p_version<>0) then raise exception 'Model changed; refresh and retry';end if;
 if p_data->>'purpose'='sale' and exists(select 1 from public.rental_bookings b left join public.atelier_booking_details d on d.booking_id=b.id where b.item_id=target and b.status='confirmed' and coalesce(d.stage,'reserved')<>'completed') then raise exception 'Complete rental bookings before changing purpose';end if;
 update public.inventory_items set name=trim(p_data->>'name') where id=target;
 insert into public.atelier_catalog(item_id,project_id,code,kind,purpose,size,color,description,rental_price,sale_price,active)
 values(target,p_project,upper(trim(p_data->>'code')),p_data->>'kind',p_data->>'purpose',coalesce(trim(p_data->>'size'),''),coalesce(trim(p_data->>'color'),''),coalesce(p_data->>'description',''),rental_text::numeric,sale_text::numeric,coalesce((p_data->>'active')::boolean,true))
 on conflict(item_id) do update set code=excluded.code,kind=excluded.kind,purpose=excluded.purpose,size=excluded.size,color=excluded.color,description=excluded.description,rental_price=excluded.rental_price,sale_price=excluded.sale_price,active=excluded.active,version=public.atelier_catalog.version+1,updated_at=now();
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(p_project,auth.uid(),'save_atelier_model',target,to_jsonb(old),p_data);
 return target;
end $$;

create function public.guard_atelier_model_booking() returns trigger language plpgsql security definer set search_path='' as $$
begin
 -- Legacy uncatalogued resources remain supported. Both creation RPCs lock the project.
 if exists(select 1 from public.atelier_catalog c where c.item_id=new.item_id and c.project_id=new.project_id and (not c.active or c.purpose<>'rental')) then raise exception 'Model is inactive or intended for sale';end if;
 return new;
end $$;
create trigger atelier_model_booking_guard before insert or update of item_id,project_id on public.rental_bookings for each row execute function public.guard_atelier_model_booking();
revoke all on function public.save_atelier_model(uuid,uuid,jsonb,integer),public.guard_atelier_model_booking() from public,anon;
grant execute on function public.save_atelier_model(uuid,uuid,jsonb,integer) to authenticated;
commit;
