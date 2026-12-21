/* One surface owns cold entry and foreground availability checks. */
(() => {
 'use strict';
 const root=document.documentElement;
 let domReady=false,phase='checking',surface,timer;
 function mount(){
  if(surface||!document.body)return;
  surface=document.createElement('dialog');surface.id='swiftAppEntry';surface.setAttribute('aria-label','SwiftShop startup');
  surface.addEventListener('cancel',e=>e.preventDefault());
  surface.innerHTML='<div class="swift-entry-content"><img src="app-icon-192.png" alt="SwiftShop" width="64" height="64"><p class="swift-entry-brand">SwiftShop</p><p data-entry-status role="status" aria-live="polite">Getting your service area ready…</p><button type="button" data-entry-retry hidden>Try again</button></div>';
  surface.querySelector('[data-entry-retry]').onclick=()=>{hold();if(window.SwiftAvailability)window.SwiftAvailability.refresh({block:true,force:true});else location.reload();};
  document.body.append(surface);
 }
 function paint(){
  mount();if(!surface)return;
  const blocked=!domReady||phase==='checking'||phase==='unavailable';
  root.classList.toggle('swift-entry-loading',blocked);
  if(blocked){surface.hidden=false;if(!surface.open)surface.showModal();}
  else{if(surface.open)surface.close();surface.hidden=true;}
  surface.setAttribute('aria-busy',String(phase==='checking'));
  surface.querySelector('[data-entry-status]').textContent=phase==='unavailable'?'We couldn’t check your service area. Check your connection and try again.':'Getting your service area ready…';
  surface.querySelector('[data-entry-retry]').hidden=phase!=='unavailable';
 }
 function unavailable(){clearTimeout(timer);phase='unavailable';paint();}
 function hold(){phase='checking';root.classList.add('swift-entry-loading');clearTimeout(timer);timer=setTimeout(unavailable,12000);paint();}
 function settle(next){if(next!=='open'&&next!=='closed')return unavailable();clearTimeout(timer);phase=next;paint();}
 window.SwiftAppEntry=Object.freeze({hold,settle,unavailable,get phase(){return phase;}});
 root.classList.add('swift-entry-loading');if('scrollRestoration' in history)history.scrollRestoration='manual';
 function ready(){domReady=true;paint();}
 if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',ready,{once:true});else ready();
 window.addEventListener('pagehide',hold);
 document.addEventListener('visibilitychange',()=>{if(document.hidden)hold();});
 window.addEventListener('swift-app-state',e=>{if(e.detail?.isActive===false)hold();});hold();
})();
