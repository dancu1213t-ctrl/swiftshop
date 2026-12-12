/* Store filters affect the directory only; favourites retain their shopping actions. */
(()=>{'use strict';
function init(){
 const directory=document.getElementById('shopStoreDirectory'),tabs=document.querySelector('.store-navigation-wrapper .main-tabs-scroll');
 if(!directory||!tabs)return;
 directory.querySelector('.store-directory-row').before(tabs);tabs.classList.add('directory-category-filters');tabs.setAttribute('aria-label','Filter local stores by category');
 let selected='general';
 const buttons=[...tabs.querySelectorAll('.main-tab-btn')];
 const groups=new Map(buttons.map(b=>[b,(b.getAttribute('onclick')||'').split("'")[1]||'general']));
 function groupFor(card){
  const category=card.dataset.storeCategory;
  const record=window.SwiftRegions?.stores?.find(r=>r.category===category);
  if(record?.business_type)return record.business_type.toLowerCase();
  const sources=[...document.querySelectorAll('.category-panel .cat-btn')];
  const source=sources.find(b=>b.dataset.storeCategory===category||(b.getAttribute('onclick')||'').includes("setCategory('"+category+"'"));
  return source?.closest('.category-panel')?.id.replace('panel-','')||(card.querySelector('.home-store-category')?.textContent||'').trim().toLowerCase();
 }
 function apply(){
  for(const card of directory.querySelectorAll('.store-directory-card')){
   const group=groupFor(card);
   card.classList.toggle('directory-filtered-out',selected!=='general'&&group!==selected);
  }
  for(const b of buttons){const active=groups.get(b)===selected;b.classList.toggle('active',active);b.setAttribute('aria-pressed',String(active));}
 }
 for(const b of buttons){b.type='button';b.onclick=()=>{selected=groups.get(b);apply();directory.querySelector('.store-directory-row').scrollLeft=0;};}
 // Keep the original General product shortcuts independent of store filtering.
 document.querySelectorAll('.store-navigation-wrapper .category-panel').forEach(p=>p.classList.toggle('active',p.id==='panel-general'));
 const style=document.createElement('style');style.textContent=`
 html.swift-design body #appScreen #shopStoreDirectory#shopStoreDirectory .store-directory-card.directory-filtered-out{display:none!important}
 #shopStoreDirectory .directory-category-filters{display:flex!important;flex-wrap:wrap!important;gap:8px!important;overflow:visible!important;width:100%!important;box-sizing:border-box;margin:18px 0 14px!important;padding:0!important}
 #shopStoreDirectory .directory-category-filters .main-tab-btn{flex:0 0 auto!important;min-width:0!important;touch-action:manipulation}
 .store-navigation-wrapper .category-panel:not(#panel-general){display:none!important}
 @media(max-width:749px){#shopStoreDirectory .directory-category-filters{display:grid!important;grid-template-columns:repeat(3,minmax(0,1fr))!important;gap:8px!important}#shopStoreDirectory .directory-category-filters .main-tab-btn{width:100%!important;padding:10px 6px!important;font-size:12px!important;justify-content:center!important}}
 `;document.head.append(style);
 const row=directory.querySelector('.store-directory-row');
 new MutationObserver(apply).observe(row,{childList:true,subtree:true});
 window.addEventListener('swift-region-change',apply);
 const update=window.SwiftHomeStores?.update;if(update)window.SwiftHomeStores.update=function(...args){const result=update.apply(this,args);apply();return result;};
 apply();
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',()=>queueMicrotask(init));else init();
})();
