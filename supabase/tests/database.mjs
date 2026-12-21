import { PGlite } from '@electric-sql/pglite';
import { readFileSync } from 'node:fs';
const db = new PGlite();
await db.exec(`create role anon; create role authenticated; create schema auth; create table auth.users(id uuid primary key,email text); create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid $$; grant usage on schema auth to authenticated; grant execute on function auth.uid() to authenticated;`);
await db.exec(readFileSync('supabase/migrations/202612210001_core.sql','utf8').replace(/^\uFEFF/,''));
await db.exec(readFileSync('supabase/seed.sql','utf8').replace(/^\uFEFF/,''));
await db.exec(readFileSync('supabase/migrations/202612210002_reports.sql','utf8').replace(/^\uFEFF/,''));
await db.exec(readFileSync('supabase/migrations/202612210003_journal_workflow.sql','utf8').replace(/^\uFEFF/,''));
await db.exec(readFileSync('supabase/migrations/202612210004_user_permissions.sql','utf8').replace(/^\uFEFF/,''));
await db.exec(readFileSync('supabase/migrations/202612210005_project_chat.sql','utf8').replace(/^\uFEFF/,''));
const uid='10000000-0000-4000-8000-000000000001', pid='00000000-0000-4000-8000-000000000001', eid='20000000-0000-4000-8000-000000000001';
await db.exec(`insert into auth.users values('${uid}'); insert into public.user_project_roles values('${uid}','${pid}','accountant'); set role authenticated; select set_config('request.jwt.claim.sub','${uid}',false);`);
let checks=0;
function assert(ok,message){if(!ok)throw Error(message);checks++;}
assert((await db.query('select * from public.projects')).rows.length===1,'RLS project isolation');
const accounts=(await db.query(`select id,code from public.accounts where code in ('1710','3110') order by code`)).rows;
const lines=[{account_id:accounts[0].id,debit:'100.25',credit:'0'},{account_id:accounts[1].id,debit:'0',credit:'100.25'}];
await db.query('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[pid,eid,'2026-12-21','Opening',JSON.stringify(lines)]);
assert((await db.query('select * from public.posted_balances')).rows.length===0,'Draft excluded');
await db.query('select public.journal_action($1,$2)',[eid,'post']);
assert((await db.query('select sum(balance) total from public.posted_balances')).rows[0].total==='0.00','Trial balance equation');
async function rejected(sql,args,label){let failed=false;try{await db.query(sql,args)}catch{failed=true}assert(failed,label)}
await rejected('select public.journal_action($1,$2)',[eid,'unpost'],'Project cannot unpost');
await rejected('update public.journal_entries set description=$1 where id=$2',['bad',eid],'Direct update denied');
await rejected('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[pid,'20000000-0000-4000-8000-000000000002','2026-12-21','Bad',JSON.stringify([{...lines[0],debit:'99'},lines[1]])],'Unbalanced rejected');
await db.exec(`reset role; update public.user_project_roles set role='owner' where user_id='${uid}'; set role authenticated;`);
await rejected('select public.journal_action($1,$2)',[eid,'post'],'Owner cannot post');
await db.exec(`reset role; update public.user_project_roles set role='manager' where user_id='${uid}'; set role authenticated;`);
await rejected('select public.journal_action($1,$2)',[eid,'post'],'Manager cannot post');
await db.exec(`reset role; insert into public.headquarters_users values('${uid}','finance'); set role authenticated;`);
assert((await db.query('select * from public.projects')).rows.length===5,'Headquarters can read five projects');
await db.query('select public.set_fiscal_lock($1,$2)',[pid,'2026-12-31']);
await rejected('select public.journal_action($1,$2)',[eid,'unpost'],'Fiscal lock prevents headquarters unpost');
console.log(`${checks} database checks passed (PGlite; Supabase Auth emulated)`);
const report=await db.query('select * from public.report_lines($1,$2)',[pid,'2026-12-31']);
assert(report.rows.length===2,'Report contains posted lines');
await db.exec('reset role');
await rejected("insert into public.journal_entries(project_id,date,description,created_by,status) values($1,'2026-12-21','Invalid posted entry',$2,'posted')",[pid,uid],'Trigger rejects empty posted entry');
console.log(`${checks} total database checks passed`);
await db.exec('set role authenticated');
const draft='20000000-0000-4000-8000-000000000009';
await db.query('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[pid,draft,'2027-01-01','Draft',JSON.stringify(lines)]);
await db.query('select public.save_journal($1,$2,$3,$4,$5::jsonb,$6)',[pid,draft,'2027-01-01','Edited',JSON.stringify(lines),1]);
await rejected('select public.save_journal($1,$2,$3,$4,$5::jsonb,$6)',[pid,draft,'2027-01-01','Stale',JSON.stringify(lines),1],'Stale version rejected');
const bulk=await db.query('select public.post_project_drafts($1) n',[pid]);
assert(bulk.rows[0].n===1,'Bulk posts project drafts');
await db.query('select public.journal_action($1,$2)',[draft,'unpost']);
assert((await db.query('select status from public.journal_entries where id=$1',[draft])).rows[0].status==='draft','HQ unpost succeeds');
await db.query('select public.journal_action($1,$2)',[draft,'delete']);
assert((await db.query('select status from public.journal_entries where id=$1',[draft])).rows[0].status==='deleted','Deletion retains tombstone');
await db.exec(`reset role; delete from public.headquarters_users where user_id='${uid}'; update public.user_project_roles set role='manager' where user_id='${uid}';set role authenticated;`);
await rejected('select public.post_project_drafts($1)',[pid],'Manager bulk posting denied');
console.log(`${checks} final database checks passed`);
await rejected('select * from public.admin_list_users()',[],'Project manager cannot list Auth users');
await db.exec(`reset role;insert into public.headquarters_users values('${uid}','finance');set role authenticated;`);
await rejected('select public.admin_assign_user($1,$2,$3,$4,$5)',['missing@example.com','manager',[pid],['read','draft'],false],'Unknown Auth user rejected');
console.log(`${checks} permission database checks passed`);
const second='10000000-0000-4000-8000-000000000002';
await db.exec(`reset role;insert into auth.users(id,email) values('${second}','staff@example.com');set role authenticated;`);
await db.query('select public.admin_assign_user($1,$2,$3,$4,$5)',['staff@example.com','accountant',[pid],['read'],false]);
await db.exec(`select set_config('request.jwt.claim.sub','${second}',false)`);
assert((await db.query('select * from public.projects')).rows.length===1,'Assigned projects enforce isolation');
await rejected('select public.save_journal($1,$2,$3,$4,$5::jsonb)',[pid,'20000000-0000-4000-8000-000000000010','2027-02-01','Denied by checkbox',JSON.stringify(lines)],'Unchecked draft permission blocks direct RPC');
console.log(`${checks} complete database checks passed`);
const chat=await db.query('select public.send_project_message($1,$2) id',[pid,'Project message']);
assert(!!chat.rows[0].id,'Assigned user can send project chat');
await rejected('select public.send_project_message($1,$2)',['00000000-0000-4000-8000-000000000002','No access'],'Chat cross-project write denied');
assert((await db.query('select sender_role from public.chat_messages where id=$1',[chat.rows[0].id])).rows[0].sender_role==='accountant','Chat role derived on server');
console.log(`${checks} final checks including project chat passed`);
await db.close();









