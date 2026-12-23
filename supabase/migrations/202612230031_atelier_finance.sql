begin;
create view public.atelier_sale_inventory with(security_invoker=true) as select i.* from public.inventory_item_balances i left join public.atelier_catalog c on c.item_id=i.id and c.project_id=i.project_id where c.item_id is null or c.purpose='sale';
grant select on public.atelier_sale_inventory to authenticated;
create function public.guard_atelier_rental_stock() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if exists(select 1 from public.atelier_catalog where item_id=new.item_id and project_id=new.project_id and purpose='rental') then raise exception 'Rental pieces use asset accounts and cannot move through sale inventory';end if;return new;
end $$;
create trigger atelier_rental_stock_intent before insert on public.inventory_intents for each row execute function public.guard_atelier_rental_stock();
create trigger atelier_rental_stock_post before insert on public.inventory_movements for each row execute function public.guard_atelier_rental_stock();
create function public.guard_atelier_purpose_change() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if new.purpose='rental' and (tg_op='INSERT' or old.purpose is distinct from new.purpose) and exists(select 1 from public.inventory_items where id=new.item_id and (quantity<>0 or value<>0)) then raise exception 'Clear stock and review asset reclassification before switching to rental';end if;return new;
end $$;
create trigger atelier_purpose_stock_guard before insert or update of purpose on public.atelier_catalog for each row execute function public.guard_atelier_purpose_change();
revoke all on function public.guard_atelier_rental_stock(),public.guard_atelier_purpose_change() from public,anon,authenticated;
create table public.atelier_customers(
 id uuid primary key default gen_random_uuid(),project_id uuid not null references public.projects(id),
 name text not null check(length(trim(name)) between 1 and 200),phone text not null check(length(trim(phone)) between 1 and 40),
 address text not null default '' check(length(address)<=500),measurements text not null default '' check(length(measurements)<=1000),notes text not null default '' check(length(notes)<=2000),
 active boolean not null default true,version integer not null default 1,unique(id,project_id)
);
create table public.atelier_booking_customers(booking_id uuid primary key references public.rental_bookings(id),customer_id uuid not null,project_id uuid not null,foreign key(customer_id,project_id) references public.atelier_customers(id,project_id));
alter table public.atelier_customers enable row level security;
alter table public.atelier_booking_customers enable row level security;
revoke all on public.atelier_customers,public.atelier_booking_customers from public,anon,authenticated;
grant select on public.atelier_customers,public.atelier_booking_customers to authenticated;
create policy project_read on public.atelier_customers for select to authenticated using(public.erp_role_for(project_id) is not null);
create policy project_read on public.atelier_booking_customers for select to authenticated using(public.erp_role_for(project_id) is not null);
create function public.save_atelier_customer(p_project uuid,p_id uuid,p_data jsonb,p_version integer default 0) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;old public.atelier_customers;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 if p_id is not null then
  select * into old from public.atelier_customers where id=p_id and project_id=p_project for update;
  if not found or old.version<>p_version then raise exception 'Customer changed or not found; refresh and retry';end if;
 elsif p_version<>0 then raise exception 'Invalid customer version';end if;
 result:=coalesce(p_id,gen_random_uuid());
 insert into public.atelier_customers(id,project_id,name,phone,address,measurements,notes,active) values(result,p_project,trim(p_data->>'name'),trim(p_data->>'phone'),coalesce(p_data->>'address',''),coalesce(p_data->>'measurements',''),coalesce(p_data->>'notes',''),coalesce((p_data->>'active')::boolean,true))
 on conflict(id) do update set name=excluded.name,phone=excluded.phone,address=excluded.address,measurements=excluded.measurements,notes=excluded.notes,active=excluded.active,version=public.atelier_customers.version+1;
 insert into public.audit_log(project_id,actor,action,entity_id,before_data,after_data) values(p_project,auth.uid(),'atelier_customer',result,to_jsonb(old),p_data);return result;
end $$;
revoke all on function public.save_atelier_customer(uuid,uuid,jsonb,integer) from public,anon;
grant execute on function public.save_atelier_customer(uuid,uuid,jsonb,integer) to authenticated;
insert into public.project_account_roles values
 ('rental_receivable','عملاء إيجار الأتيليه','asset','الأتيليه',array['atelier']),
 ('bag_revenue','إيراد تأجير الشنط','revenue','الأتيليه',array['atelier']),
 ('bag_advance','دفعات إيجار الشنط المقدمة','liability','الأتيليه',array['atelier']),
 ('bag_deposit','تأمينات الشنط المستردة','liability','الأتيليه',array['atelier']) on conflict do nothing;
