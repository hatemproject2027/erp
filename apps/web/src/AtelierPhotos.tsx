import {useEffect,useRef,useState} from 'react';
import type {SupabaseClient} from '@supabase/supabase-js';
import {photoError,uploadAtelierPhotos} from './atelierPhotoUpload';
import {useConfirmation} from './useConfirmation';
type Photo={id:string;storage_path:string;original_name:string;is_cover:boolean};
function usePhotoUrls(client:SupabaseClient,paths:string[],revision:number){
 const [urls,setUrls]=useState<Record<string,string>>({}),[error,setError]=useState('');
 const key=JSON.stringify(paths);
 useEffect(()=>{let active=true;setUrls({});setError('');const refresh=async()=>{if(!paths.length)return;try{const result=await client.storage.from('atelier-photos').createSignedUrls(paths,300);if(!active)return;if(result.error)throw result.error;setUrls(Object.fromEntries((result.data??[]).filter(r=>r.path&&r.signedUrl&&!r.error).map(r=>[r.path!,r.signedUrl!])));if(result.data?.some(r=>r.error))setError('تعذر فتح بعض الصور')}catch(e){if(active)setError(photoError(e))}};void refresh();const timer=window.setInterval(()=>void refresh(),240000);return()=>{active=false;window.clearInterval(timer)}},[client,key,revision]);
 return {urls,error};
}
export function AtelierCover({client,path,name}:{client:SupabaseClient;path:string;name:string}){
 const {urls}=usePhotoUrls(client,[path],0);
 return urls[path]?<img className="atelier-cover-image" src={urls[path]} alt={name} loading="lazy"/>:<span className="atelier-cover-placeholder">{name}</span>;
}
export function AtelierPhotos({client,project,item,canManage,onChanged,onBusyChange}:{client:SupabaseClient;project:string;item:string;canManage:boolean;onChanged:()=>void;onBusyChange:(busy:boolean)=>void}){
 const [rows,setRows]=useState<Photo[]>([]),[revision,setRevision]=useState(0),[message,setMessage]=useState(''),[busy,setBusy]=useState(false),[loading,setLoading]=useState(true);
 const input=useRef<HTMLInputElement>(null);const {ask,popup}=useConfirmation();
 const {urls,error}=usePhotoUrls(client,rows.map(r=>r.storage_path),revision);
 useEffect(()=>{let active=true;setLoading(true);client.from('atelier_photos').select('id,storage_path,original_name,is_cover').eq('project_id',project).eq('item_id',item).is('deleted_at',null).order('is_cover',{ascending:false}).order('created_at').then(({data,error})=>{if(active){setRows(data??[]);if(error)setMessage('تعذر تحميل الصور؛ تأكد من تطبيق تحديث 029.');setLoading(false)}});return()=>{active=false}},[client,project,item,revision]);
 function working(value:boolean){setBusy(value);onBusyChange(value)}
 async function upload(files:File[]){if(busy||loading||!files.length)return;if(rows.length+files.length>8){setMessage('يمكن إضافة 8 صور بحد أقصى لكل قطعة');if(input.current)input.current.value='';return}working(true);try{const result=await uploadAtelierPhotos(client,project,item,files);setMessage(result.error?`اكتمل رفع ${result.completed} صورة. ${result.error}`:`تم رفع ${result.completed} صورة`);if(result.completed){setRevision(r=>r+1);onChanged()}}finally{if(input.current)input.current.value='';working(false)}}
 async function change(photo:Photo,action:'cover'|'remove'){if(action==='remove'&&!await ask('إزالة الصورة من كتالوج القطعة؟'))return;working(true);try{const {error}=await client.rpc('change_atelier_photo',{p_photo:photo.id,p_action:action});if(error)throw error;setRevision(r=>r+1);onChanged()}catch(e){setMessage(photoError(e))}finally{working(false)}}
 return <div className="atelier-photos"><div className="toolbar"><h3>صور القطعة <small>{rows.length} / 8</small></h3>{canManage&&<button type="button" disabled={busy||loading||rows.length>=8} onClick={()=>input.current?.click()}>＋ رفع صور</button>}</div><input ref={input} type="file" className="attachment-file-input" accept="image/jpeg,image/png" multiple disabled={!canManage||busy} onChange={e=>void upload(Array.from(e.target.files??[]))}/>{(message||error)&&<p role="status" className="notice">{message||error}</p>}{loading?<p role="status">جارٍ تحميل الصور…</p>:<div className="atelier-photo-grid">{rows.map(p=><div className="atelier-photo-tile" key={p.id}>{urls[p.storage_path]?<a href={urls[p.storage_path]} target="_blank" rel="noopener noreferrer"><img src={urls[p.storage_path]} alt={p.original_name}/></a>:<span>المعاينة غير متاحة</span>}<div><span>{p.is_cover?'الصورة الرئيسية':p.original_name}</span>{canManage&&<div className="actions">{!p.is_cover&&<button type="button" disabled={busy} onClick={()=>void change(p,'cover')}>تعيين رئيسية</button>}<button type="button" disabled={busy} onClick={()=>void change(p,'remove')}>إزالة</button></div>}</div></div>)}</div>}{!loading&&!rows.length&&<p className="empty">لم تُضف صور لهذه القطعة بعد.</p>}<small>JPG وPNG، حتى 5 ميجابايت للصورة. الصور متاحة لمستخدمي المشروع فقط. الإزالة تخفي الصورة وتحتفظ بسجلها.</small>{popup}</div>
}
