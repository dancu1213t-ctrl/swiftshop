/* One fresh location check per order attempt; recipient pins never replace the customer's saved address. */
(()=>{'use strict';let recipientPoint='',busy=false,recipientVersion=0;const $=id=>document.getElementById(id);
const client=()=>typeof customerDataClient!=='undefined'?customerDataClient:supabaseClient;
function gps(){return new Promise((resolve,reject)=>{
 if(!navigator.geolocation){reject(Error('Device location is unavailable. Use a supported phone/browser with location enabled, or order for someone else.'));return;}
 navigator.geolocation.getCurrentPosition(p=>{const c=p.coords,age=Date.now()-p.timestamp;
  if(!Number.isFinite(c.latitude)||!Number.isFinite(c.longitude)||!Number.isFinite(c.accuracy)||c.accuracy<=0||c.accuracy>250||!Number.isFinite(age)||age>90000||age< -15000){reject(Error('Your location is too old or approximate. Enable precise location and try again.'));return;}
  resolve({latitude:c.latitude,longitude:c.longitude,accuracy:c.accuracy,recorded_at:new Date(p.timestamp).toISOString()});
 },e=>reject(Error(e.code===1?'Allow location access to order for yourself. For a friend, select Ordering for someone else and pin their address.':'Could not check your device location. Enable precise location and try again.')),{enableHighAccuracy:true,maximumAge:0,timeout:15000});
});}
async function confirmRecipient(point,options={}){
 const ticket=++recipientVersion,signal=options.signal||AbortSignal.timeout(15000);
 if(!point||!Number.isFinite(Number(point.lat))||!Number.isFinite(Number(point.lng))||Math.abs(Number(point.lat))>90||Math.abs(Number(point.lng))>180)throw Error('Choose a valid recipient pin.');
 const {data,error}=await client().rpc('swift_zone_at',{p_lat:Number(point.lat),p_lng:Number(point.lng)}).abortSignal(signal);if(error)throw error;
 if(signal.aborted||ticket!==recipientVersion)throw Object.assign(new Error('Recipient confirmation cancelled'),{name:'AbortError'});
 if(data!==window.SwiftRegions?.zone)throw Error('Choose the recipient’s shopping area before saving this pin.');
 options.beforeCommit?.();
 recipientPoint=Number(point.lat)+','+Number(point.lng);const status=$('giftPinStatus');if(status)status.textContent='Recipient pin saved for dispatch.';if($('giftAreaConfirmed'))$('giftAreaConfirmed').checked=true;
 return recipientPoint;
}
async function validate(snapshot){
 if(snapshot.courier_service||snapshot.pickup_service||!snapshot.items?.length)return;
 const status=$('orderSubmitStatus');if(status)status.textContent=snapshot.gift?'Checking the recipient’s delivery district…':'Checking your current location and delivery district…';
 const device=snapshot.gift?null:await gps();
 const request={customer_location:snapshot.customer_location,items:snapshot.items,gift:snapshot.gift||null,customer_name:snapshot.customer_name,phone:snapshot.phone,payment:snapshot.payment};
 const {data,error}=await client().rpc('swift_checkout_district_check',{p_snapshot:request,p_device:device}).abortSignal(AbortSignal.timeout(15000));
 if(error)throw Error(error.message||'Could not verify your delivery district. Please try again.');
 if(!data?.token)throw Error('Delivery district was not confirmed. Please try again.');
 snapshot.district_check_token=data.token;
}
function reset(){recipientVersion++;recipientPoint='';const n=$('giftPinStatus');if(n)n.textContent='Choose the recipient’s exact delivery entrance.';if($('giftAreaConfirmed'))$('giftAreaConfirmed').checked=false;}
function boot(){const fields=$('giftFields'),toggle=$('giftEnabled');if(!fields||!toggle)return;
 const hint=document.createElement('p');hint.className='district-check-hint';hint.textContent='For yourself, we check your current device district when you send the order. For someone else, choose their local delivery pin below.';toggle.closest('.gift-card')?.before(hint);
 const section=document.createElement('div');section.className='district-recipient-pin';const button=document.createElement('button');button.type='button';button.textContent='Pin recipient’s delivery address';button.className='group-secondary';
 const status=document.createElement('p');status.id='giftPinStatus';status.setAttribute('role','status');section.append(button,status);$('giftAddress')?.closest('label')?.after(section);reset();
 button.onclick=async()=>{if(busy)return;busy=true;button.disabled=true;try{
  if(!window.SwiftRidePinPicker)throw Error('The map is still loading. Please try again.');
  const values=recipientPoint.split(',').map(Number),point=recipientPoint?{lat:values[0],lng:values[1]}:null;
  const r=await window.SwiftRidePinPicker.open({kind:'dropoff',point,originId:'orderBox',allowAreaChange:true,allowGPS:false,brand:'SWIFTSHOP',title:'Pin recipient’s address'});if(!r)return;
  const pin=r.point.lat+','+r.point.lng;const response=await client().rpc('swift_zone_at',{p_lat:r.point.lat,p_lng:r.point.lng}).abortSignal(AbortSignal.timeout(15000));if(response.error)throw response.error;
  if(response.data!==window.SwiftRegions?.zone)throw Error('Pin the recipient inside the store’s selected service area. Change district first if needed.');
  recipientPoint=pin;status.textContent='Recipient pin confirmed. Delivery stays inside the store’s district.';if($('giftAreaConfirmed'))$('giftAreaConfirmed').checked=true;
  await window.SwiftRegions?.quote(null,true);window.refreshCartTotals?.();
 }catch(e){reset();status.textContent=e.message||'Could not confirm the recipient pin.';}finally{busy=false;button.disabled=false;}};
 toggle.addEventListener('change',()=>{reset();window.SwiftRegions?.quote(null,true).then(()=>window.refreshCartTotals?.()).catch(()=>{});});
 $('giftAddress')?.addEventListener('input',reset);$('giftPhone')?.addEventListener('input',reset);window.addEventListener('swift-region-change',reset);window.addEventListener('swift-customer-session-ready',reset);
}
window.SwiftDistrictCheckout={validate,confirmRecipient,recipientCoordinates:()=>recipientPoint};
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',boot);else boot();
})();
