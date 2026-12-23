import {AtelierCustomers} from './AtelierCustomers';
import {useEffect,useState} from 'react';
import type {SupabaseClient} from '@supabase/supabase-js';
import {AtelierCatalog} from './AtelierCatalog';
import {AtelierBoard} from './AtelierBoard';
import {AtelierFinance} from './AtelierFinance';
import {ProjectAccounting} from './ProjectAccounting';
import {Inventory} from './Inventory';
import {ExportButton} from './ExportButton';
type Account={code:string;name:string;category:string;balance:string};
export function AtelierWorkspace({client,project,role,canWrite,canManage,pages,onOpen}:{client:SupabaseClient;project:string;role:string|null;canWrite:boolean;canManage:boolean;pages:string[];onOpen:(page:string)=>void}){
 const [tab,setTab]=useState('نظرة عامة'),[revision,setRevision]=useState(0),[summary,setSummary]=useState<Record<string,string|number>>({}),[accounts,setAccounts]=useState<Account[]>([]),[message,setMessage]=useState('');
 useEffect(()=>{let active=true;Promise.all([client.rpc('atelier_workspace_summary',{p_project:project}),client.rpc('atelier_account_summary',{p_project:project})]).then(([s,a])=>{if(active){setSummary(s.data??{});setAccounts(a.data??[]);setMessage(s.error||a.error?'لتشغيل الأتيليه الجديد، تأكد من تطبيق التحديثات حتى 031.':'')}});return()=>{active=false}},[client,project,revision]);
 const tabs=['العملاء','نظرة عامة','الكتالوج','الحجوزات والتسليم','التحصيل والتأمينات','البيع والمشتريات','الحسابات والربط'];
 const cards=[['القطع النشطة','pieces','الكتالوج'],['حجوزات تنتظر التسليم','reserved','الحجوزات والتسليم'],['قطع مع العملاء','out','الحجوزات والتسليم'],['متأخر في الاسترجاع','overdue','الحجوزات والتسليم'],['فحص وتنظيف','service','الحجوزات والتسليم'],['مديونية الإيجار EGP','receivable','التحصيل والتأمينات'],['تأمينات واجبة الرد EGP','deposits','التحصيل والتأمينات']];
 return <div className="atelier-workspace"><div className="atelier-workspace-hero"><div><small>حاتم / إدارة الأتيليه</small><h2>الفساتين والشنط — الإيجار والبيع</h2><p>القطعة، الحجز، التسليم والاسترجاع، والحسابات في مساحة واحدة.</p></div>{canWrite&&<button className="primary" onClick={()=>setTab('الكتالوج')}>＋ اختيار قطعة وحجزها</button>}</div><nav className="inventory-tabs" aria-label="أقسام الأتيليه">{tabs.map(t=><button key={t} className={tab===t?'selected':''} aria-current={tab===t?'page':undefined} onClick={()=>{setTab(t);if(t==='نظرة عامة')setRevision(n=>n+1)}}>{t}</button>)}</nav>{message&&<p className="notice" role="alert">{message}</p>}
 {tab==='نظرة عامة'&&<><div className="atelier-workspace-metrics">{cards.map(([label,key,destination])=><button key={key} onClick={()=>setTab(destination)}><span>{label}</span><strong>{summary[key]??'—'}</strong><small>عرض التفاصيل ←</small></button>)}</div><section><h3>دورة العمل</h3><ol><li>عرّف القطعة وصورها وحدد إن كانت للإيجار أو البيع.</li><li>أنشئ حجزًا للقطعة، وسجّل بيانات العميل والبروفة من المتابعة.</li><li>اقبض العربون والتأمين من التحصيل، وراجع مسودات القيود ثم رحّلها.</li><li>بعد التسليم أثبت إيراد الإيجار، ثم حصّل المتبقي ورد التأمين عند الاسترجاع وفق المستندات.</li><li>سجّل الاسترجاع والفحص والتنظيف، ثم أغلق المتابعة.</li></ol><p>الأرصدة أعلاه للحجوزات المسجلة بالدورة المالية الجديدة فقط؛ القيود اليدوية القديمة تظهر في الأستاذ والتقارير ولا تدخل هذه المؤشرات تلقائيًا.</p><div className="actions">{['قيود اليومية','التقارير المالية'].filter(p=>pages.includes(p)).map(p=><button key={p} onClick={()=>onOpen(p)}>{p} ←</button>)}</div></section></>}
 {tab==='العملاء'&&<AtelierCustomers client={client} project={project} canWrite={canWrite}/>}
 {tab==='الكتالوج'&&<AtelierCatalog client={client} project={project} canManage={canManage} canBook={canWrite} onBooked={()=>{setRevision(n=>n+1);setTab('الحجوزات والتسليم')}}/>}
 {tab==='الحجوزات والتسليم'&&<AtelierBoard client={client} project={project} canWrite={canWrite} canManage={canManage} onBook={()=>setTab('الكتالوج')}/>}
 {tab==='التحصيل والتأمينات'&&<AtelierFinance client={client} project={project} canWrite={canWrite} canManage={canManage} onChanged={()=>setRevision(n=>n+1)}/>}
 {tab==='البيع والمشتريات'&&<><p className="notice">هذا المسار لبضاعة البيع فقط. شراء أصول التأجير والإهلاك وتكاليف صيانتها تُسجل من اليومية بحساباتها المخصصة.</p><Inventory client={client} project={project} role={role} saleOnly/></>}
 {tab==='الحسابات والربط'&&<><ProjectAccounting client={client} project={project} canManage={canManage}/><section className="table"><h3>أرصدة حسابات الأتيليه</h3><button onClick={()=>setRevision(n=>n+1)}>تحديث الأرصدة</button><ExportButton title="حسابات الأتيليه" rows={accounts.map(a=>({الكود:a.code,الحساب:a.name,الرصيد:a.balance}))}/><table><thead><tr><th>الكود</th><th>الحساب</th><th>الرصيد EGP</th></tr></thead><tbody>{accounts.map(a=><tr key={a.code}><td>{a.code}</td><td>{a.name}</td><td>{a.balance}</td></tr>)}</tbody></table><p>المدين موجب والدائن سالب. إجمالي الأستاذ يشمل القيود السابقة والجديدة.</p></section></>}
 </div>
}
