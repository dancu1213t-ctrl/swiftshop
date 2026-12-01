(() => {
 'use strict';
 const el=(tag,text,cls)=>{const n=document.createElement(tag);if(text!==undefined)n.textContent=text;if(cls)n.className=cls;return n;};
 const btn=(text,fn,cls='po-button')=>{const n=el('button',text,cls);n.type='button';n.onclick=fn;return n;};
 const admin=()=>window.SwiftAdmin?.verified?window.SwiftAdmin.client:null;
 const publicClient=()=>typeof supabaseClient!=='undefined'?supabaseClient:null;
 const live=r=>r.published&&Date.parse(r.starts_at)<=Date.now()&&(!r.ends_at||Date.parse(r.ends_at)>Date.now());
 const safeImage=url=>/^https:\/\//i.test(url||'')?url:'';
 const offerCategories=['Grocery','Pizza','Sushi','Burgers','Fast Food','American','Wings','Desserts','Breakfast','Mexican','Gifts','BBQ','Italian','Asian','Coffee','Pharmacy'];
 let selectedCategory='';const defaultOfferCategories=[...offerCategories];
 function paintCategoryControls(){if(!feed)return;const nav=feed.querySelector('.po-categories');if(nav){nav.replaceChildren();for(const name of ['All',...offerCategories]){const b=btn('',()=>chooseCategory(name==='All'?'':name),'po-category');b.dataset.poCategory=name==='All'?'':name;b.setAttribute('aria-pressed',String(b.dataset.poCategory===selectedCategory));b.append(categoryIcon(name),el('span',name));nav.append(b);}}if(form){const picker=form.querySelector('[data-po-category-picker]');picker.replaceChildren();for(const name of offerCategories){const label=el('label'),input=el('input');input.type='checkbox';input.dataset.offerCategory=name;input.checked=tags.includes(name);input.onchange=()=>{tags=tags.filter(t=>t!==name);if(input.checked)tags.push(name);paintTags();};label.append(input,el('span',name));picker.append(label);}}}
 async function refreshOfferTabs(){try{const {data,error}=await publicClient().from('swift_offer_tabs').select('name,position').order('position').order('name');if(error)throw error;offerCategories.splice(0,offerCategories.length,...new Set([...defaultOfferCategories,...(data||[]).map(r=>r.name)]));paintCategoryControls();}catch{console.warn('Offer tabs unavailable; existing tabs retained.');}}
 function categoryIcon(name){
 const drawings={
 Grocery:'<path fill="#e95027" d="M10 28h44l-6 28H16z"/><path stroke="#19864f" stroke-width="9" d="M20 29V15m8 14V10"/><rect x="33" y="9" width="9" height="24" rx="4" fill="#f4bb29"/><path fill="#63bfe8" d="m44 15 9 3-5 16-9-3z"/>',
 Pizza:'<path fill="#ffd65a" d="m13 54 9-43 35 26z"/><path d="m22 11 35 26" stroke="#d88c35" stroke-width="9" stroke-linecap="round"/><g fill="#e84537"><circle cx="30" cy="26" r="5"/><circle cx="24" cy="40" r="4"/><circle cx="41" cy="36" r="4"/></g>',
 Sushi:'<rect x="9" y="24" width="46" height="23" rx="6" fill="#fff0d8"/><path fill="#f94561" d="M9 24q22-25 46 0v10H9z"/><path fill="#172e22" d="M28 14h12v34H28z"/>',
 Burgers:'<path fill="#ed9535" d="M10 27q2-30 44 0zM10 44h44q0 15-22 15T10 44"/><path stroke="#258b46" stroke-width="7" d="m10 33 10 3 12-4 12 4 10-3"/><path stroke="#783729" stroke-width="9" d="M12 42h40"/>',
 'Fast Food':'<path stroke="#ffc83c" stroke-width="6" d="M20 37 16 10m12 27V6m8 31 5-29m3 31 9-23"/><path fill="#f53e49" d="m12 29 42 4-7 26H19z"/>',
 Coffee:'<ellipse cx="30" cy="49" rx="27" ry="7" fill="#e3aa66"/><path fill="#dd680c" d="M10 20h37v22q-2 14-18 14T10 42z"/><ellipse cx="29" cy="20" rx="19" ry="9" fill="#663317"/><ellipse cx="29" cy="21" rx="15" ry="5" fill="#ffe1a1"/><path fill="none" stroke="#dd680c" stroke-width="7" d="M48 25q20 0 8 19h-9"/>',
 Gifts:'<path fill="#138951" d="M9 23h46v35H9z"/><path fill="#ffbc4b" d="M27 23h10v35H27z"/><path fill="none" stroke="#ffbc4b" stroke-width="5" d="M32 23Q7 3 18 8q12-3 14 15Q57 3 46 8q-12-3-14 15"/>',
 Pharmacy:'<rect x="12" y="12" width="40" height="45" rx="10" fill="#2d9e77"/><path stroke="#fff" stroke-width="8" d="M32 23v23M20 35h24"/>',
 Desserts:'<ellipse cx="32" cy="35" rx="24" ry="17" fill="#d69a48"/><g fill="#65351f"><circle cx="20" cy="30" r="3"/><circle cx="37" cy="27" r="3"/><circle cx="30" cy="42" r="3"/><circle cx="46" cy="37" r="3"/></g>',
 Breakfast:'<g fill="#edb653" stroke="#c7872e" stroke-width="2"><ellipse cx="32" cy="44" rx="24" ry="10"/><ellipse cx="32" cy="35" rx="24" ry="10"/><ellipse cx="32" cy="26" rx="24" ry="10"/></g><rect x="26" y="19" width="12" height="8" rx="2" fill="#fff0a1"/>',
 Mexican:'<path fill="#ffce52" d="M7 49q1-53 50 0z"/><path fill="#864222" d="M15 44q3-32 34 0z"/><path stroke="#269850" stroke-width="7" d="m16 34 7 7 7-12 9 10 8-4"/>',
 American:'<rect x="8" y="23" width="49" height="24" rx="12" fill="#edab47"/><path stroke="#b84727" stroke-width="12" stroke-linecap="round" d="m16 28 33 13"/><path stroke="#ffc63c" stroke-width="3" d="m18 27 6 9 9-3 5 10 8-2"/>',
 Wings:'<path fill="#d86d19" d="M15 19q22-12 27 8t-20 23Q4 42 15 19"/><path stroke="#f4ddc0" stroke-width="8" stroke-linecap="round" d="m40 40 12 11"/>',
 BBQ:'<ellipse cx="32" cy="46" rx="28" ry="9" fill="#e6ae50"/><path fill="#963f25" d="m8 26 41-9 8 23-41 10z"/><path stroke="#e99062" stroke-width="4" d="m18 25 5 19m7-22 5 19m7-22 5 19"/>',
 Italian:'<ellipse cx="32" cy="38" rx="28" ry="18" fill="#efce92"/><g fill="none" stroke="#e74834" stroke-width="4"><ellipse cx="32" cy="37" rx="21" ry="12"/><ellipse cx="32" cy="37" rx="13" ry="7"/></g><path fill="#16874f" d="m35 20 12-12 2 13z"/>',
 Asian:'<path fill="#df4134" d="M7 30h50q-4 29-25 29T7 30"/><ellipse cx="32" cy="30" rx="25" ry="12" fill="#ffe4a5"/><path fill="none" stroke="#d5a24d" stroke-width="3" d="M15 30q12-17 15 0t18 0M20 34q13-13 27 0"/><path stroke="#70552e" stroke-width="3" d="m39 5 10 29M49 3 5 30"/>'};
 const svg=document.createElementNS('http://www.w3.org/2000/svg','svg');svg.setAttribute('viewBox','0 0 64 64');svg.setAttribute('aria-hidden','true');svg.innerHTML=drawings[name]||drawings.Grocery;return svg;
 }

 // Mouse dragging supplements native touch and trackpad scrolling.
 function enableMouseDrag(row){
  if(row?.dataset.mouseDragReady)return;if(row)row.dataset.mouseDragReady='true';
  if(!row)return;
  row.classList.add('po-drag-row');row.tabIndex=0;row.setAttribute('role','region');row.setAttribute('aria-label','Use left and right arrow keys to browse.');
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
  style.textContent='@media(hover:hover) and (pointer:fine){.po-drag-row{cursor:grab}.po-drag-row.store-row-dragging,.po-drag-row.store-row-dragging *{cursor:grabbing!important;user-select:none!important}}';
  document.head.append(style);
 }

 function promoPrice(r){const options=r.order_config?.options||[];if(!options.length)return null;const required=(r.order_config.groups||[]).reduce((sum,g)=>sum+[...(g.choices||[])].sort((a,b)=>a.price_cents-b.price_cents).slice(0,Number(g.min)||0).reduce((n,c)=>n+Number(c.price_cents),0),0);return Math.min(...options.map(o=>Number(o.price_cents)))+required;}
 function promoCard(r){
  const c=btn('',()=>window.SwiftOfferOrdering.open(r),'po-promo-card'),copy=el('span',undefined,'po-promo-copy'),art=el('img');
  copy.append(el('small','SwiftShop offer'),el('strong',r.title),el('span','Prepared by '+storeName(r.category),'po-promo-store'));
  const price=promoPrice(r);if(price!==null)copy.append(el('b',(r.order_config.options.length>1?'From ':'')+'BZ$'+(price/100).toFixed(2)+' →'));
  art.src=safeImage(r.image_url);art.alt='';art.loading='lazy';art.draggable=false;art.onerror=()=>{art.hidden=true;};
  c.append(copy,art);c.setAttribute('aria-label',r.title+' · '+storeName(r.category)+' · View bundle');return c;
 }
 function paintPromos(rows){
  const section=feed.querySelector('[data-po-promos]'),row=section.querySelector('.po-promo-row');row.replaceChildren();section.hidden=!rows.length;
  for(const r of rows)row.append(promoCard(r));
 }

 function chooseCategory(value){selectedCategory=value;feed.querySelectorAll('[data-po-category]').forEach(b=>b.setAttribute('aria-pressed',String(b.dataset.poCategory===value)));loadFeed();}
 const generalDestinations=new Set(['Snack','Drink','Household','Hygiene','Vegetables','Treats']);let destinations=[];
 function populateDestinations(){const general=form.elements.destination.value==='general',select=form.elements.category,previous=select.value;select.replaceChildren();if(general)select.append(new Option('General','Snack'));else for(const category of destinations.filter(c=>!generalDestinations.has(c)))select.append(new Option(storeName(category),category));if([...select.options].some(o=>o.value===previous))select.value=previous;form.querySelector('[data-po-destination-label]').parentElement.hidden=general;}
 const names=new Map();let feed,adminPage,form,manageList,status,editing=null,tags=[],image='',busy=false,pendingAdmin=false,feedVersion=0,storeVersion=0;
 async function query(client,category,all=false){if(!client)throw Error('Connection unavailable.');let q=client.from('swift_store_offers').select('*').order('created_at',{ascending:false});if(category)q=q.eq('category',category);if(!all)q=q.eq('published',true);const {data,error}=await q.abortSignal(AbortSignal.timeout(15000));if(error)throw error;if(!all)await window.SwiftDistrictMaps?.ready().catch(()=>null);return all?data||[]:(data||[]).filter(r=>live(r)&&(!window.SwiftDistrictMaps?(!window.SwiftRegions||window.SwiftRegions.allowed(r.category)):window.SwiftDistrictMaps.offerAllowed(r)));}
 function storeName(category){return window.SwiftRegions?.stores.find(r=>r.category===category)?.name||names.get(category)||category;}
 function card(r,visit=true){
  const c=el('article',undefined,'po-card'),art=el('div',undefined,'po-art'),img=el('img');img.src=safeImage(r.image_url);img.alt=r.title;img.loading='lazy';img.onerror=()=>{img.hidden=true;art.classList.add('po-image-missing');art.append(el('span','Offer image unavailable'));};art.append(img);
  if(!visit)art.append(el('span',live(r)?'Published':'Draft','po-live'));if(r.tags?.[0])art.append(el('span',r.tags[0],'po-feature-tag'));
  const copy=el('div',undefined,'po-card-copy');copy.append(el('h3',r.pickup_name||(r.is_general||generalDestinations.has(r.category)?'SwiftShop':storeName(r.category))),el('strong',r.title));if(r.description)copy.append(el('p',r.description));
  const tagRow=el('div',undefined,'po-tags');for(const t of r.tags||[])tagRow.append(el('span',t));if(r.swift_promo)copy.append(el('small','Offer by SwiftShop · Prepared by '+storeName(r.category),'po-promo-attribution'));copy.append(tagRow);
  
  c.append(art,copy);
  if(visit){const link=btn('See Options →',()=>window.SwiftOfferOrdering.open(r),'po-store-link');c.classList.add('po-clickable');c.onclick=e=>{if(e.target.closest('button,a,input,select,textarea'))return;window.SwiftOfferOrdering.open(r);};link.setAttribute('aria-label',r.title+' · See Options');c.append(link);art.setAttribute('aria-hidden','true');}
  return c;
 }

 function offerGroups(rows){
  const groups=new Map();
  for(const r of rows){
   const key=r.is_general||generalDestinations.has(r.category)?'pickup:'+(r.pickup_name||r.id):'store:'+r.category;
   if(!groups.has(key))groups.set(key,{key,category:r.category,name:r.pickup_name||(r.is_general||generalDestinations.has(r.category)?'SwiftShop':storeName(r.category)),general:r.is_general||generalDestinations.has(r.category),offers:[]});
   groups.get(key).offers.push(r);
  }
  return [...groups.values()];
 }
 function compactOfferItem(r,option){
  const item=el('article',undefined,'po-menu-item'),art=btn('',()=>window.SwiftOfferOrdering.open(r,option?.id),'po-menu-art'),img=el('img');
  img.src=safeImage(r.image_url);img.alt='';img.loading='lazy';img.decoding='async';img.draggable=false;img.onerror=()=>{img.hidden=true;};
  art.setAttribute('aria-label','View '+r.title+(option?' · '+option.label:''));art.append(img);
  if(r.swift_promo)art.append(el('span','SwiftShop offer','po-menu-badge'));
  const name=el('h3',option&&r.order_config.options.length>1?option.label:r.title);
  const subtitle=option&&r.order_config.options.length>1?r.title:option&&option.label!==r.title?option.label:'';
  const view=()=>window.SwiftOfferOrdering.open(r,option?.id);
  const plus=btn(option?'+':'→',view,'po-menu-plus');plus.setAttribute('aria-label',(option?'Choose ':'View ')+(option?.label||r.title));
  const imageWrap=el('div',undefined,'po-menu-image-wrap');imageWrap.append(art,plus);item.append(imageWrap,name);
  if(subtitle)item.append(el('p',subtitle,'po-menu-subtitle'));
  if(option){const price=el('div',undefined,'po-menu-price');const required=(r.order_config.groups||[]).some(g=>g.min>0);price.append(el('strong',(required?'From ':'')+'BZ$'+((required?promoPrice({...r,order_config:{...r.order_config,options:[option]}}):option.price_cents)/100).toFixed(2)));item.append(price);}
  else item.append(el('p','View offer','po-menu-subtitle'));
  return item;
 }
 function renderOfferGroups(grid,rows){
  grid.classList.add('po-grouped-feed');
  for(const group of offerGroups(rows)){
   const section=el('section',undefined,'po-store-group'),header=el('header',undefined,'po-store-group-header'),identity=el('div',undefined,'po-store-group-identity'),copy=el('div');
   const registry=window.SwiftRegions?.stores.find(s=>s.category===group.category),logo=safeImage(registry?.logo);
   if(logo&&!group.general){const img=el('img');img.src=logo;img.alt='';img.loading='lazy';img.className='po-store-group-logo';identity.append(img);}else identity.append(el('span',group.name.slice(0,1).toUpperCase(),'po-store-group-initial'));
   copy.append(el('h2',group.name),el('p',group.offers.some(o=>o.swift_promo)?'SwiftShop specials · Partner offers':'Local offers'));
   identity.append(copy);header.append(identity);
   if(!group.general&&window.openMerchantStore){const visit=btn('→',()=>{feed.style.display='none';window.openMerchantStore(group.category);},'po-store-group-visit');visit.setAttribute('aria-label','Visit '+group.name);header.append(visit);}
   const row=el('div',undefined,'po-menu-row');
   for(const r of group.offers){const options=r.order_config?.enabled?r.order_config.options||[]:[];if(options.length)for(const option of options)row.append(compactOfferItem(r,option));else row.append(compactOfferItem(r));}
   section.append(header,row);grid.append(section);enableMouseDrag(row);row.setAttribute('aria-label',group.name+' offers. Use left and right arrow keys to browse.');
  }
 }
 async function loadFeed(){const stamp=++feedVersion;const grid=feed.querySelector('[data-po-grid]'),count=feed.querySelector('[data-po-count]');feed.querySelector('[data-po-promos]').hidden=true;grid.replaceChildren(el('p','Loading offers…','po-empty'));count.textContent='';try{const rows=await query(publicClient());if(stamp!==feedVersion||feed.style.display==='none')return;const text=feed.querySelector('[data-po-search]').value.toLowerCase().trim();const filtered=rows.filter(r=>(!selectedCategory||(r.tags||[]).includes(selectedCategory))&&[storeName(r.category),r.title,...r.tags].join(' ').toLowerCase().includes(text));grid.replaceChildren();count.textContent=filtered.length+' '+(filtered.length===1?'offer':'offers');const promos=filtered.filter(r=>r.swift_promo);paintPromos(promos);renderOfferGroups(grid,filtered);if(!filtered.length)grid.append(el('div',(text||selectedCategory)?'No matching offers. Try another store or tag.':'No live offers yet. Check back for offers from your local stores.','po-empty'));}catch(e){if(stamp!==feedVersion)return;grid.replaceChildren(el('p','Offers could not load. '+e.message,'po-empty'),btn('Try again',loadFeed));}}
 window.SwiftHomeOffers={list:()=>query(publicClient()),open:()=>openFeed(),view:offer=>window.SwiftOfferOrdering.open(offer)};
 window.addEventListener('swift-region-change',()=>{if(feed?.style.display==='block')loadFeed();});
 function openFeed(){window.closeProfile?.();document.getElementById('sidePanel')?.classList.remove('open','active');document.getElementById('overlay')?.classList.remove('show');feed.style.display='block';feed.scrollTop=0;window.SwiftNavigation?.refresh();refreshOfferTabs();loadFeed();}
 async function storeOffers(category){const stamp=++storeVersion;const page=document.getElementById('merchantStorePage');let section=page.querySelector('.po-store-offers');if(!section){section=el('section',undefined,'po-store-offers');page.querySelector('.store-search-row')?.before(section);}section.hidden=true;section.replaceChildren();try{const rows=await query(publicClient(),category);if(stamp!==storeVersion||page.style.display==='none')return;if(!rows.length)return;section.hidden=false;const head=el('header');head.append(el('h2','Offers at '+storeName(category)),el('span','● LIVE','po-inline-live'));const grid=el('div',undefined,'po-grid po-store-grid');for(const r of rows){const c=card(r,false);c.append(btn('See Options →',()=>window.SwiftOfferOrdering.open(r)));grid.append(c);}section.append(head,grid);}catch{if(stamp===storeVersion){section.hidden=false;section.append(el('p','Store offers could not load.'),btn('Retry offers',()=>storeOffers(category)));}}}
 function setBusy(on){busy=on;form.querySelectorAll('input,textarea,select,button').forEach(n=>n.disabled=on);}
 function paintTags(){const host=form.querySelector('[data-po-tags]');host.replaceChildren();form.querySelectorAll('[data-offer-category]').forEach(n=>n.checked=tags.includes(n.dataset.offerCategory));for(const t of tags){const b=btn(t+' ×',()=>{tags=tags.filter(x=>x!==t);paintTags();},'po-tag-remove');b.setAttribute('aria-label','Remove tag '+t);host.append(b);}}
 function addTags(){const input=form.elements.newTag;const values=input.value.split(',').map(t=>t.trim()).filter(Boolean);if(values.some(t=>t.length>60)){status.textContent='Keep each tag under 60 characters.';return false;}const next=[...new Set([...tags,...values])];if(next.join(',').length>4000){status.textContent='This offer has too many tags. Remove a few first.';return false;}tags=next;input.value='';paintTags();return true;}
 function preview(){const host=form.querySelector('[data-po-preview]');host.replaceChildren();if(image){const img=el('img');img.src=safeImage(image);img.alt='Offer preview';host.append(img);}else host.append(el('span','Your offer image appears here'));}
 function reset(){window.SwiftOfferOrdering?.write();editing=null;image='';tags=[];const category=form.elements.category.value,destination=form.elements.destination.value;form.reset();form.elements.destination.value=destination;form.elements.category.value=category;form.elements.published.checked=true;form.querySelector('[data-po-save]').textContent='Publish offer';paintTags();preview();window.SwiftOfferAdminTools?.write();}
 async function loadAdmin(){const category=form.elements.category.value,general=form.elements.destination.value==='general';manageList.replaceChildren(el('p','Loading offers…'));try{const allRows=await query(admin(),general?null:category,true);const rows=allRows.filter(r=>general?(r.is_general||generalDestinations.has(r.category)):!r.is_general);manageList.replaceChildren();if(!rows.length)manageList.append(el('p','No offers for this destination yet.','po-empty'));for(const r of rows){const c=card(r,false),actions=el('div',undefined,'po-manage-actions');actions.append(btn('Edit',()=>{if(busy)return;editing=r.id;form.elements.swiftPromo.checked=!!r.swift_promo;if(r.category!==form.elements.category.value){if(![...form.elements.category.options].some(o=>o.value===r.category))form.elements.category.append(new Option('General',r.category));form.elements.category.value=r.category;}window.SwiftOfferAdminTools?.write(r);window.SwiftOfferOrdering?.write(r.order_config);image=r.image_url;tags=[...r.tags];form.elements.title.value=r.title;form.elements.description.value=r.description;form.elements.published.checked=r.published;form.elements.ends.value=r.ends_at?localDate(r.ends_at):'';form.querySelector('[data-po-save]').textContent='Save changes';paintTags();preview();form.scrollIntoView({block:'start',behavior:'auto'});form.elements.title.focus();}),btn(r.published?'Unpublish':'Publish',async()=>{if(busy)return;setBusy(true);status.textContent='Updating offer…';try{const {error}=await admin().from('swift_store_offers').update({published:!r.published,updated_at:new Date().toISOString()}).eq('id',r.id);if(error)throw error;await loadAdmin();status.textContent=r.published?'Offer hidden from customers.':'Offer published. If it has expired, update its end time first.';}catch(e){status.textContent=e.message;}finally{setBusy(false);}}),btn('Delete offer',async()=>{if(busy)return;if(!confirm('Delete “'+r.title+'” from '+storeName(r.category)+'? This removes the offer from customers and your list. Existing order records remain unchanged.'))return;setBusy(true);status.textContent='Deleting offer…';try{const {data,error}=await admin().from('swift_store_offers').delete().eq('id',r.id).select('id');if(error)throw error;if(!data?.length)throw Error('Offer was not deleted. Check your admin session and try again.');if(editing===r.id)reset();await loadAdmin();status.textContent='Offer deleted.';}catch(e){status.textContent=e.message;}finally{setBusy(false);}},'po-button po-delete'));c.append(actions);manageList.append(c);}}catch(e){manageList.replaceChildren(el('p',e.message),btn('Retry',loadAdmin));}}
 function localDate(value){const d=new Date(value);return new Date(d.getTime()-d.getTimezoneOffset()*60000).toISOString().slice(0,16);}
 async function upload(file){if(!['image/jpeg','image/png','image/webp'].includes(file.type)||file.size>10*1024*1024)throw Error('Use a JPG, PNG or WebP image under 10 MB.');const src=URL.createObjectURL(file);try{const img=new Image();img.src=src;await img.decode();const canvas=document.createElement('canvas'),scale=Math.min(1,1600/Math.max(img.naturalWidth,img.naturalHeight));canvas.width=Math.max(1,Math.round(img.naturalWidth*scale));canvas.height=Math.max(1,Math.round(img.naturalHeight*scale));canvas.getContext('2d').drawImage(img,0,0,canvas.width,canvas.height);const blob=await new Promise(resolve=>canvas.toBlob(resolve,'image/webp',.88));if(!blob||blob.size>2097152)throw Error('Image is too large after resizing. Choose a smaller photo.');const path=crypto.randomUUID()+'.webp',bucket=admin().storage.from('store-offers');const {error}=await bucket.upload(path,blob,{contentType:'image/webp',upsert:false});if(error)throw error;return bucket.getPublicUrl(path).data.publicUrl;}finally{URL.revokeObjectURL(src);}}
 async function showAdmin(){if(!admin()){pendingAdmin=true;window.closeProfile?.();window.openAdminLogin();return;}pendingAdmin=false;document.getElementById('adminScreen').style.display='none';adminPage.style.display='block';adminPage.scrollTop=0;window.SwiftNavigation?.refresh();status.textContent='Loading stores…';try{const {data,error}=await admin().from('stores').select('category').order('category').abortSignal(AbortSignal.timeout(15000));if(error)throw error;destinations=[...new Set([...(data||[]).map(s=>s.category),...names.keys()].filter(c=>c&&!['Pickup','Taco','Tacos','RequestRide'].includes(c)))].sort((a,b)=>storeName(a).localeCompare(storeName(b)));populateDestinations();if(!form.elements.category.options.length)throw Error('No stores are available yet.');reset();await refreshOfferTabs();status.textContent='Choose a destination, upload an image and add your offer details.';await loadAdmin();}catch(e){status.textContent=e.message;}}
 document.addEventListener('DOMContentLoaded',()=>{
  document.querySelectorAll('.cat-btn[onclick]').forEach(n=>{const category=n.getAttribute('onclick').match(/setCategory\('([^']+)'/)?.[1];if(category)names.set(category,n.querySelector('img')?.alt||n.querySelector('span')?.textContent||category);});
  feed=document.getElementById('promoPage');feed.classList.add('po-page');feed.replaceChildren();
  const header=el('header',undefined,'po-page-header');header.append(btn('←',()=>window.closePromoPage()),el('h1','Live Local Offers'));header.querySelector('button').setAttribute('aria-label','Back');feed.append(header);const categories=el('nav',undefined,'po-categories');categories.setAttribute('aria-label','Offer categories');for(const name of ['All',...offerCategories]){const b=btn('',()=>chooseCategory(name==='All'?'':name),'po-category');b.dataset.poCategory=name==='All'?'':name;b.setAttribute('aria-pressed',String(name==='All'));b.append(categoryIcon(name),el('span',name));categories.append(b);}feed.append(categories);enableMouseDrag(categories);
 const promos=el('section',undefined,'po-promo-section');promos.dataset.poPromos='';promos.hidden=true;const promoHeader=el('header'),promoRow=el('div',undefined,'po-promo-row');promoHeader.append(el('h2','SwiftShop specials'));const controls=el('div',undefined,'po-promo-controls');for(const [direction,name]of [[-1,'Previous promos'],[1,'Next promos']]){const b=btn(direction<0?'←':'→',()=>promoRow.scrollBy({left:direction*Math.max(250,promoRow.clientWidth*.8),behavior:matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth'}));b.setAttribute('aria-label',name);controls.append(b);}promoHeader.append(controls);promos.append(promoHeader,promoRow);feed.append(promos);enableMouseDrag(promoRow);
 
  const toolbar=el('div',undefined,'po-toolbar'),search=el('input');search.type='search';search.placeholder='Search stores, offers or tags';search.setAttribute('aria-label','Search offers');search.dataset.poSearch='';let searchTimer;search.oninput=()=>{clearTimeout(searchTimer);searchTimer=setTimeout(loadFeed,250);};const count=el('span');count.dataset.poCount='';count.setAttribute('role','status');toolbar.append(count,search,btn('Reset',()=>{search.value='';chooseCategory('');}));const grid=el('div',undefined,'po-grid');grid.dataset.poGrid='';feed.append(toolbar,grid);
  window.fetchAndShowPromos=openFeed;
  for(const n of document.querySelectorAll('[onclick="fetchAndShowPromos()"] span:last-child,.hero-live-promos'))if(/Live Deals/.test(n.textContent))n.textContent='Live Local Offers';
  const originalStore=window.openMerchantStore;window.openMerchantStore=async function(category,...args){const result=originalStore.call(this,category,...args);storeOffers(category);return result;};
  adminPage=el('section',undefined,'po-page po-admin-page');adminPage.id='pureOffersAdminPage';adminPage.style.display='none';const adminHeader=el('header',undefined,'po-page-header');adminHeader.append(btn('← Profile',()=>{if(busy){status.textContent='Please wait for the upload to finish.';return;}adminPage.style.display='none';window.openProfile();window.SwiftNavigation?.refresh();}),el('div','ADMINISTRATOR','po-eyebrow'),el('h1','Offers by Admin'),el('p','Choose Store or General. Create and publish offers.'));
  form=el('form',undefined,'po-editor');form.innerHTML='<div class="po-form-fields"><label>Offer for<select name="destination"><option value="store">Store</option><option value="general">General</option></select></label><label data-po-destination-target><span data-po-destination-label>Store</span><select name="category" required></select></label><label class="po-publish po-promo-toggle"><input name="swiftPromo" type="checkbox"> Feature as a SwiftShop promo banner</label><small>SwiftShop manages this bundle and its prices. Choose the partner store, describe everything included, upload wide artwork and enable Order options below. One priced option can represent the whole combo.</small><label>Offer title<input name="title" required maxlength="120" placeholder="Two frappés. One sweet deal."></label><label>Details (optional)<textarea name="description" rows="3" maxlength="1000" placeholder="What’s included? Any conditions customers should know?"></textarea></label><fieldset class="po-category-picker"><legend>Live Offers tabs</legend><div data-po-category-picker></div><small>Choose where this offer appears.</small></fieldset><label>Add tags<input name="newTag" maxlength="500" placeholder="Buy 1 get 1, Great value, Drinks"></label><button type="button" data-po-tag>Add tags +</button><div class="po-tags" data-po-tags></div><label>Offer images<input name="images" type="file" accept="image/jpeg,image/png,image/webp" multiple><small>Select multiple images to create an offer card for each one.</small></label><label>End time (optional)<input name="ends" type="datetime-local"><small>Uses your device’s local time. Leave blank until you unpublish.</small></label><label class="po-publish"><input name="published" type="checkbox" checked> Publish live</label><div class="po-form-actions"><button type="submit" data-po-save>Publish offer</button><button type="button" data-po-new>New offer</button></div></div><aside data-po-preview class="po-preview"><span>Your offer image appears here</span></aside>';
  const picker=form.querySelector('[data-po-category-picker]');for(const name of offerCategories){const label=el('label');const input=el('input');input.type='checkbox';input.dataset.offerCategory=name;input.onchange=()=>{tags=tags.filter(t=>t!==name);if(input.checked)tags.push(name);paintTags();};label.append(input,el('span',name));picker.append(label);}
  window.SwiftOfferOrdering.mount(form);window.SwiftOfferAdminTools.mount(form,{client:admin,tabs:()=>offerCategories,storeName,added:async name=>{await refreshOfferTabs();tags=[...new Set([...tags,name])];paintTags();}});status=el('p',undefined,'po-admin-status');status.setAttribute('role','status');status.setAttribute('aria-live','polite');manageList=el('div',undefined,'po-grid');adminPage.append(adminHeader,form,status,el('h2','Offers for this destination'),manageList);document.body.append(adminPage);
  form.querySelector('[data-po-tag]').onclick=addTags;form.elements.newTag.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();addTags();}};form.querySelector('[data-po-new]').onclick=()=>{if(!busy)reset();};form.elements.category.onchange=()=>{reset();loadAdmin();};form.elements.destination.onchange=()=>{if(busy)return;populateDestinations();reset();loadAdmin();};
  form.elements.images.onchange=()=>{const file=form.elements.images.files[0];if(!file)return;const src=URL.createObjectURL(file),host=form.querySelector('[data-po-preview]'),img=el('img');img.src=src;img.alt='Selected offer preview';img.onload=img.onerror=()=>URL.revokeObjectURL(src);host.replaceChildren(img);};
  form.onsubmit=async e=>{e.preventDefault();if(busy)return;if(!admin()){status.textContent='Admin session ended. Sign in again.';return;}if(!addTags())return;let orderConfig;try{orderConfig=window.SwiftOfferOrdering.read();}catch(err){status.textContent=err.message;return;}const files=[...form.elements.images.files];if(!image&&!files.length){status.textContent='Choose an offer image first.';return;}if(editing&&files.length>1){status.textContent='Choose one replacement image when editing, or use New offer to upload several.';return;}const ends=form.elements.ends.value?new Date(form.elements.ends.value).toISOString():null;if(ends&&Date.parse(ends)<=Date.now()){status.textContent='Choose a future end time.';return;}if(!form.elements.category.value){status.textContent='Choose a store or general category.';return;}const general=form.elements.destination.value==='general',pickup=window.SwiftOfferAdminTools.read();if(form.elements.swiftPromo.checked&&(general||!orderConfig.enabled||!orderConfig.options?.length)){status.textContent='SwiftShop promo banners need a partner store and at least one priced bundle option with ordering enabled.';return;}if(general&&!tags.some(t=>offerCategories.includes(t))){status.textContent='Choose a Live Offers tab, such as Asian or Wings.';return;}if(general&&orderConfig.enabled&&(!pickup.pickup_name||pickup.pickup_lat===null)){status.textContent='Add a pickup name and map pin before enabling orders.';return;}const payload={swift_promo:form.elements.swiftPromo.checked,is_general:general,...pickup,order_config:orderConfig,category:form.elements.category.value,title:form.elements.title.value.trim(),description:form.elements.description.value.trim(),tags:[...tags],published:form.elements.published.checked,starts_at:new Date().toISOString(),ends_at:ends,updated_at:new Date().toISOString()};if(!payload.title){status.textContent='Add an offer title.';return;}setBusy(true);let saved=0;try{for(const file of files.length?files:[null]){status.textContent='Saving offer '+(saved+1)+' of '+Math.max(1,files.length)+'…';const url=file?await upload(file):image;let q=editing?admin().from('swift_store_offers').update({...payload,image_url:url}).eq('id',editing):admin().from('swift_store_offers').insert({...payload,image_url:url});const {error}=await q;if(error)throw error;saved++;if(file)form.elements.images.value='';}reset();await loadAdmin();status.textContent=saved+' offer'+(saved===1?'':'s')+' saved'+(payload.published?' and live.':' as drafts.');}catch(e){if(saved){reset();await loadAdmin();}status.textContent=(saved?saved+' saved. Remaining images were not saved. ':'')+e.message;}finally{setBusy(false);}};
  const profile=document.querySelector('.profile-services-grid');profile?.append(btn('Offers by Admin',showAdmin,'panel-item po-admin-entry'));
  const login=window.SwiftAdmin?.login;if(login)window.SwiftAdmin.login=async function(...args){await login.apply(this,args);if(pendingAdmin&&admin())await showAdmin();};
  const logout=window.handleLogout;if(logout)window.handleLogout=async function(...args){pendingAdmin=false;adminPage.style.display='none';return logout.apply(this,args);};
  setInterval(()=>{if(!document.hidden&&feed.style.display!=='none')loadFeed();},60000);
 });
})();

