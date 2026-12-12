const fs=require('node:fs'),assert=require('node:assert/strict'),{JSDOM}=require('../district-onboarding/qa-deps/node_modules/jsdom');
(async()=>{
 const w=new JSDOM('<body><section class="shop-active-page"><div id="surface"></div><button id="control">Pay</button><div class="gm-style" id="map"></div><div id="carousel" style="overflow-x:auto"><span id="slide"></span></div></section></body>',{runScripts:'outside-only',url:'https://swiftshopow.com'}).window;
 await new Promise(r=>setImmediate(r));w.innerWidth=390;let backs=0;w.SwiftNavigation={back(){backs++;return true}};
 w.eval(fs.readFileSync(__dirname+'/customer-usability.js','utf8'));w.document.dispatchEvent(new w.Event('DOMContentLoaded'));
 const fire=(type,x,y,target='surface',count=1)=>{const e=new w.Event(type,{bubbles:true,cancelable:true}),touch={identifier:1,clientX:x,clientY:y};Object.defineProperties(e,{touches:{value:type==='touchend'?[]:Array(count).fill(touch)},changedTouches:{value:[touch]}});w.document.getElementById(target).dispatchEvent(e);return e;};
 function swipe(target='surface',x=12,end=125,y=100,endY=104){fire('touchstart',x,y,target);const move=fire('touchmove',end,endY,target);fire('touchend',end,endY,target);return move;}
 assert.equal(swipe().defaultPrevented,true);assert.equal(backs,1,'edge swipe should go back once');
 swipe('surface',80);swipe('surface',12,25);swipe('surface',12,30,100,190);swipe('control');swipe('map');assert.equal(backs,1,'ordinary scroll, short drag, controls and maps must not go back');
 const carousel=w.document.getElementById('carousel');Object.defineProperties(carousel,{scrollWidth:{value:500},clientWidth:{value:200}});swipe('slide');assert.equal(backs,1,'carousel must retain its own gesture');
 fire('touchstart',12,100);fire('touchmove',125,104);fire('touchcancel',125,104);fire('touchend',125,104);assert.equal(backs,1,'cancelled OS gesture must not navigate');
 fire('touchstart',12,100);fire('touchmove',125,104,'surface',2);fire('touchend',125,104);assert.equal(backs,1,'multi-touch must cancel');
 w.swiftOrderSending=true;swipe();assert.equal(backs,1,'pending checkout must remain open');w.swiftOrderSending=false;
 fire('touchstart',12,100);fire('touchmove',125,104);w.document.querySelector('section').classList.remove('shop-active-page');fire('touchend',125,104);assert.equal(backs,1,'changed screens must cancel');
 w.close();console.log('PASS: swipe-back, map/form/carousel exclusions, vertical scroll, cancellation, multi-touch and checkout protection.');
})().catch(e=>{console.error(e);process.exitCode=1});

