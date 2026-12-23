import type {SupabaseClient} from '@supabase/supabase-js';
export const photoError=(error:unknown)=>error&&typeof error==='object'&&'message' in error?String(error.message):'تعذر إتمام العملية';
export async function uploadAtelierPhotos(client:SupabaseClient,project:string,item:string,files:File[]){
 let completed=0;
 for(const file of files){let path:string|null=null;let registered=false;
  try{
   if(!file.size||file.size>5242880)throw Error('الحد الأقصى 5 ميجابايت للصورة');
   const bytes=new Uint8Array(await file.slice(0,8).arrayBuffer());
   const type=bytes.join(',')==='137,80,78,71,13,10,26,10'?'image/png':bytes[0]===255&&bytes[1]===216&&bytes[2]===255?'image/jpeg':null;
   if(!type)throw Error('يُسمح بصور PNG وJPG فقط');
   path=`${project}/${item}/${crypto.randomUUID()}.${type==='image/png'?'png':'jpg'}`;
   const upload=await client.storage.from('atelier-photos').upload(path,file,{contentType:type,upsert:false});if(upload.error){path=null;throw upload.error}
   const result=await client.rpc('register_atelier_photo',{p_project:project,p_item:item,p_path:path,p_name:file.name,p_type:type});if(result.error)throw result.error;
   registered=true;completed++;
  }catch(error){
   // A completed registration is never removed. Storage policy also blocks deleting it.
   let cleanup='';if(path&&!registered){try{const result=await client.storage.from('atelier-photos').remove([path]);if(result.error)cleanup=' تعذر تنظيف الملف غير المسجل؛ يلزم مراجعته إداريًا.'}catch{cleanup=' تعذر تنظيف الملف غير المسجل؛ يلزم مراجعته إداريًا.'}}
   return {completed,error:`${file.name}: ${photoError(error)}${cleanup}`};
  }
 }
 return {completed,error:null};
}
