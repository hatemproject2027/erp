begin;
create table public.rental_bookings(id uuid primary key default gen_random_uuid(),project_id uuid not null references public.projects(id),item_id uuid not null,customer text not null check(length(trim(customer))>0),starts_at timestamptz not null,ends_at timestamptz not null,amount numeric(18,2) not null check(amount>=0),deposit numeric(18,2) not null default 0 check(deposit>=0),status text not null default 'confirmed' check(status in ('confirmed','cancelled')),created_by uuid not null references auth.users(id),created_at timestamptz not null default now(),foreign key(item_id,project_id) references public.inventory_items(id,project_id),check(ends_at>starts_at));
create index rental_overlap on public.rental_bookings(project_id,item_id,starts_at,ends_at) where status='confirmed';
alter table public.rental_bookings enable row level security;
revoke all on public.rental_bookings from public,anon,authenticated;
grant select on public.rental_bookings to authenticated;
create policy project_read on public.rental_bookings for select to authenticated using(public.erp_role_for(project_id) is not null);
create function public.create_rental_booking(p_project uuid,p_item uuid,p_customer text,p_start timestamptz,p_end timestamptz,p_amount text,p_deposit text) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project and code in ('atelier','football') for update;
 if not found then raise exception 'Rentals supported for atelier and football projects only';end if;
 if p_start is null or p_end is null or p_end<=p_start then raise exception 'Invalid rental period';end if;
 if p_amount is null or p_amount !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' or p_deposit is null or p_deposit !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 if exists(select 1 from public.fiscal_locks where project_id=p_project and (p_start at time zone 'Africa/Cairo')::date<=locked_through) then raise exception 'Fiscal period locked';end if;
 if exists(select 1 from public.rental_bookings where project_id=p_project and item_id=p_item and status='confirmed' and starts_at<p_end and ends_at>p_start) then raise exception 'Resource is already booked in this period';end if;
 insert into public.rental_bookings(project_id,item_id,customer,starts_at,ends_at,amount,deposit,created_by) values(p_project,p_item,trim(p_customer),p_start,p_end,p_amount::numeric,p_deposit::numeric,auth.uid()) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'create_rental',result,jsonb_build_object('item',p_item,'start',p_start,'end',p_end));return result;
end $$;
create function public.cancel_rental_booking(p_id uuid) returns void language plpgsql security definer set search_path='' as $$
declare booking public.rental_bookings;
begin
 select * into booking from public.rental_bookings where id=p_id;
 if not found then raise exception 'Booking not found';end if;
 if not public.erp_hq() or public.erp_role_for(booking.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=booking.project_id for update;
 select * into booking from public.rental_bookings where id=p_id for update;
 if booking.status<>'confirmed' then raise exception 'Booking already cancelled';end if;
 if exists(select 1 from public.fiscal_locks where project_id=booking.project_id and (booking.starts_at at time zone 'Africa/Cairo')::date<=locked_through) then raise exception 'Fiscal period locked';end if;
 update public.rental_bookings set status='cancelled' where id=p_id;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data) values(booking.project_id,auth.uid(),'cancel_rental',p_id,to_jsonb(booking));
end $$;
create view public.rental_booking_list with(security_invoker=true) as select b.id,b.project_id,b.item_id,i.name item_name,b.customer,b.starts_at,b.ends_at,b.amount::text amount,b.deposit::text deposit,b.status from public.rental_bookings b join public.inventory_items i on i.id=b.item_id;
grant select on public.rental_booking_list to authenticated;
revoke all on function public.create_rental_booking(uuid,uuid,text,timestamptz,timestamptz,text,text),public.cancel_rental_booking(uuid) from public,anon;
grant execute on function public.create_rental_booking(uuid,uuid,text,timestamptz,timestamptz,text,text),public.cancel_rental_booking(uuid) to authenticated;
commit;
