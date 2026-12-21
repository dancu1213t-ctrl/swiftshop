const fs=require('node:fs'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
(async()=>{
 const w=new JSDOM('<body><section id="merchantStorePage" style="display:block"><div class="store-hero"><div class="store-avatar" aria-label="Previous store"><img src="https://example.com/old.png"></div></div><div class="store-details"></div><section id="storePublicDetails"></section><div class="store-search-row"></div></section></body>',{url:'https://swiftshopow.com',runScripts:'outside-only'}).window;
 await new Promise(r=>setImmediate(r));
 const page=w.document.getElementById('merchantStorePage'),pending=new Map(),maps=[],overlays=[],cleared=[];
 let version=0;
 const rows=new w.Map([['A',{category:'A',name:'Alpha',logo:'https://example.com/alpha.png',latitude:18.1,longitude:-88.1}],['B',{category:'B',name:'Beta',logo:'https://example.com/beta.png',latitude:18.2,longitude:-88.2}],['C',{category:'C',name:'No pin',latitude:null,longitude:null}]]);
 w.SwiftStoreInfo={rows};
 w.requestAnimationFrame=fn=>{fn();return 1;};
 w.openMerchantStore=async category=>{
  const ticket=++version;
  await new Promise(resolve=>pending.set(category,resolve));
  if(ticket!==version)return;
  page.style.display='block';page.dataset.storeCategory=category;
  const row=rows.get(category);page.querySelector('.store-hero').innerHTML='<div class="store-avatar"></div>';
  const avatar=page.querySelector('.store-avatar');avatar.setAttribute('aria-label',row.name);
  if(row.logo){const img=w.document.createElement('img');img.src=row.logo;avatar.append(img);}
 };
 w.closeMerchantStore=()=>{version++;page.style.display='none';delete page.dataset.storeCategory;};
 const floatPane=w.document.createElement('div');w.document.body.append(floatPane);
 class MapView{constructor(host,options){this.host=host;this.options=options;maps.push(this);}}
 class Overlay{setMap(map){this.map=map;if(map){this.onAdd();this.draw();overlays.push(this);}else this.onRemove();}getPanes(){return{floatPane};}getProjection(){return{fromLatLngToDivPixel:()=>({x:10,y:10})};}}
 w.google={maps:{Map:MapView,OverlayView:Overlay,LatLng:class{constructor(point){Object.assign(this,point);}},event:{clearInstanceListeners:map=>cleared.push(map)}}};
 w.eval(fs.readFileSync(__dirname+'/storefront-layout.js','utf8'));w.document.dispatchEvent(new w.Event('DOMContentLoaded'));
 const first=w.openMerchantStore('A');
 assert.equal(page.querySelector('.store-section-nav'),null,'do not build location from the previous profile while opening is deferred');
 pending.get('A')();await first;
 page.querySelector('[data-view="location"]').click();
 assert.deepEqual(JSON.parse(JSON.stringify(maps[0].options.center)),{lat:18.1,lng:-88.1});
 assert.equal(overlays[0].node.getAttribute('aria-label'),'Alpha location');
 assert.equal(overlays[0].node.querySelector('img').src,rows.get('A').logo);
 const slow=w.openMerchantStore('A'),fast=w.openMerchantStore('B');pending.get('B')();await fast;
 page.querySelector('[data-view="location"]').click();
 assert.equal(page.querySelector('.store-location-panel').dataset.storeCategory,'B');
 assert.deepEqual(JSON.parse(JSON.stringify(maps.at(-1).options.center)),{lat:18.2,lng:-88.2});
 assert.equal(overlays.at(-1).node.getAttribute('aria-label'),'Beta location');
 assert.equal(overlays.at(-1).node.querySelector('img').src,rows.get('B').logo);
 pending.get('A')();await slow;
 assert.equal(page.querySelectorAll('.store-location-panel').length,1);
 assert.equal(page.querySelector('.store-location-panel').dataset.storeCategory,'B','late previous-store response must not replace current details');
 const noPin=w.openMerchantStore('C');pending.get('C')();await noPin;
 assert.match(page.querySelector('.store-location-panel').textContent,/not been added/);
 assert.equal(page.querySelector('.store-location-panel a'),null,'missing pin must not reuse a previous store location');
 const closed=w.openMerchantStore('A');w.closeMerchantStore();pending.get('A')();await closed;
 assert.equal(page.querySelector('.store-section-nav'),null,'closing while loading must invalidate later location setup');
 assert.ok(cleared.length>=2,'old maps must release listeners');
 w.close();console.log('PASS store identity/location: deferred loading, matching logo/name/pin, out-of-order responses, missing pin and closing during loading');
})().catch(e=>{console.error(e);process.exitCode=1;});
