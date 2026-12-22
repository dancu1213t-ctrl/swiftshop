import {createClient} from 'npm:@supabase/supabase-js@2.117.2';
const url=Deno.env.get('SUPABASE_URL')!;
const service=createClient(url,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!,{auth:{persistSession:false,autoRefreshToken:false}});
const escape=(s:unknown)=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]!));
async function processQueue(){
 const key=Deno.env.get('RESEND_API_KEY'),from=Deno.env.get('SWIFT_EMAIL_FROM')||Deno.env.get('SWIFT_RECEIPT_FROM');
 if(!key||!from)return{configured:false,processed:0};let processed=0;
 for(let i=0;i<5;i++){
 const claim=await service.rpc('swiftpay_topup_email_claim');if(claim.error)throw Error('Queue unavailable');const job=claim.data;if(!job)break;
 const update=(data:Record<string,unknown>)=>service.from('swiftpay_topups').update(data).eq('id',job.id).eq('email_lease',job.email_lease);
 try{
 const message=job.email_message||{from,to:['cuyazir@gmail.com'],subject:'SwiftPay top-up pending · BZ$'+(job.amount_cents/100).toFixed(2),html:'<div style="font:16px/1.6 Arial;color:#171717;max-width:560px;margin:auto;padding:28px"><h1>Top-up awaiting review</h1><p>'+escape(job.name)+' submitted <strong>BZ$'+(job.amount_cents/100).toFixed(2)+'</strong>.</p><p>Bank reference: '+escape(job.bank_reference)+'<br>Request: '+escape(job.id)+'</p><p>Open the admin portal to view the private screenshot and verify the transfer before approving.</p><a href="https://swiftshopow.com/admin" style="display:inline-block;padding:12px 20px;background:#ff6a00;color:#111;text-decoration:none;border-radius:12px">Review top-up</a></div>',text:job.name+' submitted a SwiftPay top-up of BZ$'+(job.amount_cents/100).toFixed(2)+'. Verify the transfer and receipt at https://swiftshopow.com/admin . Request '+job.id};
 if(!job.email_message){const frozen=await update({email_message:message});if(frozen.error)throw Error('Could not prepare alert');}
 const response=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json','Idempotency-Key':'swiftpay-topup/'+job.id},body:JSON.stringify(message),signal:AbortSignal.timeout(15000)});
 const result=await response.json().catch(()=>({}));if(!response.ok||!result.id){const permanent=response.status>=400&&response.status<500&&![408,429].includes(response.status);await update({email_status:permanent||job.email_attempts>=5?'review':'failed',email_error:'Email provider '+response.status,email_next_at:new Date(Date.now()+120000).toISOString()});if(response.status===429)break;}else{const saved=await update({email_status:'sent',email_provider_id:result.id,email_error:null});if(saved.error)throw Error('Acknowledgment failed');processed++;}
 }catch{await update({email_status:job.email_attempts>=5?'review':'failed',email_error:'Temporary delivery failure',email_next_at:new Date(Date.now()+120000).toISOString()});}
 await new Promise(r=>setTimeout(r,650));
 }
 return{configured:true,processed};
}
Deno.serve(async req=>{
 const headers={'Content-Type':'application/json','Cache-Control':'no-store'};const reply=(data:unknown,status=200)=>new Response(JSON.stringify(data),{status,headers});
 if(req.method!=='POST')return reply({error:'Use POST'},405);
 const secret=Deno.env.get('DELIVERY_PUSH_WORKER_SECRET');if(!secret||req.headers.get('x-delivery-worker-secret')!==secret)return reply({error:'Unauthorized'},401);
 const body=await req.json().catch(()=>({}));if(body.action==='setup')return reply({configured:!!Deno.env.get('RESEND_API_KEY')&&!!(Deno.env.get('SWIFT_EMAIL_FROM')||Deno.env.get('SWIFT_RECEIPT_FROM'))});
 if(body.action==='test'){
 const key=Deno.env.get('RESEND_API_KEY'),from=Deno.env.get('SWIFT_EMAIL_FROM')||Deno.env.get('SWIFT_RECEIPT_FROM');if(!key||!from)return reply({configured:false},503);
 try{const sent=await fetch('https://api.resend.com/emails',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json','Idempotency-Key':'swiftpay-topup-setup/20261222'},body:JSON.stringify({from,to:['cuyazir@gmail.com'],subject:'SwiftPay top-up alerts are ready',text:'SwiftShop top-up requests will now appear in your admin portal with the bank transfer screenshot. Pending requests will trigger an email alert here. Verify the actual bank transfer before clicking Approve. No top-up or wallet credit was created for this setup check. Review requests: https://swiftshopow.com/admin',html:'<div style="font:16px/1.6 Arial;padding:24px"><h1>SwiftPay top-up alerts are ready</h1><p>Pending requests will appear in your admin portal with a private bank transfer screenshot.</p><p>Verify the actual bank transfer before approving.</p><p>No top-up or wallet credit was created for this setup check.</p><a href="https://swiftshopow.com/admin">Open SwiftShop Admin</a></div>'}),signal:AbortSignal.timeout(15000)});return reply({accepted:sent.ok,providerStatus:sent.status},sent.ok?200:502);}catch{return reply({accepted:false},503);}
 }
 try{return reply(await processQueue());}catch{return reply({error:'Top-up alert queue unavailable'},503);}
});
