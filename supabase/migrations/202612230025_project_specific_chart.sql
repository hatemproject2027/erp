begin;
-- Project-specific operational labels. Never relabel accounts with existing journal activity.
create table public.project_chart_templates(project_code text not null,account_code text not null,name text not null,category text not null,primary key(project_code,account_code));
insert into public.project_chart_templates values
('real_estate','4110','إيرادات بيع العقارات والمحلات','revenue'),('real_estate','5110','تكلفة العقارات والمحلات المباعة','expense'),('real_estate','1522','تكاليف اقتناء وتجهيز عقارات للبيع','asset'),('real_estate','2342','دفعات حجز وحدات ومحلات','liability'),('real_estate','1614','أقساط بيع عقارات مستحقة','asset'),
('development','4110','إيرادات بيع وحدات التطوير','revenue'),('development','5110','تكلفة وحدات التطوير المسلمة','expense'),('development','1535','أعمال تحت التنفيذ - إشراف ومرافق','asset'),('development','1536','أعمال تحت التنفيذ - أجور مباشرة','asset'),('development','1561','دفعات مقدمة للمقاولين','asset'),('development','2342','دفعات وأقساط عملاء قبل التسليم','liability'),('development','2394','مستحقات مقاولين وموردين للمشروع','liability'),
('materials','4110','إيرادات تجارة مواد البناء','revenue'),('materials','5110','تكلفة مواد البناء المباعة','expense'),('materials','1541','مخزون حديد - أصناف ومقاسات','asset'),('materials','1551','مخزون أسمنت - أنواع وعبوات','asset'),('materials','1542','تكاليف شراء ونقل وارد محملة على المخزون','asset'),('materials','6114','نقل وتوصيل مبيعات للعملاء','expense'),
('atelier','4110','إيرادات الأتيليه','revenue'),('atelier','5110','تكلفة المنتجات المباعة بالأتيليه','expense'),('atelier','1132','تجهيزات وتجديدات رأسمالية لأصول التأجير','asset'),('atelier','2342','دفعات حجز تأجير مقدمة','liability'),('atelier','2394','تأمينات فساتين وشنط مستردة','liability'),('atelier','5121','تنظيف جاف وكي','expense'),('atelier','5122','إصلاح وصيانة فساتين وشنط','expense'),
('football','4110','إيرادات تشغيل وتأجير الملعب','revenue'),('football','5110','تكاليف تشغيل الملعب المباشرة','expense'),('football','1142','تجديدات رأسمالية للنجيلة والتجهيزات','asset'),('football','2342','حجوزات ساعات لعب مدفوعة مقدمًا','liability'),('football','5121','كهرباء وإنارة تشغيلية','expense'),('football','5122','صيانة ومواد نجيلة تشغيلية','expense');
alter table public.project_chart_templates enable row level security;
revoke all on public.project_chart_templates from public,anon,authenticated;
grant select on public.project_chart_templates to authenticated;
create policy template_read on public.project_chart_templates for select to authenticated using(exists(select 1 from public.projects p where p.code=project_code and public.erp_role_for(p.id) is not null));
insert into public.accounts(project_id,code,name,category)
select p.id,t.account_code,t.name,t.category from public.project_chart_templates t join public.projects p on p.code=t.project_code on conflict(project_id,code) do nothing;
insert into public.audit_log(project_id,action,entity_id,before_data,after_data)
select a.project_id,'review_chart_label',a.id,to_jsonb(a),jsonb_build_object('proposed_name',t.name,'reason','Project-specific template; no journal activity') from public.accounts a join public.projects p on p.id=a.project_id join public.project_chart_templates t on t.project_code=p.code and t.account_code=a.code
where a.name<>t.name and a.category=t.category and not exists(select 1 from public.journal_lines where account_id=a.id);
update public.accounts a set name=t.name from public.projects p,public.project_chart_templates t where a.project_id=p.id and t.project_code=p.code and t.account_code=a.code and a.category=t.category and a.name<>t.name and a.name in ('إيرادات النشاط','تكلفة النشاط') and not exists(select 1 from public.journal_lines where account_id=a.id);
-- Preserve custom and historical names. Flag differences for review, never rewrite balances.
create view public.project_chart_review with(security_invoker=true) as select a.id,a.project_id,p.name project_name,a.code,a.name current_name,t.name proposed_name,a.category,t.category expected_category,exists(select 1 from public.journal_lines l where l.account_id=a.id) has_activity from public.accounts a join public.projects p on p.id=a.project_id join public.project_chart_templates t on t.project_code=p.code and t.account_code=a.code where a.name<>t.name or a.category<>t.category;
do $$ declare level integer;begin for level in 1..3 loop insert into public.account_groups(project_id,code,name,parent_code) select distinct project_id,left(code,level),'مجموعة '||left(code,level),case when level=1 then null else left(code,level-1) end from public.accounts on conflict do nothing;end loop;end $$;
grant select on public.project_chart_review to authenticated;
commit;
