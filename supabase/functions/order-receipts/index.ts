import {createClient} from 'npm:@supabase/supabase-js@2.117.2';
import {renderReceipt} from './template.mjs';
const url=Deno.env.get('SUPABASE_URL')!;
const service=createClient(url,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
const origins=new Set(['https://swiftshopow.com','https://www.swiftshopow.com','https://dancu1213t-ctrl.github.io']);
function settings(){return{key:Deno.env.get('RESEND_API_KEY'),from:Deno.env.get('SWIFT_RECEIPT_FROM')||Deno.env.get('SWIFT_EMAIL_FROM'),disabled:Deno.env.get('SWIFT_RECEIPTS_DISABLED')==='true'};}
async function processQueue(){
 const cfg=settings();if(!cfg.key||!cfg.from||cfg.disabled)return{configured:!!cfg.key&&!!cfg.from,disabled:cfg.disabled,processed:0};
 let processed=0;
 for(let i=0;i<10;i++){
  const claim=await service.rpc('swift_order_receipt_claim');if(claim.error)throw Error('Receipt queue unavailable');
  const job=claim.data;if(!job)break;
  try{
   let message=job.message;
   if(!message){
    message={from:cfg.from,to:[job.recipient],...renderReceipt(job.payload)};
    const freeze=await service.from('swift_order_receipts').update({message}).eq('id',job.id).eq('lease_id',job.lease_id);
    if(freeze.error)throw Error('Receipt could not be prepared');
   }
   const response=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+cfg.key,'Content-Type':'application/json','Idempotency-Key':'swift-order-receipt/'+job.id},body:JSON.stringify(message),signal:AbortSignal.timeout(15000)});
   const result=await response.json().catch(()=>({}));
   if(!response.ok||!result.id){
    const code=String(result.name||result.error?.code||'provider_error').replace(/[^a-z0-9_]/gi,'').slice(0,70);
    const permanent=response.status>=400&&response.status<500&&![408,429].includes(response.status);
    const status=permanent||job.attempts>=5?'review':'failed';
    const retry=new Date(Date.now()+(response.status===429?15:2)*60000).toISOString();
    await service.from('swift_order_receipts').update({status,last_error:'Provider '+response.status+' '+code,next_attempt_at:retry}).eq('id',job.id).eq('lease_id',job.lease_id);
    console.warn('Order receipt provider failure',response.status,code);if(response.status===429)break;
   }else{
    const saved=await service.from('swift_order_receipts').update({status:'sent',provider_id:result.id,last_error:null,sent_at:new Date().toISOString()}).eq('id',job.id).eq('lease_id',job.lease_id);
    if(saved.error)throw Error('Provider accepted receipt; retry with the same idempotency key');
    processed++;
   }
  }catch{
   await service.from('swift_order_receipts').update({status:job.attempts>=5?'review':'failed',last_error:'Temporary send or acknowledgment failure; retry uses the same email key.',next_attempt_at:new Date(Date.now()+120000).toISOString()}).eq('id',job.id).eq('lease_id',job.lease_id);
  }
  await new Promise(resolve=>setTimeout(resolve,650));
 }
 return{configured:true,processed};
}
Deno.serve(async req=>{
 const origin=req.headers.get('origin')||'',headers={'Content-Type':'application/json','Cache-Control':'no-store','Vary':'Origin',...(origins.has(origin)?{'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization,apikey,content-type,x-client-info','Access-Control-Allow-Methods':'POST,OPTIONS'}:{})};
 const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers});
 if(origin&&!origins.has(origin))return reply({error:'Origin not allowed'},403);
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers});
 if(req.method!=='POST')return reply({error:'Use POST'},405);
 const worker=Deno.env.get('DELIVERY_PUSH_WORKER_SECRET');
 if(worker&&req.headers.get('x-delivery-worker-secret')===worker){try{return reply(await processQueue());}catch{return reply({error:'Receipt queue unavailable'},503);}}
 try{
  const db=createClient(url,Deno.env.get('SUPABASE_ANON_KEY')!,{global:{headers:{Authorization:req.headers.get('authorization')||''}},auth:{persistSession:false}});
  const {data,error}=await db.auth.getUser();if(error||!data.user)return reply({error:'Sign in required'},401);
  const role=await db.rpc('swift_worker_kind');if(role.error||role.data!=='admin')return reply({error:'Administrator required'},403);
  const raw=await req.text();if(raw.length>2000)return reply({error:'Request too large'},413);
  const body=JSON.parse(raw),cfg=settings();
  if(body.action==='setup')return reply({configured:!!cfg.key&&!!cfg.from,disabled:cfg.disabled,sender:cfg.from||null});
  if(body.action==='health'){const r=await db.rpc('swift_order_receipt_health');if(r.error)throw r.error;return reply(r.data);}
  if(body.action==='preview'||body.action==='test'){
   const receipt=renderReceipt({order_id:'00000000-0000-4000-8000-000000000001',reference:'PREVIEW',event:'completed',created_at:'2026-12-12T18:00:00Z',items:[{name:'Iced latte',category:'Your local cafe',quantity:2,price:6.5},{name:'Chocolate chip cookie',category:'Your local cafe',quantity:1,price:3}],total:19,delivery_fee:3,platform_fee:0,tip:0,payment:'Cash',payment_state:'pending'});
   if(body.action==='preview')return reply(receipt);
   if(!cfg.key||!cfg.from)return reply({error:'Email sender is not configured'},503);
   if(!data.user.email_confirmed_at||!data.user.email)return reply({error:'Verified administrator email required'},403);
   const r=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+cfg.key,'Content-Type':'application/json'},body:JSON.stringify({from:cfg.from,to:[data.user.email],...receipt,subject:'[Preview only] SwiftShop order receipt'}),signal:AbortSignal.timeout(15000)});
   return r.ok?reply({accepted:true}):reply({error:'Provider rejected the preview'},502);
  }
  return reply({error:'Unknown action'},400);
 }catch{return reply({error:'Receipt request could not be completed'},400);}
});