insert into public.project_account_links(project_id,role,account_id)
select p.id,v.role,a.id from public.projects p cross join(values('rental_receivable','1615'),('bag_revenue','4112'),('bag_advance','2344'),('bag_deposit','2396')) v(role,code) join public.accounts a on a.project_id=p.id and a.code=v.code and a.active where p.code='atelier' on conflict do nothing;

-- Existing bookings require an explicit accounting review before using the new ledger.
create table public.atelier_finance_profiles(booking_id uuid primary key references public.rental_bookings(id),review_note text not null check(length(trim(review_note)) between 1 and 1000),account_snapshot jsonb,created_by uuid references auth.users(id) on delete set null,created_at timestamptz not null default now());
create table public.atelier_finance_events(
 entry_id uuid primary key references public.journal_entries(id),booking_id uuid not null references public.atelier_finance_profiles(booking_id),project_id uuid not null references public.projects(id),
 kind text not null check(kind in ('advance_receipt','advance_refund','deposit_receipt','deposit_refund','recognition','rent_collection')),
 amount numeric(18,2) not null check(amount>0),advance_used numeric(18,2) not null default 0 check(advance_used>=0 and advance_used<=amount),
 check(kind='recognition' or advance_used=0)
);
alter table public.atelier_finance_profiles enable row level security;
alter table public.atelier_finance_events enable row level security;
revoke all on public.atelier_finance_profiles,public.atelier_finance_events from public,anon,authenticated;
grant select on public.atelier_finance_profiles,public.atelier_finance_events to authenticated;
create policy project_read on public.atelier_finance_profiles for select to authenticated using(exists(select 1 from public.rental_bookings b where b.id=booking_id and public.erp_role_for(b.project_id) is not null));
create policy project_read on public.atelier_finance_events for select to authenticated using(public.erp_role_for(project_id) is not null);
create view public.atelier_finance_balances with(security_invoker=true) as
select b.id booking_id,b.project_id,b.customer,b.item_name,b.status,b.stage,b.starts_at,b.amount,b.deposit,f.booking_id is not null enrolled,
 coalesce(t.advance_balance,0)::text advance_balance,coalesce(t.deposit_balance,0)::text deposit_balance,coalesce(t.receivable,0)::text receivable,coalesce(t.recognized,0)::text recognized
from public.atelier_booking_board b left join public.atelier_finance_profiles f on f.booking_id=b.id
left join lateral(select
 sum(case when x.kind='advance_receipt' then x.amount when x.kind='advance_refund' then -x.amount when x.kind='recognition' then -x.advance_used else 0 end) advance_balance,
 sum(case when x.kind='deposit_receipt' then x.amount when x.kind='deposit_refund' then -x.amount else 0 end) deposit_balance,
 sum(case when x.kind='recognition' then x.amount-x.advance_used when x.kind='rent_collection' then -x.amount else 0 end) receivable,
 sum(case when x.kind='recognition' then x.amount else 0 end) recognized
 from public.atelier_finance_events x join public.journal_entries e on e.id=x.entry_id and e.status='posted' where x.booking_id=b.id) t on true;
create view public.atelier_finance_event_list with(security_invoker=true) as select x.entry_id,x.booking_id,x.project_id,x.kind,x.amount::text amount,x.advance_used::text advance_used,e.date,e.description,e.status,e.entry_no from public.atelier_finance_events x join public.journal_entries e on e.id=x.entry_id where e.status<>'deleted';
grant select on public.atelier_finance_balances,public.atelier_finance_event_list to authenticated;

