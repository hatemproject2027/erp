import {createClient} from 'npm:@supabase/supabase-js@2';
const cors={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'};
const reply=(status:number,value:unknown)=>new Response(JSON.stringify(value),{status,headers:{...cors,'Content-Type':'application/json'}});
Deno.serve(async req=>{
 if(req.method==='OPTIONS')return new Response('ok',{headers:cors});
 if(req.method!=='POST')return reply(405,{error:'Method not allowed'});
 const url=Deno.env.get('SUPABASE_URL'),anon=Deno.env.get('SUPABASE_ANON_KEY'),secret=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
 if(!url||!anon||!secret)return reply(503,{error:'إعدادات الخادم غير مكتملة'});
 const authorization=req.headers.get('Authorization');if(!authorization)return reply(401,{error:'تسجيل الدخول مطلوب'});
 const actor=createClient(url,anon,{global:{headers:{Authorization:authorization}},auth:{persistSession:false,autoRefreshToken:false}});
 const {data:identity,error:authError}=await actor.auth.getUser();if(authError||!identity.user)return reply(401,{error:'جلسة غير صالحة'});
 const {data:allowed,error:permissionError}=await actor.rpc('has_permission',{p_permission:'users',p_project:null});
 if(permissionError||allowed!==true)return reply(403,{error:'صلاحية إدارة المستخدمين مطلوبة'});
 let input;try{input=await req.json()}catch{return reply(400,{error:'طلب غير صالح'})}
 const {email,password,role,projects}=input;
 if(typeof email!=='string'||!email.includes('@')||email.length>254||typeof password!=='string'||password.length<12||password.length>128||!['manager','accountant','finance','owner'].includes(role)||!Array.isArray(projects)||!projects.length||projects.some((p:unknown)=>typeof p!=='string')||(role==='manager'&&projects.length!==1))return reply(400,{error:'تحقق من البريد وكلمة مرور 12 حرفًا والدور والمشروع'});
 const admin=createClient(url,secret,{auth:{persistSession:false,autoRefreshToken:false}});
 const {data:created,error:createError}=await admin.auth.admin.createUser({email:email.trim().toLowerCase(),password,email_confirm:true});
 if(createError||!created.user)return reply(400,{error:createError?.code==='email_exists'?'البريد موجود بالفعل؛ افتح المستخدم لتعديل صلاحياته':'تعذر إنشاء الحساب؛ تحقق من البريد وسياسة كلمة المرور أو وجود الحساب مسبقًا'});
 const {error:assignError}=await actor.rpc('admin_assign_user',{p_email:created.user.email,p_role:role,p_projects:projects,p_permissions:role==='owner'?['read']:role==='manager'?['read','draft','post']:['read','draft','post','users'],p_headquarters:role!=='manager'});
 if(assignError){const cleanup=await admin.auth.admin.deleteUser(created.user.id);return reply(400,{error:cleanup.error?'أُنشئ الحساب دون صلاحيات؛ راجعه من لوحة Supabase قبل إعادة المحاولة':'تعذر تعيين الدور والمشروع؛ تم التراجع عن إنشاء الحساب'})}
 return reply(201,{id:created.user.id,email:created.user.email});
});
