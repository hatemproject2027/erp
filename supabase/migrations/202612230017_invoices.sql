begin;
create table public.partners(id uuid primary key default gen_random_uuid(),project_id uuid not null references public.projects(id),name text not null check(length(trim(name)) between 1 and 150),kind text not null check(kind in ('customer','supplier','both')),unique(id,project_id));
create table public.invoices(id uuid primary key default gen_random_uuid(),project_id uuid not null,partner_id uuid not null,entry_id uuid not null unique,kind text not null check(kind in ('sale','purchase')),reference text not null,net numeric(18,2) not null check(net>0),tax numeric(18,2) not null check(tax>=0),due_date date not null,foreign key(partner_id,project_id) references public.partners(id,project_id),foreign key(entry_id,project_id) references public.journal_entries(id,project_id));
do $$ declare t text;begin foreach t in array array['partners','invoices'] loop execute format('alter table public.%I enable row level security',t);execute format('revoke all on public.%I from public,anon,authenticated',t);execute format('grant select on public.%I to authenticated',t);execute format('create policy project_read on public.%I for select to authenticated using(public.erp_role_for(project_id) is not null)',t);end loop;end $$;
create function public.create_partner(p_project uuid,p_name text,p_kind text) returns uuid language plpgsql security definer set search_path='' as $$ declare result uuid;begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 insert into public.partners(project_id,name,kind) values(p_project,trim(p_name),p_kind) returning id into result;
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'create_partner',result,jsonb_build_object('name',p_name,'kind',p_kind));return result;end $$;
create function public.create_invoice_draft(p_project uuid,p_id uuid,p_partner uuid,p_kind text,p_reference text,p_date date,p_due date,p_net text,p_tax text,p_control_account uuid,p_activity_account uuid,p_tax_account uuid default null) returns uuid language plpgsql security definer set search_path='' as $$
declare net_value numeric;tax_value numeric;lines jsonb;party public.partners;
begin
 if not public.has_permission('draft',p_project) then raise exception 'Permission denied';end if;
 perform 1 from public.projects where id=p_project for update;
 if p_kind not in ('sale','purchase') or p_due<p_date or p_due is null or p_reference is null or length(trim(p_reference))=0 then raise exception 'Invalid invoice';end if;
 if p_net is null or p_net !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' or p_tax is null or p_tax !~ '^[0-9]{1,16}([.][0-9]{1,2})?$' then raise exception 'Invalid monetary precision';end if;
 net_value:=p_net::numeric;tax_value:=p_tax::numeric;if net_value<=0 then raise exception 'Positive net amount required';end if;
 select * into party from public.partners where id=p_partner and project_id=p_project;
 if not found or (p_kind='sale' and party.kind='supplier') or (p_kind='purchase' and party.kind='customer') then raise exception 'Invalid partner';end if;
 if p_control_account=p_activity_account or p_tax_account in (p_control_account,p_activity_account) then raise exception 'Distinct accounts required';end if;
 if not exists(select 1 from public.accounts where id=p_control_account and project_id=p_project and active and category=case when p_kind='sale' then 'asset' else 'liability' end) then raise exception 'Invalid receivable/payable account';end if;
 if not exists(select 1 from public.accounts where id=p_activity_account and project_id=p_project and active and category=case when p_kind='sale' then 'revenue' else 'expense' end) then raise exception 'Choose revenue or non-stock expense account';end if;
 if tax_value>0 and not exists(select 1 from public.accounts where id=p_tax_account and project_id=p_project and active and category=case when p_kind='sale' then 'liability' else 'asset' end) then raise exception 'Select appropriate output/input tax account';end if;
 lines:=jsonb_build_array(jsonb_build_object('account_id',p_control_account,'debit',case when p_kind='sale' then (net_value+tax_value)::text else '0' end,'credit',case when p_kind='purchase' then (net_value+tax_value)::text else '0' end),jsonb_build_object('account_id',p_activity_account,'debit',case when p_kind='purchase' then net_value::text else '0' end,'credit',case when p_kind='sale' then net_value::text else '0' end));
 if tax_value>0 then lines:=lines||jsonb_build_array(jsonb_build_object('account_id',p_tax_account,'debit',case when p_kind='purchase' then tax_value::text else '0' end,'credit',case when p_kind='sale' then tax_value::text else '0' end));end if;
 perform public.save_journal(p_project,p_id,p_date,'فاتورة '||p_reference,lines,0);
 insert into public.invoices(id,project_id,partner_id,entry_id,kind,reference,net,tax,due_date) values(p_id,p_project,p_partner,p_id,p_kind,trim(p_reference),net_value,tax_value,p_due);
 insert into public.audit_log(project_id,actor,action,entity_id,after_data) values(p_project,auth.uid(),'invoice_draft',p_id,jsonb_build_object('reference',p_reference,'kind',p_kind,'partner',p_partner));return p_id;
end $$;
create view public.invoice_list with(security_invoker=true) as select i.id,i.project_id,i.entry_id,i.kind,i.reference,p.name partner_name,i.net::text net,i.tax::text tax,(i.net+i.tax)::text total,i.due_date,e.status,e.date from public.invoices i join public.partners p on p.id=i.partner_id join public.journal_entries e on e.id=i.entry_id where e.status<>'deleted';
grant select on public.invoice_list to authenticated;
revoke all on function public.create_partner(uuid,text,text),public.create_invoice_draft(uuid,uuid,uuid,text,text,date,date,text,text,uuid,uuid,uuid) from public,anon;
grant execute on function public.create_partner(uuid,text,text),public.create_invoice_draft(uuid,uuid,uuid,text,text,date,date,text,text,uuid,uuid,uuid) to authenticated;
create function public.protect_invoice_lines() returns trigger language plpgsql security definer set search_path='' as $$ begin
if exists(select 1 from public.invoices where entry_id=old.entry_id) then raise exception 'Invoice-linked lines are immutable; recreate the draft invoice';end if;
if tg_op='DELETE' then return old;else return new;end if;end $$;
create trigger invoice_line_integrity before update or delete on public.journal_lines for each row execute function public.protect_invoice_lines();
revoke all on function public.protect_invoice_lines() from public,anon,authenticated;
commit;
