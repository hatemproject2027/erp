begin;
create table public.project_account_roles(role text primary key,label text not null,category text not null,section text not null,projects text[]);
insert into public.project_account_roles values
 ('cash','الصندوق','asset','التسويات',null),('bank','البنك','asset','التسويات',null),('receivable','العملاء','asset','التسويات',null),('payable','الموردون / المقاولون','liability','التسويات',null),
 ('stock','المخزون الافتراضي','asset','المخزون',null),('stock_revenue','إيراد بيع المخزون','revenue','المخزون',null),('stock_cost','تكلفة المخزون المباع','expense','المخزون',null),('issue_target','الصرف الداخلي / تكلفة التنفيذ','expense','المخزون',array['real_estate','materials','atelier','football']),
 ('service_revenue','إيراد الخدمات / التأجير','revenue','الفواتير',null),('expense','مصروف الفواتير غير المخزنية','expense','الفواتير',null),('input_tax','ضريبة المدخلات','asset','الفواتير',null),('output_tax','ضريبة المخرجات','liability','الفواتير',null),('advance','دفعات العملاء المقدمة','liability','الحجوزات والعقود',null),
 ('wip','أعمال تحت التنفيذ','asset','التطوير',array['development']),('materials_issue','مواد محملة على أعمال التنفيذ','asset','التطوير',array['development']),('finished_stock','وحدات تامة جاهزة','asset','التطوير',array['development']),
 ('iron_stock','مخزون الحديد','asset','مواد البناء',array['materials']),('cement_stock','مخزون الأسمنت','asset','مواد البناء',array['materials']),
 ('rental_asset','فساتين التأجير','asset','الأتيليه',array['atelier']),('bag_asset','شنط التأجير','asset','الأتيليه',array['atelier']),('deposit','تأمينات العملاء المستردة','liability','الأتيليه',array['atelier']);
alter table public.project_account_roles enable row level security;
revoke all on public.project_account_roles from public,anon,authenticated;
grant select on public.project_account_roles to authenticated;
create policy authenticated_read on public.project_account_roles for select to authenticated using(true);
create table public.project_account_links(
 project_id uuid not null references public.projects(id),role text not null references public.project_account_roles(role),account_id uuid not null,
 primary key(project_id,role),foreign key(account_id,project_id) references public.accounts(id,project_id)
);
alter table public.project_account_links enable row level security;
revoke all on public.project_account_links from public,anon,authenticated;
grant select on public.project_account_links to authenticated;
create policy project_read on public.project_account_links for select to authenticated using(public.erp_role_for(project_id) is not null);

insert into public.project_account_links(project_id,role,account_id)
select p.id,r.role,a.id from public.projects p cross join public.project_account_roles r
join public.accounts a on a.project_id=p.id and a.active and a.category=r.category and a.code=case r.role
 when 'cash' then '1710' when 'bank' then '1720' when 'receivable' then case when p.code='real_estate' then '1614' when p.code='atelier' then '1616' else '1610' end
 when 'payable' then case when p.code='development' then '2390' else '2310' end
 when 'stock' then case when p.code='real_estate' then '1520' when p.code='atelier' then '1511' else '1510' end
 when 'stock_revenue' then case when p.code='atelier' then '4113' else '4110' end
 when 'stock_cost' then case when p.code in ('real_estate','development','atelier') then '5111' else '5110' end
 when 'issue_target' then case when p.code='atelier' then '5120' when p.code='football' then '5112' else '5110' end
 when 'service_revenue' then case when p.code in ('atelier','football') then '4111' else '4110' end
 when 'expense' then case when p.code='atelier' then '5120' when p.code='football' then '5122' else '6210' end
 when 'input_tax' then '1630' when 'output_tax' then '2351' when 'advance' then case when p.code in ('real_estate','development','football') then '2342' when p.code='atelier' then '2343' else '2340' end
 when 'wip' then '1530' when 'materials_issue' then '1531' when 'finished_stock' then '1521' when 'iron_stock' then '1540' when 'cement_stock' then '1550'
 when 'rental_asset' then '1130' when 'bag_asset' then '1131' when 'deposit' then '2395' end