create function public.enroll_atelier_finance(p_booking uuid,p_note text) returns void language plpgsql security definer set search_path='' as $$
declare b public.rental_bookings;
begin
 select * into b from public.rental_bookings where id=p_booking;
 if not found or not public.erp_hq() or public.erp_role_for(b.project_id) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=b.project_id and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 insert into public.atelier_finance_profiles(booking_id,review_note,created_by) values(p_booking,p_note,auth.uid());
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(b.project_id,auth.uid(),'atelier_finance_enroll',p_booking,jsonb_build_object('review',p_note));
end $$;
create function public.create_atelier_booking(p_project uuid,p_item uuid,p_customer text,p_start timestamptz,p_end timestamptz,p_amount text,p_deposit text,p_customer_id uuid default null) returns uuid language plpgsql security definer set search_path='' as $$
declare result uuid;customer public.atelier_customers;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 if not exists(select 1 from public.projects where id=p_project and code='atelier') or not exists(select 1 from public.atelier_catalog where item_id=p_item and project_id=p_project and active and purpose='rental') then raise exception 'Select an active atelier rental piece';end if;
 if p_customer_id is not null then
  select * into customer from public.atelier_customers where id=p_customer_id and project_id=p_project and active;
  if not found then raise exception 'Select an active atelier customer';end if;p_customer:=customer.name;
 end if;
 result:=public.create_rental_booking(p_project,p_item,p_customer,p_start,p_end,p_amount,p_deposit);
 if p_customer_id is not null then
  insert into public.atelier_booking_customers values(result,p_customer_id,p_project);
  insert into public.atelier_booking_details(booking_id,phone,measurements) values(result,customer.phone,customer.measurements);
 end if;
 insert into public.atelier_finance_profiles(booking_id,review_note,created_by) values(result,'New booking created in integrated atelier',auth.uid());return result;
end $$;

