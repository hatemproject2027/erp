import {createClient} from 'npm:@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'};
const reply=(status:number,data:unknown)=>new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});if(req.method!=='POST')return reply(405,{error:'Method not allowed'});
 const url=Deno.env.get('SUPABASE_URL'),key=Deno.env.get('SUPABASE_ANON_KEY'),secret=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');if(!url||!key||!secret)return reply(503,{error:'Server not configured'});
 const authorization=req.headers.get('Authorization');if(!authorization)return reply(401,{error:'تسجيل الدخول مطلوب'});
 const actor=createClient(url,key,{global:{headers:{Authorization:authorization}},auth:{persistSession:false}});
 const {data:identity,error:authError}=await actor.auth.getUser();if(authError||!identity.user)return reply(401,{error:'جلسة غير صالحة'});
 let body;try{body=await req.json()}catch{return reply(400,{error:'طلب غير صالح'})}
 if(typeof body.user_id!=='string'||!/^[-0-9a-f]{36}$/i.test(body.user_id)||body.user_id===identity.user.id)return reply(400,{error:'لا يمكنك حذف حسابك الحالي'});
 const {error:archive}=await actor.rpc('delete_erp_user',{p_user:body.user_id});if(archive)return reply(403,{error:'تعذر إلغاء الصلاحيات؛ تحقق من تحديث 023 وصلاحيتك الإدارية'});
 const admin=createClient(url,secret,{auth:{persistSession:false}});
 const {error:files}=await admin.rpc('release_deleted_user_documents',{p_user:body.user_id});if(files)return reply(409,{error:'توقف وصول المستخدم، لكن لم يُحذف حساب Auth؛ طبّق تحديث 024 ثم أعد المحاولة من الإدارة'});
 const {error:deleted}=await admin.auth.admin.deleteUser(body.user_id,false);
 if(deleted)return reply(409,{error:'توقف الوصول، لكن حذف Auth لم يكتمل؛ راجع أي ملفات يملكها المستخدم خارج مستندات ERP أو علاقات قاعدة إضافية'});
 return reply(200,{deleted:true});
});
