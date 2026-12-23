import {PGlite} from '@electric-sql/pglite';import fs from 'node:fs';
const db=new PGlite();await db.exec(`create role service_role;create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email text);create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated;`);
await db.exec("create schema storage;create table storage.buckets(id text primary key,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text,name text);alter table storage.objects enable row level security;");
for(const file of fs.readdirSync('supabase/migrations').sort())await db.exec(fs.readFileSync('supabase/migrations/'+file,'utf8').replace(/^\uFEFF/,''));await db.exec(fs.readFileSync('supabase/seed.sql','utf8').replace(/^\uFEFF/,''));
const uid='10000000-0000-4000-8000-000000000001',p='00000000-0000-4000-8000-000000000001',e='20000000-0000-4000-8000-000000000001';
await db.exec(`insert into auth.users values('${uid}','manager@test.local');insert into public.user_project_roles values('${uid}','${p}','manager');set role authenticated;select set_config('request.jwt.claim.sub','${uid}',false);`);
const a=(await db.query('select id from public.accounts where project_id=$1 limit 2',[p])).rows;const lines=JSON.stringify([{account_id:a[0].id,debit:'10',credit:'0'},{account_id:a[1].id,debit:'0',credit:'10'}]);let n=0;
async function denied(sql,args){let failed=false;try{await db.query(sql,args)}catch{failed=true}if(!failed)throw Error('Expected permission rejection');n++}
await db.query('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[p,e,'2026-12-21','Manager draft',lines]);n++;
await denied('select public.save_journal($1,$2,$3,$4,$5::jsonb,$6)',[p,e,'2026-12-21','Edit denied',lines,1]);
await db.query('select public.journal_action($1,$2)',[e,'post']);n++;
await denied('select public.journal_action($1,$2)',[e,'unpost']);
await denied('select public.journal_action($1,$2)',[e,'delete']);
await db.exec(`reset role;delete from public.user_project_roles;insert into public.headquarters_users values('${uid}','owner');set role authenticated;`);
await denied('select public.journal_action($1,$2)',[e,'unpost']);
await db.query('select public.send_project_message($1,$2)',[p,'Owner chat']);n++;
if((await db.query('select * from public.projects')).rows.length!==5)throw Error('Owner global visibility');n++;
console.log(`${n} new business-role checks passed`);await db.exec(`reset role;update public.headquarters_users set role='finance' where user_id='${uid}';set role authenticated;`);
const item=(await db.query('select public.create_inventory_item($1,$2,$3) id',[p,'حديد','طن'])).rows[0].id;
async function stock(id,direction,qty,value){await db.query('select public.save_inventory_draft($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',[p,id,item,direction,qty,value,'2026-12-21','Stock test',a[0].id,a[1].id]);}
const s1='30000000-0000-4000-8000-000000000001',s2='30000000-0000-4000-8000-000000000002',s3='30000000-0000-4000-8000-000000000003';
await stock(s1,'in','1','100.00');
if((await db.query('select quantity from public.inventory_item_balances where id=$1',[item])).rows[0].quantity!=='0.000')throw Error('Draft changed stock');n++;
await db.query('select public.journal_action($1,$2)',[s1,'post']);
await stock(s2,'in','1','200.00');await db.query('select public.journal_action($1,$2)',[s2,'post']);
await stock(s3,'out','1','0');await db.query('select public.journal_action($1,$2)',[s3,'post']);
const balance=(await db.query('select quantity,value from public.inventory_item_balances where id=$1',[item])).rows[0];
if(balance.quantity!=='1.000'||balance.value!=='150.00')throw Error('Weighted cost failed');n++;
await denied('select public.journal_action($1,$2)',[s1,'unpost']);
await db.query('select public.journal_action($1,$2)',[s3,'unpost']);
if((await db.query('select value from public.inventory_item_balances where id=$1',[item])).rows[0].value!=='300.00')throw Error('Stock reversal failed');n++;
await denied('select public.save_inventory_draft($1,$2,$3,$4,$5,$6,$7,$8,$9,$10)',[p,'30000000-0000-4000-8000-000000000004',item,'out','3','0','2026-12-21','Too much',a[0].id,a[1].id]);
await denied('select public.save_journal($1,$2,$3,$4,$5::jsonb,$6)',[p,s3,'2026-12-21','Unsafe edit',lines,3]);
await db.exec(`reset role;delete from public.headquarters_users;insert into public.user_project_roles values('${uid}','${p}','manager');set role authenticated;`);
await denied('select public.create_inventory_item($1,$2,$3)',[p,'Denied','unit']);
if((await db.query('select * from public.inventory_items where project_id<>$1',[p])).rows.length)throw Error('Inventory isolation');n++;
console.log(`${n} business and inventory checks passed`);await db.exec(`reset role;delete from public.user_project_roles;insert into public.headquarters_users values('${uid}','finance');set role authenticated;`);
const codes=(await db.query('select id,code from public.accounts where project_id=$1',[p])).rows;const code=c=>codes.find(a=>a.code===c).id;
const purchase='40000000-0000-4000-8000-000000000001',sale='40000000-0000-4000-8000-000000000002';
await db.query('select public.save_inventory_priced($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',[p,purchase,item,'purchase','1','200','2026-12-21','Purchase',code('1510'),code('1710'),null]);await db.query('select public.journal_action($1,$2)',[purchase,'post']);
await db.query('select public.save_inventory_priced($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',[p,sale,item,'sale','1','300','2026-12-21','Sale',code('1510'),code('1710'),code('4110')]);
if((await db.query('select count(*) n from public.journal_lines where entry_id=$1',[sale])).rows[0].n!==4)throw Error('Sale needs cost and revenue lines');n++;
await db.query('select public.journal_action($1,$2)',[sale,'post']);
if((await db.query('select sum(debit-credit)::text difference from public.journal_lines where entry_id=$1',[sale])).rows[0].difference!=='0.00')throw Error('Sale unbalanced');n++;
if(!(await db.query('select * from public.inventory_item_card where entry_id=$1',[sale])).rows.length)throw Error('Missing item card');n++;
console.log(n+' checks including priced purchases and sales passed');const returned='50000000-0000-4000-8000-000000000001';
const valueBefore=(await db.query('select value from public.inventory_item_balances where id=$1',[item])).rows[0].value;
await db.query('select public.save_full_sale_return($1,$2,$3,$4)',[returned,sale,'2026-12-22','Customer return']);
await denied('select public.save_full_sale_return($1,$2,$3,$4)',['50000000-0000-4000-8000-000000000002',sale,'2026-12-22','Duplicate']);
await denied('select public.journal_action($1,$2)',[sale,'unpost']);
await db.query('select public.journal_action($1,$2)',[returned,'post']);
if((await db.query('select value from public.inventory_item_balances where id=$1',[item])).rows[0].value!== '500.00')throw Error('Return cost restoration failed');n++;
if((await db.query('select sum(debit-credit)::text diff from public.journal_lines where entry_id=$1',[returned])).rows[0].diff!=='0.00')throw Error('Return not balanced');n++;
console.log(n+' checks including full sale returns passed');const pitch='00000000-0000-4000-8000-000000000005';
const resource=(await db.query('select public.create_inventory_item($1,$2,$3) id',[pitch,'ملعب 1','ساعة'])).rows[0].id;
const booking=(await db.query('select public.create_rental_booking($1,$2,$3,$4,$5,$6,$7) id',[pitch,resource,'عميل','2026-12-21T18:00:00+02:00','2026-12-21T19:00:00+02:00','500','100'])).rows[0].id;n++;
await denied('select public.create_rental_booking($1,$2,$3,$4,$5,$6,$7)',[pitch,resource,'متعارض','2026-12-21T18:30:00+02:00','2026-12-21T19:30:00+02:00','500','0']);
await db.query('select public.cancel_rental_booking($1)',[booking]);
await db.query('select public.create_rental_booking($1,$2,$3,$4,$5,$6,$7)',[pitch,resource,'بديل','2026-12-21T18:00:00+02:00','2026-12-21T19:00:00+02:00','500','0']);n++;
console.log(n+' final business checks including rentals passed');const path=p+'/'+purchase+'/test.pdf';
await db.exec('reset role');await db.query('insert into storage.objects(bucket_id,name) values($1,$2)',['erp-documents',path]);await db.exec('set role authenticated');
const doc=(await db.query('select public.register_document($1,$2,$3,$4,$5) id',[p,purchase,path,'invoice.pdf','application/pdf'])).rows[0].id;n++;
if(!(await db.query('select public.can_read_document($1) ok',[path])).rows[0].ok)throw Error('Document not readable');n++;
await db.query('select public.remove_document($1)',[doc]);
if((await db.query('select public.can_read_document($1) ok',[path])).rows[0].ok)throw Error('Removed document still readable');n++;
console.log(n+' checks including document authorization passed');await db.query('select public.configure_project($1,$2,$3,$4)',[p,'مشروع محدث','123456.78','2026-12-31']);
if((await db.query('select budget from public.project_configuration where id=$1',[p])).rows[0].budget!=='123456.78')throw Error('Budget precision lost');n++;
await denied('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[p,'90000000-0000-4000-8000-000000000001','2026-12-21','Locked entry',lines]);
await db.exec(`reset role;update public.headquarters_users set role='owner' where user_id='${uid}';set role authenticated;`);
await denied('select public.configure_project($1,$2,$3,$4)',[p,'Denied','0',null]);
console.log(n+' checks including project configuration passed');const summary=await db.query('select * from public.group_project_summary()');
if(summary.rows.length!==5)throw Error('Owner group visibility');n++;
if(summary.rows.find(r=>r.project_id===p).budget!=='123456.78')throw Error('Group budget precision');n++;
await db.exec(`reset role;delete from public.headquarters_users;insert into public.user_project_roles values('${uid}','${p}','manager');set role authenticated;`);
await denied('select * from public.group_project_summary()',[]);
console.log(n+' final checks including group summary passed');await denied('select * from public.report_lines_v2($1,$2)',[p,'2026-12-31']);
await db.exec(`reset role;delete from public.user_project_roles;insert into public.headquarters_users values('${uid}','finance');set role authenticated;`);
const openingProject='00000000-0000-4000-8000-000000000002',openingId='60000000-0000-4000-8000-000000000001';
const oa=(await db.query('select id,code from public.accounts where project_id=$1',[openingProject])).rows;const oid=c=>oa.find(a=>a.code===c).id;
const ol=[{account_id:oid('1710'),debit:'100',credit:'0'},{account_id:oid('3110'),debit:'0',credit:'100'}];
await db.query('select public.save_opening_journal($1,$2,$3,$4,$5::jsonb)',[openingProject,openingId,'2026-01-01','Opening balances',JSON.stringify(ol)]);
await db.query('select public.journal_action($1,$2)',[openingId,'post']);
const openingReport=await db.query('select * from public.report_lines_v2($1,$2)',[openingProject,'2026-12-31']);
if(openingReport.rows.length!==2||!openingReport.rows.every(r=>r.is_opening))throw Error('Opening flag missing');n++;
await denied('select public.save_opening_journal($1,$2,$3,$4,$5::jsonb)',[openingProject,'60000000-0000-4000-8000-000000000002','2026-01-01','Invalid revenue opening',JSON.stringify([{account_id:oid('1710'),debit:'100',credit:'0'},{account_id:oid('4110'),debit:'0',credit:'100'}])]);
console.log(n+' checks including opening balances passed');const warehouse=(await db.query('select public.create_warehouse($1,$2,$3) id',[p,'WH01','المخزن الرئيسي'])).rows[0].id;n++;
await db.query('select public.create_warehouse_location($1,$2)',[warehouse,'رف A']);
if((await db.query('select * from public.warehouse_locations where warehouse_id=$1',[warehouse])).rows.length!==2)throw Error('Warehouse locations missing');n++;
await denied('select public.create_warehouse($1,$2,$3)',[p,'WH01','مكرر']);
await db.exec(`reset role;delete from public.headquarters_users;insert into public.user_project_roles values('${uid}','${p}','manager');set role authenticated;`);
await denied('select public.create_warehouse($1,$2,$3)',[p,'WH02','Denied']);
console.log(n+' checks including warehouses passed');await db.exec(`reset role;delete from public.user_project_roles;insert into public.headquarters_users values('${uid}','finance');set role authenticated;`);
const partner=(await db.query('select public.create_partner($1,$2,$3) id',[openingProject,'عميل خدمات','customer'])).rows[0].id;
const invoice='70000000-0000-4000-8000-000000000001';
await db.query('select public.create_invoice_draft($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11,$12)',[openingProject,invoice,partner,'sale','INV-001','2027-01-01','2027-01-31','100.25','0',oid('1610'),oid('4110'),null]);
await db.query('select public.journal_action($1,$2)',[invoice,'post']);
if((await db.query('select total from public.invoice_list where id=$1',[invoice])).rows[0].total!=='100.25')throw Error('Invoice total failed');n++;
if((await db.query('select sum(debit-credit)::text diff from public.journal_lines where entry_id=$1',[invoice])).rows[0].diff!=='0.00')throw Error('Invoice imbalance');n++;
console.log(n+' checks including invoices passed');const payment1='80000000-0000-4000-8000-000000000001',payment2='80000000-0000-4000-8000-000000000002',payment3='80000000-0000-4000-8000-000000000003';
for(const id of [payment1,payment2])await db.query('select public.save_invoice_payment($1,$2,$3,$4,$5,$6)',[id,invoice,'2027-01-02','60',oid('1710'),'Receipt']);
await db.query('select public.journal_action($1,$2)',[payment1,'post']);
if((await db.query('select outstanding from public.invoice_balances where id=$1',[invoice])).rows[0].outstanding!=='40.25')throw Error('Partial balance failed');n++;
await denied('select public.journal_action($1,$2)',[payment2,'post']);
await db.query('select public.save_invoice_payment($1,$2,$3,$4,$5,$6)',[payment3,invoice,'2027-01-02','40.25',oid('1710'),'Final receipt']);await db.query('select public.journal_action($1,$2)',[payment3,'post']);
const paidInvoice=(await db.query('select outstanding,payment_status from public.invoice_balances where id=$1',[invoice])).rows[0];if(paidInvoice.outstanding!=='0.00'||paidInvoice.payment_status!=='paid')throw Error('Final settlement failed');n++;
await denied('select public.journal_action($1,$2)',[invoice,'unpost']);
console.log(n+' checks including invoice payments passed');const agedBefore=await db.query('select * from public.invoice_aging($1,$2)',[openingProject,'2027-01-01']);
if(agedBefore.rows.find(r=>r.invoice_id===invoice)?.outstanding!=='100.25')throw Error('Aging included future receipts');n++;
const agedAfter=await db.query('select * from public.invoice_aging($1,$2)',[openingProject,'2027-02-01']);
if(agedAfter.rows.some(r=>r.invoice_id===invoice))throw Error('Paid invoice remains in aging');n++;
const statement=await db.query('select sum(debit::numeric-credit::numeric)::text balance from public.partner_statement($1,$2,$3)',[openingProject,partner,'2027-02-01']);
if(statement.rows[0].balance!=='0.00')throw Error('Partner statement not reconciled');n++;
console.log(n+' checks including historical-date aging passed');const chartAccount=(await db.query('select public.save_chart_account($1,$2,$3,$4) id',[openingProject,'1711','خزنة فرعية',true])).rows[0].id;n++;
if(!(await db.query('select * from public.account_groups where project_id=$1 and code=$2',[openingProject,'171'])).rows.length)throw Error('Missing account tree ancestor');n++;
await denied('select public.delete_chart_account($1)',[oid('1710')]);
await db.query('select public.delete_chart_account($1)',[chartAccount]);n++;
console.log(n+' checks including account tree passed');const stoppedUser='10000000-0000-4000-8000-000000000099';
await db.exec(`reset role;insert into auth.users values('${stoppedUser}','staff@test.local');insert into public.user_project_roles values('${stoppedUser}','${p}','manager');set role authenticated;`);
await denied('select public.set_user_active($1,$2)',[uid,false]);
await db.query('select public.set_user_active($1,$2)',[stoppedUser,false]);n++;
await db.exec(`select set_config('request.jwt.claim.sub','${stoppedUser}',false)`);
if((await db.query('select * from public.projects')).rows.length!==0)throw Error('Inactive user still reads projects');n++;
await denied('select public.send_project_message($1,$2)',[p,'Disabled message']);
console.log(n+' checks including user activation passed');await denied('select public.delete_erp_user($1)',[uid]);
await db.exec(`select set_config('request.jwt.claim.sub','${uid}',false)`);
await denied('select public.delete_erp_user($1)',[uid]);
await db.query('select public.delete_erp_user($1)',[stoppedUser]);n++;
if((await db.query('select * from public.admin_users_v2()')).rows.some(r=>r.id===stoppedUser))throw Error('Deleted user still listed');n++;
if(!(await db.query('select * from public.audit_log where action=$1 and entity_id=$2',['delete_erp_user',stoppedUser])).rows.length)throw Error('Deletion audit missing');n++;
console.log(n+' checks including user deletion passed');await db.exec('reset role');
const retained='99000000-0000-4000-8000-000000000001';
await db.query('insert into public.journal_entries(id,project_id,date,description,created_by) values($1,$2,$3,$4,$5)',[retained,p,'2027-01-01','Retained history',stoppedUser]);
await db.query('delete from auth.users where id=$1',[stoppedUser]);
if((await db.query('select created_by from public.journal_entries where id=$1',[retained])).rows[0].created_by!==null)throw Error('History author not detached');n++;
if((await db.query('select * from auth.users where id=$1',[stoppedUser])).rows.length)throw Error('Auth identity not deleted');n++;
console.log(n+' checks including Auth deletion retention passed');await db.exec('reset role');
if(!(await db.query('select * from public.accounts a join public.projects p on p.id=a.project_id where p.code=$1 and a.code=$2',['development','1536'])).rows.length)throw Error('Missing development work-in-progress');n++;
if((await db.query('select a.name from public.accounts a join public.projects p on p.id=a.project_id where p.code=$1 and a.code=$2',['football','4110'])).rows[0].name!=='إيرادات تشغيل وتأجير الملعب')throw Error('Pitch account not specialized');n++;
if((await db.query('select name from public.accounts where project_id=$1 and code=$2',[p,'4110'])).rows[0].name!=='إيرادات النشاط')throw Error('Historical account was relabeled');n++;
console.log(n+' checks including project chart specialization passed');const atelier='00000000-0000-4000-8000-000000000004';
const atelierRows=(await db.query('select * from public.atelier_account_summary($1)',[atelier])).rows;
if(!atelierRows.some(a=>a.code==='2395'&&a.category==='liability')||!atelierRows.some(a=>a.code==='1512'&&a.category==='asset'))throw Error('Atelier chart separation missing');n++;
await denied('select * from public.atelier_account_summary($1)',[p]);
if((await db.query('select * from public.accounts where project_id=$1 and code=$2',[pitch,'1615'])).rows.length)throw Error('Atelier-only account leaked into other projects');n++;
console.log(n+' checks including atelier account model passed');await db.close();














