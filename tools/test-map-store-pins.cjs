const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||path.resolve(__dirname,'../../district-onboarding/qa-deps/node_modules/jsdom'));
const read=n=>fs.readFileSync(path.resolve(__dirname,'..',n),'utf8'),wait=()=>new Promise(r=>setTimeout(r,25));
async function setup(){
 const dom=new JSDOM('<body><button id="opener">Map studio</button></body>',{url:'https://swiftshopow.com/admin.html',runScripts:'outside-only'}),w=dom.window,calls=[],markers=[];
 w.confirm=()=>true;w.structuredClone=x=>JSON.parse(JSON.stringify(x));w.HTMLDialogElement.prototype.showModal=function(){this.open=true;};w.HTMLDialogElement.prototype.close=function(){this.open=false;};
 w.requestAnimationFrame=f=>w.setTimeout(f,0);w.cancelAnimationFrame=w.clearTimeout.bind(w);
 const rows=[{category:'Brew',name:'Brew & Browse',zone_id:'orange-walk',status:'live',latitude:18.09146,longitude:-88.56123},{category:'Aroma',name:'Aroma',zone_id:'orange-walk',status:'live',latitude:18.082,longitude:-88.562}];
 let failed=false,revision=1,admin=true,signalCallback;
 const base={signals(){},stores(value){this.visible=value;},onStoreSelect(fn){signalCallback=fn;},refresh(){this.refreshed=true;}};
 class Map{constructor(div){this.div=div;this.listeners={};}getDiv(){return this.div;}addListener(name,fn){this.listeners[name]=fn;return{remove(){}};}moveCamera(value){this.camera=value;}}
 class Marker{constructor(value){Object.assign(this,value);this.listeners={};markers.push(this);}append(node){this.node=node;}addListener(name,fn){this.listeners[name]=fn;return{remove(){}};}}
 w.google={maps:{importLibrary:async name=>name==='maps'?{Map}:{AdvancedMarkerElement:Marker}}};
 w.SwiftMapHost={isAdmin:()=>admin,loadGoogleMaps:async()=>{}};
 w.SwiftMapLandmarks={imageURL:()=>null,invalidate(){this.invalidated=true;}};
 const point=p=>{const lat=typeof p?.lat==='function'?p.lat():p?.lat,lng=typeof p?.lng==='function'?p.lng():p?.lng;return Number.isFinite(lat)&&Number.isFinite(lng)&&Math.abs(lat)<=90&&Math.abs(lng)<=180?{lat,lng}:null;};
 w.SwiftSharedMap={kinds:{place:'Place',signal:'Traffic signal'},point,valid:()=>true,baseAttach:()=>base,renderer:()=>({set(){}}),icons:new w.Map(),refresh:async()=>{},loadIcons:async()=>{},
 async rpc(name,args){calls.push({name,args});if(name==='swift_map_features')return{features:[]};if(name==='swift_map_store_pins')return structuredClone(rows);
 if(name==='swift_map_store_pin_save'){if(!failed){failed=true;throw Error('Network interrupted');}const row=rows.find(r=>r.category===args.p_category);row.latitude=args.p_lat;row.longitude=args.p_lng;revision++;return{category:row.category,latitude:row.latitude,longitude:row.longitude};}throw Error(name);}};
 w.eval(read('admin-map-studio.js'));await w.SwiftMapStudio.open();return{dom,w,calls,markers,base,rows,setAdmin:v=>admin=v,clickBusiness:()=>signalCallback(['Brew'])};
}
(async()=>{
 const t=await setup(),w=t.w,$=id=>w.document.getElementById(id);
 assert.equal($('mapStudio').open,true);assert.equal(t.calls.filter(c=>c.name==='swift_map_store_pins').length,0,'store list loads only in pickup mode');
 t.clickBusiness();await wait();assert.equal($('msStorePanel').hidden,false);assert.equal($('msForm').hidden,true);assert.equal(t.base.visible,false,'old business markers hidden during edit');assert.equal($('msStoreName').textContent,'Brew & Browse');
 let pin=t.markers.findLast(m=>m.map&&m.gmpDraggable);assert.ok(pin);pin.position={lat:18.092,lng:-88.563};pin.listeners.dragend({latLng:pin.position});
 assert.equal($('msStoreLat').value,'18.092');assert.equal(t.calls.filter(c=>c.name==='swift_map_store_pin_save').length,0,'drag is preview only');
 $('msStoreSave').click();await wait();assert.match($('msStoreStatus').textContent,/draft is still here/);assert.equal($('msStoreSave').disabled,false);
 $('msStoreSave').click();await wait();const saves=t.calls.filter(c=>c.name==='swift_map_store_pin_save');assert.equal(saves.length,2);assert.equal(saves[0].args.p_request,saves[1].args.p_request,'retry reuses idempotency key');
 assert.deepEqual(JSON.parse(JSON.stringify(saves[1].args)),{p_category:'Brew',p_lat:18.092,p_lng:-88.563,p_expected_lat:18.09146,p_expected_lng:-88.56123,p_request:saves[1].args.p_request});
 assert.equal($('msStoreSave').disabled,true);assert.ok(t.base.refreshed);assert.ok(w.SwiftMapLandmarks.invalidated);
 $('msStoreLng').value='-88.564';$('msStoreLng').dispatchEvent(new w.Event('input'));w.confirm=()=>false;
 $('msSignsMode').click();await wait();assert.equal($('msStorePanel').hidden,false,'unsaved pin is protected');w.SwiftMapStudio.close();assert.equal($('mapStudio').open,true);
 w.confirm=()=>true;$('msStoreReset').click();assert.equal($('msStoreLng').value,'-88.563','Reset restores last confirmed save');
 $('msStoreSelect').value='Aroma';$('msStoreSelect').dispatchEvent(new w.Event('change'));assert.equal($('msStoreName').textContent,'Aroma');
 $('msSignsMode').click();await wait();assert.equal($('msForm').hidden,false);assert.equal(t.base.visible,true);assert.ok(t.markers.every(m=>!m.map));
 w.SwiftMapStudio.close();await w.SwiftMapStudio.open();assert.equal($('msStorePanel').hidden,true,'reopen starts clean');
 t.setAdmin(false);w.dispatchEvent(new w.Event('swift-workspace-page'));assert.equal($('mapStudio').open,false);await w.SwiftMapStudio.open();assert.equal($('mapStudio').open,false,'nonadmin cannot open');
 t.dom.window.close();console.log('PASS store pins: business click, drag preview, explicit save, retry, field scope, shared refresh, discard protection, reset, store switch, reopen and access');
})().catch(e=>{console.error(e);process.exit(1);});
