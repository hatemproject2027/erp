import {useEffect,useState} from 'react';
import type {SupabaseClient} from '@supabase/supabase-js';
export function StockCard({client,project,items}:{client:SupabaseClient;project:string;items:{id:string;name:string}[]}){
 const [item,setItem]=useState(''),[rows,setRows]=useState<Record<string,string|null>[]>([]),[error,setError]=useState('');
 useEffect(()=>{let active=true;setRows([]);setError('');if(item)client.from('inventory_item_card').select('*').eq('project_id',project).eq('item_id',item).order('id').then(({data,error})=>{if(active){if(error)setError('تعذر تحميل كارت الصنف');else setRows(data??[])}});return()=>{active=false}},[client,project,item]);
 return <section className="table"><h2>كارت الصنف</h2><select aria-label="صنف لعرض حركاته" value={item} onChange={e=>setItem(e.target.value)}><option value="">اختر الصنف</option>{items.map(i=><option key={i.id} value={i.id}>{i.name}</option>)}</select>{error&&<p role="alert">{error}</p>}<table><thead><tr><th>التاريخ</th><th>القيد</th><th>البيان</th><th>تغير الكمية</th><th>تغير القيمة EGP</th><th>الحالة</th></tr></thead><tbody>{rows.map(r=><tr key={r.id}><td>{r.date}</td><td>{r.entry_no}</td><td>{r.description}</td><td>{r.quantity}</td><td>{r.value}</td><td>{r.reversed_at?'معكوسة':'فعالة'}</td></tr>)}</tbody></table>{item&&!rows.length&&!error&&<p className="empty">لا توجد حركات مرحلة</p>}</section>
}
