import { useState, type FormEvent } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
export function AuthPanel({client}:{client:SupabaseClient}) {
 const [mode,setMode]=useState<'login'|'signup'>('login');
 const [email,setEmail]=useState('mohamed@hatem.com'),[password,setPassword]=useState(''),[message,setMessage]=useState(''),[busy,setBusy]=useState(false),[showPassword,setShowPassword]=useState(false);
 async function submit(e:FormEvent){e.preventDefault();setBusy(true);setMessage('');try{
 const {error}= mode==='signup'?await client.auth.signUp({email,password}):await client.auth.signInWithPassword({email,password});
 if(error)throw error;
 if(mode==='signup')setMessage('تم إرسال طلب التسجيل. تحقق من بريدك لتأكيد الحساب. الوصول للمشروعات يحتاج منح صلاحية من المسؤول.');
 }catch{setMessage(mode==='signup'?'تعذر التسجيل. تحقق من البيانات أو إعدادات التسجيل وحاول مجددًا.':'تعذر الدخول. تحقق من البريد وكلمة المرور وتأكيد الحساب.')}finally{setBusy(false)}}
 return <div className="auth-layout"><div className="auth-story"><span className="eyebrow">حاتم لإدارة الأعمال</span><h2>كل مشروع.<br/>صورة مالية أوضح.</h2><p>تابع القيود والأرصدة من مساحة عمل واحدة، بصلاحيات مستقلة لكل مشروع.</p><div className="story-list"><span>01 <b>خمسة مشروعات، إدارة مركزية</b></span><span>02 <b>قيود واضحة وأرصدة دقيقة</b></span><span>03 <b>وصول حسب صلاحية المستخدم</b></span></div><div className="story-note">النظام المالي · الجنيه المصري</div></div><section className="login"><span className="login-mark">ح</span><h2>{mode==='login'?'مرحبًا بعودتك':'إنشاء حساب جديد'}</h2><p>{mode==='login'?'سجّل الدخول إلى مساحة العمل المالية.':'أنشئ هويتك ثم اطلب صلاحية الوصول من المسؤول.'}</p><div className="auth-tabs" aria-label="خيارات الحساب"><button type="button" className={mode==='login'?'selected':''} onClick={()=>{setMode('login');setMessage('')}}>تسجيل الدخول</button><button type="button" className={mode==='signup'?'selected':''} onClick={()=>{setMode('signup');setMessage('')}}>حساب جديد</button></div><form onSubmit={submit}><label>البريد الإلكتروني<input dir="ltr" autoComplete="email" type="email" placeholder="name@example.com" required value={email} onChange={e=>setEmail(e.target.value)}/></label><label>كلمة المرور<span className="password-field"><input dir="ltr" autoComplete={mode==='signup'?'new-password':'current-password'} type={showPassword?'text':'password'} minLength={mode==='signup'?12:1} placeholder={mode==='signup'?'12 حرفًا على الأقل':'أدخل كلمة المرور'} required value={password} onChange={e=>setPassword(e.target.value)}/><button type="button" aria-label={showPassword?'إخفاء كلمة المرور':'إظهار كلمة المرور'} aria-pressed={showPassword} onClick={()=>setShowPassword(!showPassword)}>{showPassword?'إخفاء':'إظهار'}</button></span></label>{message&&<div role="status" className="notice">{message}</div>}<button className="primary auth-submit" disabled={busy}>{busy?'جارٍ التنفيذ…':mode==='login'?'الدخول إلى النظام ←':'إنشاء الحساب ←'}</button></form><p className="auth-footnote">حسابك لا يعرض إلا المشروعات المصرّح لك بها.</p></section></div>
}