create function public.save_atelier_finance(p_entry uuid,p_booking uuid,p_kind text,p_amount text,p_date date,p_method text default 'cash',p_description text default '') returns uuid language plpgsql security definer set search_path='' as $$
declare b public.rental_bookings;v numeric;used numeric:=0;balance record;bag boolean;snapshot jsonb;cash_account uuid;advance_account uuid;deposit_account uuid;customer_account uuid;revenue_account uuid;dr uuid;cr uuid;lines jsonb;
begin
 select * into b from public.rental_bookings where id=p_booking;
 if not found or not public.has_permission('draft',b.project_id) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=b.project_id and code='atelier' for update;
 if not found then raise exception 'Atelier access required';end if;
 if not exists(select 1 from public.atelier_finance_profiles where booking_id=p_booking) then raise exception 'Review and activate the legacy booking ledger first';end if;
 if p_kind is null or p_kind not in ('advance_receipt','advance_refund','deposit_receipt','deposit_refund','recognition','rent_collection') then raise exception 'Invalid atelier financial operation';end if;
 if p_amount is null or p_amount !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 v:=p_amount::numeric;if v<=0 then raise exception 'Positive amount required';end if;
 if b.status='cancelled' and p_kind not in ('advance_refund','deposit_refund') then raise exception 'Cancelled booking only permits refunds';end if;
 select * into balance from public.atelier_finance_balances where booking_id=p_booking;
 select exists(select 1 from public.atelier_catalog where item_id=b.item_id and kind='bag') into bag;
 select a.id into cash_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=b.project_id and l.role=p_method and p_method in ('cash','bank') and a.active and a.category='asset' and a.code like '17%';
 select a.id into advance_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=b.project_id and l.role=case when bag then 'bag_advance' else 'advance' end and a.active and a.category='liability';
 select a.id into deposit_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=b.project_id and l.role=case when bag then 'bag_deposit' else 'deposit' end and a.active and a.category='liability';
 select a.id into customer_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=b.project_id and l.role='rental_receivable' and a.active and a.category='asset';
 select a.id into revenue_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=b.project_id and l.role=case when bag then 'bag_revenue' else 'service_revenue' end and a.active and a.category='revenue';
 select account_snapshot into snapshot from public.atelier_finance_profiles where booking_id=p_booking;
 if snapshot is null then
  if advance_account is null or deposit_account is null or customer_account is null or revenue_account is null then raise exception 'Complete all atelier rental account links';end if;
  snapshot:=jsonb_build_object('advance',advance_account,'deposit',deposit_account,'customer',customer_account,'revenue',revenue_account);
  update public.atelier_finance_profiles set account_snapshot=snapshot where booking_id=p_booking;
 else
  advance_account:=(snapshot->>'advance')::uuid;deposit_account:=(snapshot->>'deposit')::uuid;customer_account:=(snapshot->>'customer')::uuid;revenue_account:=(snapshot->>'revenue')::uuid;
  if (select count(*) from public.accounts where project_id=b.project_id and active and ((id in (advance_account,deposit_account) and category='liability') or (id=customer_account and category='asset') or (id=revenue_account and category='revenue'))) < (select count(distinct value) from jsonb_each_text(snapshot)) then raise exception 'A booking account is inactive or has changed classification';end if;
 end if;
 if p_kind='recognition' then
  if balance.stage='reserved' or v<>b.amount or balance.recognized::numeric<>0 then raise exception 'Recognize the full contract once after delivery';end if;
  used:=least(balance.advance_balance::numeric,v);lines:='[]'::jsonb;
  if used>0 then lines:=lines||jsonb_build_array(jsonb_build_object('account_id',advance_account,'debit',used::text,'credit','0'));end if;
  if v>used then lines:=lines||jsonb_build_array(jsonb_build_object('account_id',customer_account,'debit',(v-used)::text,'credit','0'));end if;
  lines:=lines||jsonb_build_array(jsonb_build_object('account_id',revenue_account,'debit','0','credit',v::text));
 else
  if cash_account is null then raise exception 'Configure the cash or bank link';end if;
  if p_kind='advance_receipt' then
   if balance.recognized::numeric>0 or v+balance.advance_balance::numeric>b.amount then raise exception 'Advance exceeds contract or income already recognized';end if;dr:=cash_account;cr:=advance_account;
  elsif p_kind='advance_refund' then if v>balance.advance_balance::numeric then raise exception 'Refund exceeds advance balance';end if;dr:=advance_account;cr:=cash_account;
  elsif p_kind='deposit_receipt' then if v+balance.deposit_balance::numeric>b.deposit then raise exception 'Deposit exceeds contractual deposit';end if;dr:=cash_account;cr:=deposit_account;
  elsif p_kind='deposit_refund' then if v>balance.deposit_balance::numeric then raise exception 'Refund exceeds deposit balance';end if;dr:=deposit_account;cr:=cash_account;
  else if v>balance.receivable::numeric then raise exception 'Collection exceeds rental receivable';end if;dr:=cash_account;cr:=customer_account;end if;
  if dr is null or cr is null or dr=cr then raise exception 'Missing or conflicting atelier account links';end if;
  lines:=jsonb_build_array(jsonb_build_object('account_id',dr,'debit',v::text,'credit','0'),jsonb_build_object('account_id',cr,'debit','0','credit',v::text));
 end if;
 if exists(select 1 from jsonb_array_elements(lines) l where (l->>'account_id') is null) then raise exception 'Complete atelier account links before saving';end if;
 perform public.save_journal(b.project_id,p_entry,p_date,coalesce(nullif(trim(p_description),''),'Atelier '||p_kind||' / '||b.customer),lines,0);
 insert into public.atelier_finance_events values(p_entry,p_booking,b.project_id,p_kind,v,used);
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(b.project_id,auth.uid(),'atelier_finance_draft',p_entry,jsonb_build_object('booking',p_booking,'kind',p_kind));return p_entry;
end $$;

