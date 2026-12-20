begin;
insert into public.projects(id,code,name) values
('00000000-0000-4000-8000-000000000001','real_estate','بيع وشراء العقارات'),
('00000000-0000-4000-8000-000000000002','development','الاستثمار والتطوير العقاري'),
('00000000-0000-4000-8000-000000000003','materials','الحديد والأسمنت'),
('00000000-0000-4000-8000-000000000004','atelier','أتيليه الأفراح'),
('00000000-0000-4000-8000-000000000005','football','ملعب كرة القدم') on conflict do nothing;
insert into public.accounts(project_id,code,name,category)
select p.id,a.code,a.name,a.category from public.projects p cross join (values
('1110','أراضي','asset'),('1120','مباني','asset'),('1190','مجمع إهلاك','asset'),('1210','عقارات استثمارية','asset'),('1310','أصول غير ملموسة','asset'),('1410','استثمارات طويلة الأجل','asset'),('1510','مخزون','asset'),('1610','عملاء','asset'),('1620','أرصدة مدينة','asset'),('1710','الخزنة','asset'),('1720','البنوك','asset'),('2110','قروض طويلة الأجل','liability'),('2120','التزامات تأجير','liability'),('2130','ضريبة مؤجلة','liability'),('2140','مخصص نهاية الخدمة','liability'),('2310','موردون','liability'),('2320','أوراق دفع','liability'),('2330','مصروفات مستحقة','liability'),('2340','دفعات العملاء المقدمة','liability'),('2350','ضريبة قيمة مضافة','liability'),('2360','ضريبة دخل مستحقة','liability'),('2370','تأمينات اجتماعية','liability'),('2380','قروض قصيرة الأجل','liability'),('3110','رأس المال','equity'),('3210','احتياطي قانوني','equity'),('3310','احتياطيات أخرى','equity'),('3410','أرباح مرحلة','equity'),('3510','جاري الشركاء','equity'),('4110','إيرادات النشاط','revenue'),('4910','إيرادات أخرى','revenue'),('5110','تكلفة النشاط','expense'),('6110','مصروفات بيع وتسويق','expense'),('6210','مصروفات إدارية وعمومية','expense'),('6810','تكاليف تمويل','expense'),('6910','ضريبة الدخل','expense'),('8110','الدخل الشامل الآخر','oci')) a(code,name,category) on conflict do nothing;
insert into public.accounts(project_id,code,name,category)
select p.id,a.code,a.name,a.category from public.projects p join (values
('real_estate','1520','وحدات للبيع','asset'),('development','1530','عقارات تحت الإنشاء','asset'),('development','2390','مقاولون','liability'),('materials','1540','مخزون الحديد','asset'),('materials','1550','مخزون الأسمنت','asset'),('atelier','1130','فساتين للتأجير','asset'),('atelier','2390','تأمينات العملاء','liability'),('atelier','6220','إهلاك أصول التأجير','expense'),('football','1140','أرضية الملعب','asset'),('football','6230','كهرباء الإضاءة','expense'),('football','6240','صيانة الملعب','expense')) a(project,code,name,category) on a.project=p.code on conflict do nothing;
insert into public.role_permissions values ('manager','{"draft":true}'),('accountant','{"draft":true,"post":true}'),('finance','{"draft":true,"post":true,"settings":true}'),('owner','{"read_only":true}') on conflict do nothing;
commit;