where r.projects is null or p.code=any(r.projects) on conflict do nothing;

create view public.project_account_link_status with(security_invoker=true) as
select p.id project_id,r.role,r.label,r.category,r.section,l.account_id,a.code,a.name,coalesce(a.active and a.category=r.category,false) ready
from public.projects p join public.project_account_roles r on r.projects is null or p.code=any(r.projects)
left join public.project_account_links l on l.project_id=p.id and l.role=r.role left join public.accounts a on a.id=l.account_id and a.project_id=p.id;
grant select on public.project_account_link_status to authenticated;
create function public.set_project_account_link(p_project uuid,p_role text,p_account uuid,p_previous uuid default null) returns void language plpgsql security definer set search_path='' as $$
declare expected_category text;old_account uuid;
begin
 if not public.erp_hq() or public.erp_role_for(p_project) not in ('accountant','finance') then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 select r.category into expected_category from public.project_account_roles r join public.projects p on p.id=p_project where r.role=p_role and (r.projects is null or p.code=any(r.projects));
 if not found then raise exception 'Unsupported accounting role for project';end if;
 if not exists(select 1 from public.accounts where id=p_account and project_id=p_project and active and category=expected_category) then raise exception 'Select an active account of the required category in this project';end if;
 if p_role in ('cash','bank') and not exists(select 1 from public.accounts where id=p_account and code like '17%') then raise exception 'Cash and bank links require a cash-group account (17xx)';end if;
 select account_id into old_account from public.project_account_links where project_id=p_project and role=p_role;
 if old_account is distinct from p_previous then raise exception 'Account link changed; refresh and retry';end if;
 insert into public.project_account_links values(p_project,p_role,p_account) on conflict(project_id,role) do update set account_id=excluded.account_id;
 insert into public.audit_log(project_id,actor,action,before_data,after_data) values(p_project,auth.uid(),'project_account_link',jsonb_build_object('role',p_role,'account',old_account),jsonb_build_object('role',p_role,'account',p_account));
end $$;
revoke all on function public.set_project_account_link(uuid,text,uuid,uuid) from public,anon;
grant execute on function public.set_project_account_link(uuid,text,uuid,uuid) to authenticated;
create or replace function public.save_inventory_priced(p_project uuid,p_id uuid,p_item uuid,p_operation text,p_quantity text,p_unit_price text,p_date date,p_description text,p_stock_account uuid,p_contra_account uuid,p_revenue_account uuid default null) returns uuid language plpgsql security definer set search_path='' as $$
declare cost_account uuid;q numeric;price numeric;total numeric;item public.inventory_items;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 if p_operation not in ('purchase','sale','issue') then raise exception 'Invalid operation';end if;
 if p_quantity is null or p_quantity !~ '^[0-9]{1,15}([.][0-9]{1,3})?$' then raise exception 'Invalid quantity precision';end if;
 if p_unit_price is null or p_unit_price !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid price precision';end if;
 q:=p_quantity::numeric;price:=p_unit_price::numeric;total:=round(q*price,2);
 if q<=0 or (p_operation<>'issue' and total<=0) then raise exception 'Positive quantity and price required';end if;
 perform 1 from public.projects where id=p_project for update;
 select * into item from public.inventory_items where id=p_item and project_id=p_project for update;
 if not found then raise exception 'Invalid item';end if;
 if not exists(select 1 from public.accounts where id=p_stock_account and project_id=p_project and active and category='asset') then raise exception 'Inventory account must be an active asset account';end if;
 if p_operation='sale' then
 if not exists(select 1 from public.accounts where id=p_revenue_account and project_id=p_project and active and category='revenue') then raise exception 'Select an active revenue account';end if;
 if not exists(select 1 from public.accounts where id=p_contra_account and project_id=p_project and active and category='asset') then raise exception 'Select a cash, bank or receivable account';end if;

 select a.id into cost_account from public.project_account_links l join public.accounts a on a.id=l.account_id and a.project_id=l.project_id where l.project_id=p_project and l.role='stock_cost' and a.active and a.category='expense';
 if cost_account is null then raise exception 'Configure an active stock cost account for this project';end if;
 perform public.save_inventory_draft(p_project,p_id,p_item,'out',p_quantity,'0',p_date,p_description,p_stock_account,cost_account);
 insert into public.journal_lines(entry_id,project_id,account_id,debit,credit,item_id,quantity,unit_price,unit_type) values
 (p_id,p_project,p_contra_account,total,0,p_item,q,price,item.unit),(p_id,p_project,p_revenue_account,0,total,p_item,q,price,item.unit);
 else
 perform public.save_inventory_draft(p_project,p_id,p_item,case when p_operation='purchase' then 'in' else 'out' end,p_quantity,total::text,p_date,p_description,p_stock_account,p_contra_account);
 end if;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'priced_inventory_draft',p_id,jsonb_build_object('operation',p_operation,'quantity',q::text,'unit_price',price::text,'total',total::text));
 return p_id;
