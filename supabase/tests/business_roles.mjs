import {PGlite} from '@electric-sql/pglite';import fs from 'node:fs';
const db=new PGlite();await db.exec(`create role anon;create role authenticated;create schema auth;create table auth.users(id uuid primary key,email text);create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;grant usage on schema auth to authenticated;`);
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
console.log(`${n} business and inventory checks passed`);await db.close();

