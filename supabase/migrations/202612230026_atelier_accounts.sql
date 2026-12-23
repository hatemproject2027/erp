begin;
insert into public.accounts(project_id,code,name,category)
select p.id,v.code,v.name,v.category from public.projects p cross join (values
('1512','شنط زفاف وإكسسوارات مخصصة للبيع','asset'),('1615','عملاء إيجار فساتين وشنط','asset'),('1616','عملاء بيع فساتين وشنط','asset'),('1196','مجمع إهلاك فساتين التأجير','asset'),('1197','مجمع إهلاك شنط التأجير','asset'),('2343','دفعات حجز إيجار فساتين مقدمة','liability'),('2344','دفعات حجز إيجار شنط مقدمة','liability'),('2395','تأمينات فساتين مستردة للعملاء','liability'),('2396','تأمينات شنط مستردة للعملاء','liability'),('4114','مبيعات شنط زفاف وإكسسوارات','revenue'),('4914','تعويضات تلف أو فقد أصول التأجير','revenue'),('5112','تكلفة الشنط والإكسسوارات المباعة','expense'),('5123','خسائر تلف وفقد أصول التأجير','expense'),('5124','مستلزمات تغليف وتسليم تأجير','expense'),('6221','إهلاك فساتين التأجير','expense'),('6222','إهلاك شنط التأجير','expense')
) v(code,name,category) where p.code='atelier' on conflict(project_id,code) do nothing;
do $$ declare level integer;begin for level in 1..3 loop insert into public.account_groups(project_id,code,name,parent_code) select distinct a.project_id,left(a.code,level),'مجموعة '||left(a.code,level),case when level=1 then null else left(a.code,level-1) end from public.accounts a join public.projects p on p.id=a.project_id where p.code='atelier' on conflict do nothing;end loop;end $$;
create function public.atelier_account_summary(p_project uuid) returns table(code text,name text,category text,balance text,has_activity boolean) language plpgsql stable security invoker set search_path='' as $$ begin
 if public.erp_role_for(p_project) is null or not exists(select 1 from public.projects where id=p_project and code='atelier') then raise exception 'Atelier access required';end if;
 return query select a.code,a.name,a.category,coalesce(sum(l.debit-l.credit),0)::text,count(l.id)>0 from public.accounts a left join (public.journal_lines l join public.journal_entries e on e.id=l.entry_id and e.status='posted') on l.account_id=a.id where a.project_id=p_project and (a.code in ('1130','1131','1511','1512','1615','1616','1194','1196','1197','2342','2343','2344','2391','2394','2395','2396','4110','4111','4112','4113','4114','4914','5110','5111','5112','5120','5121','5122','5123','5124','6220','6221','6222')) group by a.id,a.code,a.name,a.category order by a.code;
end $$;
revoke all on function public.atelier_account_summary(uuid) from public,anon;
grant execute on function public.atelier_account_summary(uuid) to authenticated;
commit;
