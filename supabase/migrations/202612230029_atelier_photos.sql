begin;
create table public.atelier_photos(
 id uuid primary key default gen_random_uuid(),
 item_id uuid not null references public.atelier_catalog(item_id),
 project_id uuid not null references public.projects(id),
 storage_path text not null unique,
 original_name text not null check(length(original_name) between 1 and 255),
 content_type text not null check(content_type in ('image/jpeg','image/png')),
 is_cover boolean not null default false,
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 deleted_at timestamptz
);
create unique index atelier_one_cover on public.atelier_photos(item_id) where is_cover and deleted_at is null;
alter table public.atelier_photos enable row level security;
revoke all on public.atelier_photos from public,anon,authenticated;
grant select on public.atelier_photos to authenticated;
create policy project_read on public.atelier_photos for select to authenticated using(deleted_at is null and public.erp_role_for(project_id) is not null);
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('atelier-photos','atelier-photos',false,5242880,array['image/jpeg','image/png']) on conflict(id) do nothing;

create function public.can_manage_atelier_photo(p_path text) returns boolean language plpgsql stable security definer set search_path='' as $$
declare parts text[];project uuid;item uuid;
begin
 parts:=string_to_array(p_path,'/');
 if coalesce(array_length(parts,1),0)<>3 or parts[3] !~ '^[0-9a-f-]{36}[.](jpg|png)$' then return false;end if;
 begin project:=parts[1]::uuid;item:=parts[2]::uuid;exception when invalid_text_representation then return false;end;
 return coalesce(public.erp_hq() and public.erp_role_for(project) in ('accountant','finance') and exists(select 1 from public.atelier_catalog c join public.projects p on p.id=c.project_id where c.item_id=item and c.project_id=project and p.code='atelier'),false);
end $$;
create function public.can_read_atelier_photo(p_path text) returns boolean language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.atelier_photos where storage_path=p_path and deleted_at is null and public.erp_role_for(project_id) is not null)
$$;
create policy atelier_photo_upload on storage.objects for insert to authenticated with check(bucket_id='atelier-photos' and public.can_manage_atelier_photo(name));
create policy atelier_photo_read on storage.objects for select to authenticated using(bucket_id='atelier-photos' and public.can_read_atelier_photo(name));
-- Failed registrations can be cleaned up without allowing removal of registered images.
create policy atelier_photo_cleanup_read on storage.objects for select to authenticated using(bucket_id='atelier-photos' and public.can_manage_atelier_photo(name) and not exists(select 1 from public.atelier_photos p where p.storage_path=name));
create policy atelier_photo_cleanup on storage.objects for delete to authenticated using(bucket_id='atelier-photos' and public.can_manage_atelier_photo(name) and not exists(select 1 from public.atelier_photos p where p.storage_path=name));

create function public.register_atelier_photo(p_project uuid,p_item uuid,p_path text,p_name text,p_type text) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid; photo_count integer;
begin
 if p_path is null or not public.can_manage_atelier_photo(p_path) or split_part(p_path,'/',1)<>p_project::text or split_part(p_path,'/',2)<>p_item::text then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 if p_type is null or p_type not in ('image/jpeg','image/png') or (p_type='image/jpeg' and right(p_path,4)<>'.jpg') or (p_type='image/png' and right(p_path,4)<>'.png') then raise exception 'Invalid image type';end if;
 if not exists(select 1 from storage.objects where bucket_id='atelier-photos' and name=p_path) then raise exception 'Upload image first';end if;
 select count(*) into photo_count from public.atelier_photos where item_id=p_item and deleted_at is null;
 if photo_count>=8 then raise exception 'Maximum 8 images per piece';end if;
 insert into public.atelier_photos(item_id,project_id,storage_path,original_name,content_type,is_cover,created_by) values(p_item,p_project,p_path,p_name,p_type,photo_count=0,auth.uid()) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'atelier_photo_add',result,jsonb_build_object('item',p_item,'name',p_name));return result;
end $$;
create function public.change_atelier_photo(p_photo uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
declare photo public.atelier_photos;
begin
 select * into photo from public.atelier_photos where id=p_photo;
 if not found or not public.can_manage_atelier_photo(photo.storage_path) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=photo.project_id for update;
 select * into photo from public.atelier_photos where id=p_photo for update;
 if photo.deleted_at is not null then raise exception 'Image already removed';end if;
 if p_action='cover' then
  update public.atelier_photos set is_cover=false where item_id=photo.item_id and deleted_at is null;
  update public.atelier_photos set is_cover=true where id=p_photo;
 elsif p_action='remove' then
  update public.atelier_photos set deleted_at=now(),is_cover=false where id=p_photo;
  if photo.is_cover then update public.atelier_photos set is_cover=true where id=(select id from public.atelier_photos where item_id=photo.item_id and deleted_at is null order by created_at,id limit 1);end if;
 else raise exception 'Invalid photo action';end if;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data) values(photo.project_id,auth.uid(),'atelier_photo_'||p_action,p_photo,to_jsonb(photo));
end $$;

create or replace view public.atelier_catalog_list with(security_invoker=true) as
select c.item_id,c.project_id,c.code,i.name,c.kind,c.purpose,c.size,c.color,c.description,c.rental_price::text rental_price,c.sale_price::text sale_price,c.active,c.version,
 exists(select 1 from public.rental_bookings b join public.atelier_booking_details d on d.booking_id=b.id where b.item_id=c.item_id and b.project_id=c.project_id and b.status='confirmed' and d.stage in ('out','returned','cleaning')) unavailable,
 (select storage_path from public.atelier_photos where item_id=c.item_id and deleted_at is null and is_cover limit 1) cover_path
from public.atelier_catalog c join public.inventory_items i on i.id=c.item_id and i.project_id=c.project_id;

-- Preserve photos when an administrator's Auth identity is removed.
create or replace function public.release_deleted_user_documents(p_user uuid) returns void language plpgsql security definer set search_path='' as $$ begin
 if not exists(select 1 from public.users_profile where id=p_user and deleted_at is not null and not active) then raise exception 'Archive ERP access first';end if;
 if exists(select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner_id') then execute 'update storage.objects set owner_id=null where bucket_id in ($1,$2) and owner_id=$3' using 'erp-documents','atelier-photos',p_user::text;end if;
 if exists(select 1 from information_schema.columns where table_schema='storage' and table_name='objects' and column_name='owner') then execute 'update storage.objects set owner=null where bucket_id in ($1,$2) and owner=$3' using 'erp-documents','atelier-photos',p_user;end if;
end $$;
revoke all on function public.can_manage_atelier_photo(text),public.can_read_atelier_photo(text),public.register_atelier_photo(uuid,uuid,text,text,text),public.change_atelier_photo(uuid,text) from public,anon;
grant execute on function public.can_manage_atelier_photo(text),public.can_read_atelier_photo(text),public.register_atelier_photo(uuid,uuid,text,text,text),public.change_atelier_photo(uuid,text) to authenticated;
commit;
