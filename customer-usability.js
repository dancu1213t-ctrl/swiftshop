(() => {
 'use strict';
 const topDialog=()=>document.activeElement?.closest?.('dialog[open]')||[...document.querySelectorAll('dialog[open]')].at(-1);
 let viewportQueued=false,lastViewportHeight='';
 const update=()=>{const v=window.visualViewport;if(!v)return;const height=v.height+'px';if(height===lastViewportHeight)return;lastViewportHeight=height;document.documentElement.style.setProperty('--swift-viewport-height',height);/* location-search-viewport.js owns keyboard layout and its root class. */};
 const scheduleViewport=()=>{if(viewportQueued)return;viewportQueued=true;requestAnimationFrame(()=>{viewportQueued=false;update();});};
 window.visualViewport?.addEventListener('resize',scheduleViewport,{passive:true});window.visualViewport?.addEventListener('scroll',scheduleViewport,{passive:true});window.addEventListener('resize',scheduleViewport,{passive:true});document.addEventListener('focusout',scheduleViewport);
 document.addEventListener('focusin',event=>{update();if(event.target.id==='searchInput'||!event.target.matches('input,textarea,select')||event.target.closest('#creditPurchaseScreen,#creditConfirmScreen'))return;setTimeout(()=>{if(document.activeElement===event.target)event.target.scrollIntoView({block:'nearest',behavior:window.matchMedia?.('(prefers-reduced-motion: reduce)')?.matches?'instant':'smooth'});},180);});update();
 document.addEventListener('DOMContentLoaded',()=>{
  const navigation=window.SwiftNavigation;if(!navigation)return;const original=navigation.back;
  navigation.back=function(){
   const dialog=topDialog();
   if(dialog){const close=dialog.querySelector('[data-close],[data-qr-close],#cloClose');if(close){if(!close.disabled)close.click();}else if(dialog.dispatchEvent(new Event('cancel',{cancelable:true})))dialog.close();return true;}
   return original.apply(this,arguments);
  };
 });
 // Dialogs created after the navigation coordinator also support Escape/back and focus restoration.
 document.addEventListener('keydown',e=>{if(e.key!=='Escape'||e.defaultPrevented)return;const dialog=topDialog();if(dialog){const close=dialog.querySelector('[data-close],[data-qr-close]');if(close){close.click();e.preventDefault();}}});
 // Edge-only swipe: never capture map pans, form controls or horizontal carousels.
 document.addEventListener('DOMContentLoaded',()=>{
  let gesture=null;
  const blocked='input,textarea,select,button,a,[contenteditable="true"],[role="slider"],.gm-style,canvas,iframe,video,[data-no-swipe-back]';
  const top=()=>topDialog()||document.querySelector('.shop-active-page');
  const busy=()=>window.swiftOrderSending||window.SwiftNearby?.busy;
  const reset=()=>{gesture=null;};
  document.addEventListener('touchstart',event=>{
   reset();if(event.defaultPrevented||event.touches.length!==1||window.innerWidth>900||busy())return;
   const point=event.touches[0],page=top();
   if(!page||point.clientX>32||!page.contains(event.target)||event.target.closest(blocked))return;
   for(let n=event.target;n&&n!==page;n=n.parentElement){if(n.scrollWidth>n.clientWidth+8&&/auto|scroll/.test(getComputedStyle(n).overflowX))return;}
   gesture={id:point.identifier,x:point.clientX,y:point.clientY,at:performance.now(),page,locked:false};
  },{passive:true});
  document.addEventListener('touchmove',event=>{
   if(!gesture)return;if(event.touches.length!==1||busy()||top()!==gesture.page){reset();return;}
   const point=event.touches[0],dx=point.clientX-gesture.x,dy=Math.abs(point.clientY-gesture.y);
   if(point.identifier!==gesture.id||dx< -8||dy>24&&dy>Math.abs(dx)){reset();return;}
   if(dx>18&&dx>dy*1.6)gesture.locked=true;
   if(gesture.locked&&event.cancelable)event.preventDefault();
  },{passive:false});
  document.addEventListener('touchend',event=>{
   const g=gesture;reset();if(!g||!g.locked||busy()||top()!==g.page)return;
   const point=[...event.changedTouches].find(p=>p.identifier===g.id);if(!point)return;
   const dx=point.clientX-g.x,dy=Math.abs(point.clientY-g.y);
   if(dx>=Math.min(96,window.innerWidth*.24)&&dx>dy*1.8&&performance.now()-g.at<1200)window.SwiftNavigation?.back();
  },{passive:true});
  document.addEventListener('touchcancel',reset,{passive:true});
  window.addEventListener('swift-region-change',reset);document.addEventListener('visibilitychange',reset);window.addEventListener('blur',reset);
 });
})();