-- Recheck balances on every posting, unposting and deletion, including competing drafts.
create function public.validate_atelier_finance() returns trigger language plpgsql security definer set search_path='' as $$
declare ev public.atelier_finance_events;b public.rental_bookings;adv numeric;dep numeric;rec numeric;recognized numeric;n integer;stage text;
begin
 select * into ev from public.atelier_finance_events where entry_id=new.id;
 if not found then return new;end if;
 select * into b from public.rental_bookings where id=ev.booking_id;
 select coalesce((select d.stage from public.atelier_booking_details d where d.booking_id=b.id),'reserved') into stage;
 if new.status='posted' and old.status<>'posted' then
  if b.status='cancelled' and ev.kind not in ('advance_refund','deposit_refund') then raise exception 'Cancelled booking only permits refunds';end if;
  if ev.kind='recognition' and (stage='reserved' or ev.amount<>b.amount or new.date<(b.starts_at at time zone 'Africa/Cairo')::date) then raise exception 'Delivery and full contract recognition on a valid service date required';end if;
 end if;
 select coalesce(sum(case when x.kind='advance_receipt' then x.amount when x.kind='advance_refund' then -x.amount when x.kind='recognition' then -x.advance_used else 0 end),0),
 coalesce(sum(case when x.kind='deposit_receipt' then x.amount when x.kind='deposit_refund' then -x.amount else 0 end),0),
 coalesce(sum(case when x.kind='recognition' then x.amount-x.advance_used when x.kind='rent_collection' then -x.amount else 0 end),0),
 coalesce(sum(case when x.kind='recognition' then x.amount else 0 end),0),count(*) filter(where x.kind='recognition') into adv,dep,rec,recognized,n
 from public.atelier_finance_events x join public.journal_entries e on e.id=x.entry_id where x.booking_id=b.id and case when e.id=new.id then new.status else e.status end='posted';
 if adv<0 or adv>b.amount or dep<0 or dep>b.deposit or rec<0 or recognized>b.amount or n>1 or (n>0 and adv<>0) then raise exception 'Atelier balance conflict: refresh balances and recreate the draft';end if;
 if exists(with daily as (
  select e.date,sum(case when x.kind='advance_receipt' then x.amount when x.kind='advance_refund' then -x.amount when x.kind='recognition' then -x.advance_used else 0 end) a,
  sum(case when x.kind='deposit_receipt' then x.amount when x.kind='deposit_refund' then -x.amount else 0 end) d,
  sum(case when x.kind='recognition' then x.amount-x.advance_used when x.kind='rent_collection' then -x.amount else 0 end) r
  from public.atelier_finance_events x join public.journal_entries e on e.id=x.entry_id where x.booking_id=b.id and case when e.id=new.id then new.status else e.status end='posted' group by e.date
 ), running as(select sum(a) over(order by date) a,sum(d) over(order by date) d,sum(r) over(order by date) r from daily)
 select 1 from running where a<0 or d<0 or r<0) then raise exception 'Payment date produces a negative historical booking balance';end if;
 return new;
end $$;
create trigger validate_atelier_finance before update of status on public.journal_entries for each row execute function public.validate_atelier_finance();
create function public.protect_atelier_finance_lines() returns trigger language plpgsql security definer set search_path='' as $$ begin
 if exists(select 1 from public.atelier_finance_events where entry_id=old.entry_id) then raise exception 'Atelier financial lines are immutable; recreate the draft';end if;
 return old;
end $$;
create trigger atelier_finance_lines before update or delete on public.journal_lines for each row execute function public.protect_atelier_finance_lines();
create function public.atelier_workspace_summary(p_project uuid) returns jsonb language plpgsql stable security invoker set search_path='' as $$ begin
 if public.erp_role_for(p_project) is null or not exists(select 1 from public.projects p where p.id=p_project and p.code='atelier') then raise exception 'Atelier access required';end if;
 return jsonb_build_object(
 'pieces',(select count(*) from public.atelier_catalog where project_id=p_project and active),
 'reserved',(select count(*) from public.atelier_booking_board where project_id=p_project and status='confirmed' and stage='reserved'),
 'out',(select count(*) from public.atelier_booking_board where project_id=p_project and status='confirmed' and stage='out'),
 'overdue',(select count(*) from public.atelier_booking_board where project_id=p_project and status='confirmed' and stage='out' and ends_at<now()),
 'service',(select count(*) from public.atelier_booking_board where project_id=p_project and status='confirmed' and stage in ('returned','cleaning')),
 'receivable',(select coalesce(sum(receivable::numeric),0)::text from public.atelier_finance_balances where project_id=p_project and enrolled),
 'deposits',(select coalesce(sum(deposit_balance::numeric),0)::text from public.atelier_finance_balances where project_id=p_project and enrolled));
end $$;
revoke all on function public.atelier_workspace_summary(uuid) from public,anon;
grant execute on function public.atelier_workspace_summary(uuid) to authenticated;
revoke all on function public.enroll_atelier_finance(uuid,text),public.create_atelier_booking(uuid,uuid,text,timestamptz,timestamptz,text,text,uuid),public.save_atelier_finance(uuid,uuid,text,text,date,text,text),public.validate_atelier_finance(),public.protect_atelier_finance_lines() from public,anon;
grant execute on function public.enroll_atelier_finance(uuid,text),public.create_atelier_booking(uuid,uuid,text,timestamptz,timestamptz,text,text,uuid),public.save_atelier_finance(uuid,uuid,text,text,date,text,text) to authenticated;
commit;
