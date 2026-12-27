const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
async function setup(){
 const dom=new JSDOM('<body><main id="appScreen"><div id="surface"></div><button id="button">Buy</button><input id="input"><div class="gm-style" id="map"></div><div id="carousel" style="overflow-x:auto"><span id="slide"></span></div></main></body>',{url:'https://swiftshopow.com'}),w=dom.window;
 await new Promise(r=>setImmediate(r));
 let reloads=0;const timers=new Map();let seq=0;
 const window={innerWidth:390,scrollY:0,addEventListener:w.addEventListener.bind(w)},navigator={onLine:true};
 const context={window,navigator,document:w.document,getComputedStyle:w.getComputedStyle.bind(w),Set,Math,setTimeout:fn=>{timers.set(++seq,fn);return seq;},clearTimeout:id=>timers.delete(id),location:{reload(){reloads++;}}};
 vm.runInNewContext(fs.readFileSync(__dirname+'/pull-refresh.js','utf8'),context);
 function fire(type,x,y,target='surface',count=1){
  const event=new w.Event(type,{bubbles:true,cancelable:true}),touch={identifier:1,clientX:x,clientY:y};
  Object.defineProperties(event,{touches:{value:type==='touchend'?[]:Array(count).fill(touch)},changedTouches:{value:[touch]}});
  w.document.getElementById(target).dispatchEvent(event);return event;
 }
 const swipe=(target='surface',x=160,y=100,endX=x,endY=210)=>{fire('touchstart',x,y,target);const moved=fire('touchmove',endX,endY,target);fire('touchend',endX,endY,target);return moved;};
 const flush=()=>{const list=[...timers.values()];timers.clear();for(const fn of list)fn();};
 return{w,dom,window,navigator,fire,swipe,flush,reloads:()=>reloads};
}
(async()=>{
 let f=await setup();
 f.w.localStorage.setItem('swiftshop.cart-draft.v1:customer','saved-cart');
 f.swipe('surface',160,100,160,145);f.flush();assert.equal(f.reloads(),0,'short drag must not reload');
 f.swipe('surface',160,100,280,120);f.flush();assert.equal(f.reloads(),0,'horizontal swipe must not reload');
 f.swipe('surface',12,100,12,230);f.flush();assert.equal(f.reloads(),0,'OS/back edge must retain its gesture');
 for(const target of ['map','button','input']){f.swipe(target);f.flush();}
 const carousel=f.w.document.getElementById('carousel');Object.defineProperties(carousel,{scrollWidth:{value:600},clientWidth:{value:200}});f.swipe('slide');f.flush();
 assert.equal(f.reloads(),0,'maps, controls and carousels must not reload');
 f.w.document.getElementById('appScreen').scrollTop=30;f.swipe();f.flush();assert.equal(f.reloads(),0,'ordinary scrolling must remain normal');f.w.document.getElementById('appScreen').scrollTop=0;
 f.window.swiftOrderSending=true;f.swipe();f.flush();assert.equal(f.reloads(),0,'pending checkout must be protected');f.window.swiftOrderSending=false;
 const dialog=f.w.document.createElement('dialog');dialog.open=true;f.w.document.body.append(dialog);f.swipe();f.flush();assert.equal(f.reloads(),0,'sheets must keep their own gestures');dialog.remove();
 f.fire('touchstart',160,100);f.fire('touchmove',160,230);f.fire('touchcancel',160,230);f.fire('touchend',160,230);f.flush();assert.equal(f.reloads(),0);
 f.fire('touchstart',160,100);f.fire('touchmove',160,230,'surface',2);f.fire('touchend',160,230);f.flush();assert.equal(f.reloads(),0);
 f.w.document.documentElement.classList.add('swift-search-page');assert.equal(f.swipe().defaultPrevented,false,'search gestures must not start pull refresh');f.flush();assert.equal(f.reloads(),0);f.w.document.documentElement.classList.remove('swift-search-page');
 assert.equal(f.swipe().defaultPrevented,true);assert.match(f.w.document.getElementById('swiftPullRefresh').textContent,/Refreshing/);f.flush();assert.equal(f.reloads(),1);
 f.swipe();f.flush();assert.equal(f.reloads(),1,'reload must be single-shot');assert.equal(f.w.localStorage.getItem('swiftshop.cart-draft.v1:customer'),'saved-cart');f.w.close();
 f=await setup();f.navigator.onLine=false;f.swipe();assert.match(f.w.document.getElementById('swiftPullRefresh').textContent,/offline/);f.flush();assert.equal(f.reloads(),0);f.w.close();
 f=await setup();f.w.document.getElementById('appScreen').id='orderBox';f.w.document.querySelector('main').classList.add('shop-active-page');f.swipe();f.flush();assert.equal(f.reloads(),0,'checkout pages must not support refresh');f.w.close();
 console.log('PASS pull refresh: intentional top-edge drag, single reload, saved cart, map/carousel/form/checkout exclusions, cancelled gestures and offline recovery');
})().catch(e=>{console.error(e);process.exitCode=1;});