end $$;
create or replace function public.save_invoice_payment(p_id uuid,p_invoice uuid,p_date date,p_amount text,p_cash_account uuid,p_description text) returns uuid language plpgsql security definer set search_path='' as $$
declare invoice public.invoices;original public.journal_entries;control uuid;v numeric;paid numeric;lines jsonb;
begin
 select * into invoice from public.invoices where id=p_invoice;
 if not found or not public.has_permission('draft',invoice.project_id) then raise exception 'Permission denied or invoice not found';end if;
 perform 1 from public.projects where id=invoice.project_id for update;
 select * into original from public.journal_entries where id=invoice.entry_id;
 if original.status<>'posted' or p_date<original.date then raise exception 'Posted invoice and valid payment date required';end if;
 if p_amount is null or p_amount !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 v:=p_amount::numeric;if v<=0 then raise exception 'Positive payment required';end if;
 select coalesce(sum(p.amount),0) into paid from public.invoice_payments p join public.journal_entries e on e.id=p.entry_id where p.invoice_id=p_invoice and e.status='posted';
 if v>invoice.net+invoice.tax-paid then raise exception 'Payment exceeds invoice outstanding';end if;
 if not exists(select 1 from public.accounts where id=p_cash_account and project_id=invoice.project_id and active and category='asset' and (code in ('1710','1720') or id in (select account_id from public.project_account_links where project_id=invoice.project_id and role in ('cash','bank')))) then raise exception 'Select project cash or bank account';end if;
 select l.account_id into control from public.journal_lines l join public.accounts a on a.id=l.account_id where l.entry_id=invoice.entry_id and a.category=case when invoice.kind='sale' then 'asset' else 'liability' end order by l.id limit 1;
 if control is null or control=p_cash_account then raise exception 'Invalid control or settlement account';end if;
 lines:=jsonb_build_array(jsonb_build_object('account_id',p_cash_account,'debit',case when invoice.kind='sale' then v::text else '0' end,'credit',case when invoice.kind='purchase' then v::text else '0' end),jsonb_build_object('account_id',control,'debit',case when invoice.kind='purchase' then v::text else '0' end,'credit',case when invoice.kind='sale' then v::text else '0' end));
 perform public.save_journal(invoice.project_id,p_id,p_date,p_description,lines,0);
 insert into public.invoice_payments values(p_id,p_invoice,invoice.project_id,v,p_cash_account);
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(invoice.project_id,auth.uid(),'payment_draft',p_id,jsonb_build_object('invoice',p_invoice,'amount',v::text));return p_id;
end $$;
commit;
