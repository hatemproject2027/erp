import {useEffect,useState} from 'react';
import type {SupabaseClient} from '@supabase/supabase-js';
export type AccountLink={project_id:string;role:string;label:string;category:string;section:string;account_id:string|null;code:string|null;name:string|null;ready:boolean};
export type LinkedAccount={id:string;code:string;name:string;category:string};
export function useProjectAccountLinks(client:SupabaseClient,project:string){
 const [rows,setRows]=useState<AccountLink[]>([]),[error,setError]=useState(''),[revision,setRevision]=useState(0),[loading,setLoading]=useState(true);
 useEffect(()=>{let active=true;setLoading(true);setRows([]);client.from('project_account_link_status').select('*').eq('project_id',project).order('section').order('label').then(({data,error})=>{if(active){setRows(data??[]);setError(error?'تعذر تحميل ربط الحسابات؛ تأكد من تطبيق تحديث 030.':'');setLoading(false)}});return()=>{active=false}},[client,project,revision]);
 return {rows,error,loading,reload:()=>setRevision(r=>r+1),links:Object.fromEntries(rows.filter(r=>r.ready&&r.account_id).map(r=>[r.role,r.account_id!])) as Record<string,string>};
}
