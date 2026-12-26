import { createClient } from 'npm:@supabase/supabase-js@2.117.2';
const allowed=new Set(['https://swiftshopow.com','https://www.swiftshopow.com']);
export async function handler(req:Request){
 const origin=req.headers.get('origin')||'',headers={'Content-Type':'application/json','Cache-Control':'no-store','Vary':'Origin',...(allowed.has(origin)?{'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS'}:{})};
 const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers});
 if(origin&&!allowed.has(origin))return reply({error:'Origin is not allowed'},403);
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
 if(req.method!=='POST')return reply({error:'Use POST'},405);
 try{
  const token=req.headers.get('Authorization')||'';if(!/^Bearer .+/.test(token))return reply({error:'Administrator sign-in required'},401);
  const url=Deno.env.get('SUPABASE_URL')!,db=createClient(url,Deno.env.get('SUPABASE_ANON_KEY')!,{global:{headers:{Authorization:token}},auth:{persistSession:false,autoRefreshToken:false}});
  const identity=await db.auth.getUser();if(identity.error||!identity.data.user)return reply({error:'Administrator sign-in required'},401);
  const raw=await req.text();if(raw.length>4096)return reply({error:'Request is too large'},413);
  const b=JSON.parse(raw),category=String(b.category||''),id=String(b.request_id||''),email=String(b.email||'').trim().toLowerCase(),password=String(b.password||'');
  if(!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(id)||!category||category.length>100)return reply({error:'Invalid store request'},400);
  if(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)||email.length>254)return reply({error:'Enter a valid login email'},400);
  if(password&&(password.length<10||password.length>128))return reply({error:'Use a password with 10–128 characters'},400);
  const args={p_category:category,p_user:b.user_id||null,p_request:id},target=await db.rpc('swift_admin_store_login_target',args);
  if(target.error)return reply({error:target.error.message||'Store login access denied'},403);
  let uid=target.data.user_id;
  if(b.user_id&&String(b.expected_email||'').toLowerCase()!==String(target.data.email||'').toLowerCase())return reply({error:'The login email changed. Reopen the store editor before saving.'},409);
  if(!uid&&!password)return reply({error:'Set a password for the new store login'},400);
  const audit=await db.rpc('swift_admin_store_login_audit',{...args,p_action:'requested'});if(audit.error)return reply({error:audit.error.message},429);
  // The service key exists only in this server function. No arbitrary user ID is accepted.
  const service=createClient(url,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
  if(uid){
   const updated=await service.auth.admin.updateUserById(uid,{email,...(password?{password}:{}),email_confirm:true});
   if(updated.error)return reply({error:updated.error.message},400);
  }else{
   const created=await service.auth.admin.createUser({email,password,email_confirm:true,app_metadata:{swift_store_login_request:id,swift_store_login_category:category,swift_admin_created_by:identity.data.user.id}});
   if(created.error)return reply({error:created.error.message},400);uid=created.data.user.id;
  }
  if(!b.user_id){const attached=await db.rpc('swift_admin_store_login_attach',{p_category:category,p_user:uid,p_request:id});if(attached.error)return reply({error:'Login created but not linked. Retry this same request, or reopen the store if another login was linked.'},409);}
  const done=await db.rpc('swift_admin_store_login_audit',{p_category:category,p_user:uid,p_request:id,p_action:'updated'});
  return reply({saved:true,email,audit_pending:!!done.error});
 }catch{return reply({error:'Unable to confirm the login change. Reopen the editor to check its current email before retrying.'},400);}
}
if(import.meta.main)Deno.serve(handler);
