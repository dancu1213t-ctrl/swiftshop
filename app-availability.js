/* Verify availability before revealing customer UI; missing data never means closed. */
(() => {
 'use strict';
 let screen,message,area,state=null,verifiedZone='',active=null,sequence=0,browsingZone='',notice;
 const entry=()=>window.SwiftAppEntry;
 function zone(){try{return window.SwiftRegions?.zone||localStorage.getItem('swift-service-zone')||'orange-walk';}catch{return 'orange-walk';}}
 const statusKey=area=>'swiftshop.public-hours.v1:'+area;
 function cachedOpen(area){try{const value=JSON.parse(localStorage.getItem(statusKey(area))||'null');return value?.zone===area&&value.is_open===true&&Date.now()-value.at>=0&&Date.now()-value.at<300000;}catch{return false;}}
 function saveStatus(area){try{localStorage.setItem(statusKey(area),JSON.stringify({zone:area,is_open:state.is_open,at:Date.now()}));}catch{}}
 function build(){
  if(screen)return;
  screen=document.createElement('dialog');screen.id='swiftClosedScreen';
  screen.setAttribute('aria-labelledby','swiftClosedTitle');screen.setAttribute('aria-describedby','swiftClosedMessage');
  screen.innerHTML='<div class="swift-closed-content"><img src="app-icon-512.png" alt="SwiftShop"><p class="swift-closed-brand">SWIFTSHOP</p><span class="swift-closed-badge">Currently closed</span><h1 id="swiftClosedTitle" tabindex="-1">We’ll be back.</h1><p id="swiftClosedMessage" data-message></p><p data-area class="swift-closed-area"></p><p data-status role="status" aria-live="polite"></p></div>';
  screen.addEventListener('cancel',e=>e.preventDefault());document.body.append(screen);
  message=screen.querySelector('[data-message]');area=screen.querySelector('[data-area]');
 }
 function areaNotice(failed=false){
  if(!notice){notice=document.createElement('p');notice.className='area-status';notice.setAttribute('role','status');const text=document.createElement('span'),retry=document.createElement('button');retry.type='button';retry.textContent='Retry';retry.onclick=()=>refresh({force:true});notice.append(text,retry);document.querySelector('#appScreen .header')?.append(notice);}
  notice.hidden=false;notice.firstChild.textContent=failed?'Could not check service hours. You can keep browsing. ':'Checking service hours…';notice.lastChild.hidden=!failed;
 }
 function paint(){
  if(!state||verifiedZone!==zone())return;
  build();
  if(state.is_open){if(screen.open)screen.close();entry()?.settle('open');return;}
  message.textContent=state.message;
  area.textContent=window.SwiftRegions?.zones?.find(z=>z.id===verifiedZone)?.name||'Your service area';
  if(!screen.open){screen.inert=false;screen.showModal();window.SwiftNavigation?.refresh();screen.querySelector('h1').focus({preventScroll:true});}
  entry()?.settle('closed');
 }
 function refresh(options={}){
  if(typeof options==='boolean')options={force:options};
  const current=zone();
  if(active?.zone===current&&!options.force)return active.promise;
  if(active){active.controller.abort();active=null;}
  const id=++sequence,controller=new AbortController();
  const browsing=browsingZone===current&&!options.block;
  const blocking=!browsing&&(!!options.block||!state||verifiedZone!==current||entry()?.phase==='checking'||entry()?.phase==='unavailable');
  if(blocking)entry()?.hold();
  const request={zone:current,controller,promise:null};active=request;
  request.promise=(async()=>{
   const deadline=setTimeout(()=>controller.abort(),10000);
   const browseDeadline=setTimeout(()=>{if(id===sequence&&current===zone()&&blocking&&entry()?.phase==='checking'){browsingZone=current;entry()?.settle('open');areaNotice();}},1500);
   try{
    const client=typeof customerDataClient!=='undefined'?customerDataClient:window.supabaseClient;
    if(!client?.rpc)throw new Error('Availability client is not ready');
    const result=await client.rpc('swift_app_status',{p_zone:current}).abortSignal(controller.signal);
    if(id!==sequence||current!==zone())return;
    if(result.error)throw result.error;
    const data=result.data;
    if(!data||typeof data.is_open!=='boolean'||(data.zone_id&&data.zone_id!==current))throw new Error('Invalid availability response');
    state={is_open:data.is_open,message:typeof data.message==='string'&&data.message.trim()?data.message.slice(0,300):'We are closed right now. Please check back soon.'};
    verifiedZone=current;saveStatus(current);browsingZone='';if(notice)notice.hidden=true;paint();
   }catch(error){
    if(id===sequence&&current===zone()){if(browsingZone===current||browsing)areaNotice(true);else if(blocking)entry()?.unavailable();}
   }finally{clearTimeout(deadline);clearTimeout(browseDeadline);if(id===sequence)active=null;}
  })();
  return request.promise;
 }
 function foreground(){if(!document.hidden)refresh({block:true});}
 function suspend(){if(active){sequence++;active.controller.abort();active=null;}}
 function start(){
  build();const current=zone();if(cachedOpen(current)){browsingZone=current;entry()?.settle('open');areaNotice();refresh({force:true});}else refresh({block:true});
  setInterval(()=>{if(!document.hidden&&entry()?.phase!=='unavailable')refresh();},5000);
  window.addEventListener('swift-region-change',()=>{if(active?.zone===zone()||verifiedZone===zone())return;const browse=entry()?.phase==='open'||!!browsingZone;browsingZone=browse?zone():'';state=null;verifiedZone='';if(screen.open)screen.close();if(browse)areaNotice();refresh({block:!browse,force:true});});
  window.addEventListener('online',()=>refresh({block:entry()?.phase==='unavailable',force:true}));
  document.addEventListener('visibilitychange',()=>{if(document.hidden)suspend();else foreground();});
  window.addEventListener('pageshow',e=>{if(e.persisted)foreground();});
  window.addEventListener('swift-app-state',e=>{if(e.detail?.isActive)foreground();else suspend();});
  window.addEventListener('pagehide',suspend);
 }
 window.SwiftAvailability=Object.freeze({refresh});
 if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',start,{once:true});else start();
})();
