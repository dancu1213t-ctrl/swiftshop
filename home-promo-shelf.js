/* A separate compact shelf for SwiftShop-managed partner promos. */
(()=>{'use strict';
const make=(tag,text,cls)=>{const n=document.createElement(tag);if(text!=null)n.textContent=text;if(cls)n.className=cls;return n;};

 // Mouse dragging supplements native touch and trackpad scrolling.
 function enableMouseDrag(row){
  if(!row)return;
  row.tabIndex=0;row.setAttribute('role','region');row.setAttribute('aria-label','SwiftShop promos. Use left and right arrow keys to browse.');
  let gesture=null,blockClick=false,clearClickTimer;
  const finish=e=>{
   if(!gesture||e.pointerId!==gesture.id)return;
   const previous=gesture;gesture=null;
   row.style.scrollSnapType=previous.snap;row.style.scrollBehavior=previous.behavior;
   row.classList.remove('store-row-dragging');
   if(row.hasPointerCapture(previous.id))row.releasePointerCapture(previous.id);
   if(previous.dragged){clearTimeout(clearClickTimer);clearClickTimer=setTimeout(()=>{blockClick=false;},350);}
  };
  row.addEventListener('pointerdown',e=>{
   if(e.pointerType!=='mouse'||e.button!==0||!e.isPrimary||row.scrollWidth<=row.clientWidth)return;
   if(e.target.closest('input,textarea,select,[contenteditable="true"]'))return;
   clearTimeout(clearClickTimer);blockClick=false;
   gesture={id:e.pointerId,x:e.clientX,y:e.clientY,left:row.scrollLeft,dragged:false,snap:row.style.scrollSnapType,behavior:row.style.scrollBehavior};
  });
  window.addEventListener('pointermove',e=>{
   if(!gesture||e.pointerId!==gesture.id)return;
   if(!(e.buttons&1)){finish(e);return;}
   const dx=e.clientX-gesture.x,dy=e.clientY-gesture.y;
   if(!gesture.dragged){
    if(Math.abs(dy)>Math.abs(dx)&&Math.abs(dy)>7){finish(e);return;}
    if(Math.abs(dx)<7)return;
    gesture.dragged=true;blockClick=true;row.style.scrollSnapType='none';row.style.scrollBehavior='auto';
    row.classList.add('store-row-dragging');row.setPointerCapture(e.pointerId);
   }
   e.preventDefault();row.scrollLeft=gesture.left-dx;
  },{passive:false});
  window.addEventListener('pointerup',finish);
  window.addEventListener('pointercancel',finish);
  row.addEventListener('lostpointercapture',finish);
  window.addEventListener('blur',()=>{if(gesture)finish({pointerId:gesture.id});});
  row.addEventListener('click',e=>{if(blockClick&&e.detail!==0){e.preventDefault();e.stopImmediatePropagation();blockClick=false;}},true);
  row.addEventListener('dragstart',e=>{if(gesture)e.preventDefault();});
  row.addEventListener('keydown',e=>{
   if(e.target!==row||!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return;
   e.preventDefault();const distance=Math.max(180,row.clientWidth*.7),reduce=window.matchMedia('(prefers-reduced-motion: reduce)').matches;
   row.scrollTo({left:e.key==='Home'?0:e.key==='End'?row.scrollWidth:row.scrollLeft+(e.key==='ArrowRight'?distance:-distance),behavior:reduce?'auto':'smooth'});
  });
  const style=document.createElement('style');
  style.textContent='@media(hover:hover) and (pointer:fine){.swift-home-promo-row{cursor:grab}.swift-home-promo-row.store-row-dragging,.swift-home-promo-row.store-row-dragging *{cursor:grabbing!important;user-select:none!important}}';
  document.head.append(style);
 }

function boot(){
 if(document.getElementById('swiftHomePromos'))return;
 const anchor=document.getElementById('homeLiveOffers')||document.getElementById('shopStoreDirectory');if(!anchor)return;
 const section=make('section',null,'swift-home-promos');section.id='swiftHomePromos';section.hidden=true;
 const header=make('header'),title=make('h2','SwiftShop promos'),more=make('button','See more →');more.type='button';more.onclick=()=>window.SwiftHomeOffers?.openPromos();
 header.append(title,more);const row=make('div',null,'swift-home-promo-row');section.append(header,row);anchor.after(section);enableMouseDrag(row);
 let version=0,loading=false,signature='';
 async function load(){
  const ticket=++version;loading=true;
  try{const all=await window.SwiftHomeOffers.list();if(ticket!==version)return;const offers=all.filter(r=>r.swift_promo);const next=JSON.stringify(offers);if(next===signature){section.hidden=!offers.length;return;}signature=next;const left=row.scrollLeft;row.replaceChildren();section.hidden=!offers.length;
   for(const offer of offers.slice(0,8)){const card=make('button',null,'swift-home-promo');card.type='button';card.setAttribute('aria-label',offer.title+' · View promo');
    const art=make('img');art.src=/^https:\/\//i.test(offer.image_url||'')?offer.image_url:'';art.alt='';art.loading='lazy';art.decoding='async';art.draggable=false;
    const copy=make('span',null,'swift-home-promo-copy'),partner=window.SwiftRegions?.stores.find(s=>s.category===offer.category)?.name||offer.category;
    copy.append(make('small','SwiftShop offer'),make('strong',offer.title),make('span',partner));card.setAttribute('aria-label',offer.title+' · '+partner+' · View promo');art.onerror=()=>{art.hidden=true;card.classList.add('is-image-missing');};card.append(copy,art);card.onclick=()=>window.SwiftHomeOffers.view(offer);row.append(card);
   }
  row.scrollLeft=left;}catch{if(ticket!==version)return;signature='';if(ticket===version&&!row.children.length){section.hidden=false;const retry=make('button','Promos could not load · Retry');retry.type='button';retry.onclick=load;row.replaceChildren(retry);}}finally{if(ticket===version)loading=false;}
 }
 load();window.addEventListener('swift-region-change',()=>{section.hidden=true;load();});window.addEventListener('online',load);document.addEventListener('visibilitychange',()=>{if(!document.hidden)load();});setInterval(()=>{if(!document.hidden&&!loading)load();},60000);
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',boot);else boot();
})();