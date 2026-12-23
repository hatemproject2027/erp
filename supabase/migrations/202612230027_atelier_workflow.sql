begin;
create or replace function public.atelier_account_summary(p_project uuid) returns table(code text,name text,category text,balance text,has_activity boolean) language plpgsql stable security invoker set search_path='' as $$ begin
 if public.erp_role_for(p_project) is null or not exists(select 1 from public.projects p where p.id=p_project and p.code='atelier') then raise exception 'Atelier access required';end if;
 return query select a.code,a.name,a.category,coalesce(sum(l.debit-l.credit),0)::text,count(l.id)>0 from public.accounts a left join (public.journal_lines l join public.journal_entries e on e.id=l.entry_id and e.status='posted') on l.account_id=a.id where a.project_id=p_project and a.code in ('1130','1131','1511','1512','1615','1616','1194','1196','1197','2342','2343','2344','2391','2394','2395','2396','4110','4111','4112','4113','4114','4914','5110','5111','5112','5120','5121','5122','5123','5124','6220','6221','6222') group by a.id,a.code,a.name,a.category order by a.code;
end $$;
-- Operational states are independent of financial settlement and preserve the original booking.
create table public.atelier_booking_details(
 booking_id uuid primary key references public.rental_bookings(id),
 phone text not null default '' check(length(phone)<=40),
 measurements text not null default '' check(length(measurements)<=1000),
 notes text not null default '' check(length(notes)<=2000),
 fitting_at timestamptz,
 stage text not null default 'reserved' check(stage in ('reserved','out','returned','cleaning','completed')),
 updated_at timestamptz not null default now()
);
alter table public.atelier_booking_details enable row level security;
revoke all on public.atelier_booking_details from public,anon,authenticated;
grant select on public.atelier_booking_details to authenticated;
create policy project_read on public.atelier_booking_details for select to authenticated using(exists(select 1 from public.rental_bookings b where b.id=booking_id and public.erp_role_for(b.project_id) is not null));
create view public.atelier_booking_board with(security_invoker=true) as
select b.*,coalesce(d.stage,'reserved') stage,coalesce(d.phone,'') phone,coalesce(d.measurements,'') measurements,coalesce(d.notes,'') notes,d.fitting_at,d.updated_at
from public.rental_booking_list b join public.projects p on p.id=b.project_id and p.code='atelier' left join public.atelier_booking_details d on d.booking_id=b.id;
grant select on public.atelier_booking_board to authenticated;

create function public.save_atelier_details(p_booking uuid,p_phone text,p_measurements text,p_notes text,p_fitting timestamptz default null) returns void language plpgsql security definer set search_path='' as $$
declare b public.rental_bookings;
begin
 select * into b from public.rental_bookings where id=p_booking;
 if not found or not public.has_permission('draft',b.project_id) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=b.project_id and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 select * into b from public.rental_bookings where id=p_booking for update;
 if b.status<>'confirmed' then raise exception 'Booking cancelled';end if;
 insert into public.atelier_booking_details(booking_id,phone,measurements,notes,fitting_at) values(p_booking,coalesce(trim(p_phone),''),coalesce(p_measurements,''),coalesce(p_notes,''),p_fitting)
 on conflict(booking_id) do update set phone=excluded.phone,measurements=excluded.measurements,notes=excluded.notes,fitting_at=excluded.fitting_at,updated_at=now();
 insert into public.audit_log(project_id,actor,action,entity_id) values(b.project_id,auth.uid(),'atelier_details',p_booking);
end $$;

create function public.advance_atelier_booking(p_booking uuid,p_expected text,p_stage text) returns void language plpgsql security definer set search_path='' as $$
declare b public.rental_bookings; current_stage text;
begin
 select * into b from public.rental_bookings where id=p_booking;
 if not found or not public.has_permission('draft',b.project_id) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=b.project_id and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 select * into b from public.rental_bookings where id=p_booking for update;
 if b.status<>'confirmed' then raise exception 'Booking cancelled';end if;
 select coalesce((select stage from public.atelier_booking_details where booking_id=p_booking),'reserved') into current_stage;
 if p_expected is distinct from current_stage then raise exception 'Booking changed; refresh and retry';end if;
 if not coalesce((current_stage='reserved' and p_stage='out') or (current_stage='out' and p_stage='returned') or (current_stage='returned' and p_stage='cleaning') or (current_stage='cleaning' and p_stage='completed'),false) then raise exception 'Invalid atelier transition';end if;
 if p_stage='out' and exists(select 1 from public.atelier_booking_details d join public.rental_bookings other on other.id=d.booking_id where other.project_id=b.project_id and other.item_id=b.item_id and other.id<>b.id and other.status='confirmed' and d.stage in ('out','returned','cleaning')) then raise exception 'Item is out or awaiting cleaning';end if;
 insert into public.atelier_booking_details(booking_id,stage) values(p_booking,p_stage) on conflict(booking_id) do update set stage=excluded.stage,updated_at=now();
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(b.project_id,auth.uid(),'atelier_stage',p_booking,jsonb_build_object('stage',current_stage),jsonb_build_object('stage',p_stage));
end $$;

-- Prevent cancelling a delivered booking through the older generic booking screen.
create function public.guard_atelier_cancellation() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.status='cancelled' and old.status='confirmed' and exists(select 1 from public.atelier_booking_details where booking_id=new.id and stage<>'reserved') then raise exception 'Cannot cancel a delivered atelier booking';end if;
 return new;
end $$;
create trigger atelier_cancel_guard before update of status on public.rental_bookings for each row execute function public.guard_atelier_cancellation();
revoke all on function public.save_atelier_details(uuid,text,text,text,timestamptz),public.advance_atelier_booking(uuid,text,text),public.guard_atelier_cancellation() from public,anon;
grant execute on function public.save_atelier_details(uuid,text,text,text,timestamptz),public.advance_atelier_booking(uuid,text,text) to authenticated;
commit;
