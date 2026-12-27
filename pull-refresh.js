/* Pull-to-refresh belongs to browsing surfaces, never payments, maps or sheets. */
(()=>{'use strict';
 let gesture=null,indicator,timer,reloading=false;
 const threshold=84;
 const excluded='button,a,input,textarea,select,[contenteditable="true"],[role="slider"],.gm-style,canvas,iframe,video,[data-no-pull-refresh]';
 const browsing=new Set(['appScreen','merchantStorePage','promoPage','favouritesPage','orderHistoryPage','savedAddressesPage']);
 const busy=()=>!!window.swiftOrderSending||document.documentElement.dataset.swiftOperationBusy==='true';
 const page=()=>document.querySelector('.shop-active-page')||document.getElementById('appScreen');
 function allowed(target,current){
  if(document.documentElement.classList.contains('swift-search-page')||!current||!browsing.has(current.id)||current.hidden||current.inert||getComputedStyle(current).display==='none'||document.querySelector('dialog[open]')||busy()||document.documentElement.classList.contains('swift-entry-loading'))return false;
  if(target.closest(excluded)||!current.contains(target))return false;
  for(let n=target;n&&n!==current.parentElement;n=n.parentElement){
   if(n.scrollTop>1)return false;
   if(n.scrollWidth>n.clientWidth+8&&/auto|scroll/.test(getComputedStyle(n).overflowX))return false;
  }
  return current.id!=='appScreen'||window.scrollY<=1;
 }
 function show(text,pull=0){
  if(!indicator){indicator=document.createElement('div');indicator.id='swiftPullRefresh';indicator.setAttribute('role','status');indicator.setAttribute('aria-live','polite');indicator.innerHTML='<span aria-hidden="true">↻</span><span data-pull-label></span>';document.body.append(indicator);}
  indicator.hidden=false;indicator.style.setProperty('--pull-distance',Math.min(56,pull*.55)+'px');
  const label=indicator.querySelector('[data-pull-label]');if(label.textContent!==text)label.textContent=text;
 }
 function reset(){gesture=null;if(!reloading&&indicator)indicator.hidden=true;}
 function reload(){
  if(reloading||busy()||document.querySelector('dialog[open]'))return reset();
  if(navigator.onLine===false){show('You’re offline. Reconnect to refresh.');clearTimeout(timer);timer=setTimeout(reset,1800);return;}
  reloading=true;show('Refreshing…',threshold);indicator.classList.add('is-refreshing');
  // Let the feedback paint; drafts and the authentication session remain stored.
  timer=setTimeout(()=>location.reload(),120);
 }
 function init(){
  document.addEventListener('touchstart',event=>{
   reset();if(reloading||event.defaultPrevented||event.touches.length!==1||window.innerWidth>900)return;
   const point=event.touches[0],current=page();
   if(point.clientX<32||point.clientX>window.innerWidth-24||!allowed(event.target,current))return;
   clearTimeout(timer);gesture={id:point.identifier,x:point.clientX,y:point.clientY,page:current,locked:false,pull:0};
  },{passive:true});
  document.addEventListener('touchmove',event=>{
   if(!gesture)return;
   if(event.touches.length!==1||busy()||page()!==gesture.page||!allowed(event.target,gesture.page))return reset();
   const point=event.touches[0],dx=Math.abs(point.clientX-gesture.x),dy=point.clientY-gesture.y;
   if(point.identifier!==gesture.id||dy<0||dx>18&&dx>dy)return reset();
   if(dy>14&&dy>dx*1.8)gesture.locked=true;
   if(!gesture.locked)return;
   if(event.cancelable)event.preventDefault();
   gesture.pull=dy;show(dy>=threshold?'Release to refresh':'Pull to refresh',dy);
  },{passive:false});
  document.addEventListener('touchend',event=>{
   const g=gesture;gesture=null;if(!g)return;
   const point=[...event.changedTouches].find(p=>p.identifier===g.id);
   if(g.locked&&g.pull>=threshold&&point&&point.clientY-g.y>=threshold&&page()===g.page&&allowed(event.target,g.page))reload();else reset();
  },{passive:true});
  document.addEventListener('touchcancel',reset,{passive:true});
  window.addEventListener('swift-region-change',reset);document.addEventListener('visibilitychange',reset);window.addEventListener('blur',reset);
 }
 if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',init,{once:true});else init();
})();
