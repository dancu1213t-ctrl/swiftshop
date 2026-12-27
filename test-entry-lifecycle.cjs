const assert=require('node:assert/strict'),fs=require('node:fs'),path=require('node:path');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
const flush=()=>new Promise(r=>setImmediate(r));
async function setup({storageFails=false,savedZone="orange-walk",cachedStatus=null}={}){
 const dom=new JSDOM('<html class="swift-design"><body><main id="appScreen"><div class="header"></div><button>Shop</button></main><dialog id="cart"></dialog></body></html>',{url:'https://swiftshopow.com/',runScripts:'outside-only',pretendToBeVisual:true});
 const w=dom.window;await flush();const calls=[],timers=new Map(),intervals=[],stack=[];let next=0;
 w.setTimeout=(fn,ms)=>{timers.set(++next,{fn,ms});return next;};w.clearTimeout=id=>timers.delete(id);w.setInterval=fn=>intervals.push(fn);
 w.HTMLDialogElement.prototype.showModal=function(){this.open=true;stack.push(this.id);};
 w.HTMLDialogElement.prototype.close=function(){this.open=false;const i=stack.indexOf(this.id);if(i>=0)stack.splice(i,1);this.dispatchEvent(new w.Event('close'));};
 w.localStorage.setItem('swift-service-zone',savedZone);if(cachedStatus)w.localStorage.setItem('swiftshop.public-hours.v1:'+savedZone,JSON.stringify(cachedStatus));
 w.SwiftRegions={zone:savedZone,zones:[{id:'orange-walk',name:'Orange Walk'},{id:'belize-city',name:'Belize City'}]};
 if(storageFails){delete w.SwiftRegions;Object.defineProperty(w,'localStorage',{get(){throw new Error('Storage denied');}});}
 w.customerDataClient={rpc(name,args){assert.equal(name,'swift_app_status');const c={zone:args.p_zone};calls.push(c);return{abortSignal(signal){c.signal=signal;return new Promise((resolve,reject)=>{c.resolve=data=>resolve({data,error:null});c.fail=()=>reject(new Error('Offline'));});}};}};
 for(const file of ['app-entry.js','app-availability.js'])w.eval(fs.readFileSync(path.join(__dirname,file),'utf8'));
 await flush();return {w,dom,calls,timers,intervals,stack,close:()=>dom.window.close(),get entry(){return w.document.getElementById('swiftAppEntry');},get closed(){return w.document.getElementById('swiftClosedScreen');}};
}
(async()=>{
 let f=await setup();assert.equal(f.calls.length,1);assert.equal(f.entry.open,true);assert.equal(f.w.SwiftAppEntry.phase,'checking');
 const pending=f.w.SwiftAvailability.refresh();assert.equal(f.calls.length,1,'concurrent checks are coalesced');
 f.calls[0].resolve({is_open:true,zone_id:'orange-walk'});await pending;await flush();
 assert.equal(f.entry.open,false);assert.equal(f.closed.open,false);assert.equal(f.w.document.documentElement.classList.contains('swift-entry-loading'),false);f.close();

 f=await setup();f.calls[0].resolve({is_open:false,message:'Closed <safe>',zone_id:'orange-walk'});await flush();
 assert.equal(f.closed.open,true);assert.equal(f.entry.open,false);assert.equal(f.closed.querySelector('[data-message]').textContent,'Closed <safe>');assert.equal(f.closed.querySelector('[data-message]').children.length,0);
 assert.equal(f.closed.dispatchEvent(new f.w.Event('cancel',{cancelable:true})),false,'closed mode cannot be dismissed');
 Object.defineProperty(f.w.document,'hidden',{value:true,configurable:true});f.w.document.dispatchEvent(new f.w.Event('visibilitychange'));
 assert.equal(f.entry.open,true);assert.equal(f.stack.at(-1),'swiftAppEntry','resume cover is above old top-layer dialogs');
 Object.defineProperty(f.w.document,'hidden',{value:false,configurable:true});f.w.document.dispatchEvent(new f.w.Event('visibilitychange'));
 assert.equal(f.w.SwiftAppEntry.phase,'checking');f.calls.at(-1).resolve({is_open:true,zone_id:'orange-walk'});await flush();
 assert.equal(f.closed.open,false,'old closure is removed after a fresh open response');assert.equal(f.entry.open,false);f.close();

 f=await setup();const old=f.calls[0];f.w.SwiftRegions.zone='belize-city';f.w.dispatchEvent(new f.w.Event('swift-region-change'));
 assert.equal(f.calls.length,2);assert.equal(old.signal.aborted,true);old.resolve({is_open:false,message:'Old zone'});await flush();assert.equal(f.closed.open,false,'stale zone response cannot show closure');
 f.calls[1].resolve({is_open:true,zone_id:'belize-city'});await flush();assert.equal(f.w.SwiftAppEntry.phase,'open');f.close();

 for(const invalid of [null,{}, {is_open:'false'}, {is_open:true,zone_id:'wrong-zone'}]){
  f=await setup();f.calls[0].resolve(invalid);await flush();assert.equal(f.closed.open,false,'missing/invalid data must never mean closed');assert.equal(f.w.SwiftAppEntry.phase,'unavailable');assert.equal(f.entry.querySelector('button').hidden,false);
  f.entry.querySelector('button').click();assert.equal(f.calls.length,2);f.calls[1].resolve({is_open:true});await flush();assert.equal(f.w.SwiftAppEntry.phase,'open');f.close();
 }
 f=await setup();f.calls[0].fail();await flush();assert.equal(f.w.SwiftAppEntry.phase,'unavailable');assert.equal(f.entry.open,true);for(const poll of f.intervals)poll();assert.equal(f.calls.length,1,'background polling must not replace the visible retry action with another spinner');f.close();
 f=await setup();const deadline=[...f.timers.values()].find(t=>t.ms===12000);deadline.fn();assert.equal(f.w.SwiftAppEntry.phase,'unavailable','stalled check gets a bounded retry surface');f.close();
 f=await setup({storageFails:true});assert.equal(f.calls[0].zone,'orange-walk');f.calls[0].resolve({is_open:true});await flush();assert.equal(f.w.SwiftAppEntry.phase,'open');f.close();

 f=await setup();f.calls[0].resolve({is_open:true});await flush();const cart=f.w.document.getElementById('cart');cart.showModal();
 f.w.dispatchEvent(new f.w.CustomEvent('swift-app-state',{detail:{isActive:false}}));assert.equal(f.stack.at(-1),'swiftAppEntry');
 f.w.dispatchEvent(new f.w.CustomEvent('swift-app-state',{detail:{isActive:true}}));f.calls.at(-1).resolve({is_open:true});await flush();assert.equal(cart.open,true,'resuming preserves an existing cart overlay');assert.equal(f.entry.open,false);f.close();
 f=await setup();f.calls[0].resolve({is_open:true,zone_id:'orange-walk'});await flush();
 f.w.SwiftRegions.zone='corozal';f.w.dispatchEvent(new f.w.Event('swift-region-change'));
 assert.equal(f.entry.open,false,'district switch keeps browsing interactive while hours load');assert.equal(f.w.SwiftAppEntry.phase,'open');
 f.calls.at(-1).fail();await flush();assert.equal(f.entry.open,false,'failed district check must not trap scrolling behind the startup dialog');
 const retry=f.w.document.querySelector('.area-status button');assert.equal(retry.hidden,false);retry.click();f.calls.at(-1).resolve({is_open:false,zone_id:'corozal',message:'Closed for today'});await flush();assert.equal(f.closed.open,true,'authoritative closure still blocks orders');f.close();
 for(const savedZone of ['orange-walk','corozal']){
  f=await setup({savedZone,cachedStatus:{zone:savedZone,is_open:true,at:Date.now()}});
  assert.equal(f.entry.open,false,'recent saved-area reopen must not wait behind the startup dialog');assert.equal(f.calls[0].zone,savedZone);assert.equal(f.w.document.querySelector('.area-status').hidden,false);
  f.calls[0].fail();await flush();assert.equal(f.entry.open,false,'saved-area browsing survives a failed hours recheck');f.close();
 }
 f=await setup({savedZone:'corozal',cachedStatus:{zone:'orange-walk',is_open:true,at:Date.now()}});assert.equal(f.entry.open,true,'another district cache is never trusted');f.close();
 f=await setup({savedZone:'corozal',cachedStatus:{zone:'corozal',is_open:true,at:Date.now()-600000}});assert.equal(f.entry.open,true,'expired hours must be checked fresh');f.close();
 f=await setup();f.calls[0].resolve({is_open:true});await flush();
 Object.defineProperty(f.w.document,'hidden',{value:true,configurable:true});f.w.document.dispatchEvent(new f.w.Event('visibilitychange'));f.w.dispatchEvent(new f.w.CustomEvent('swift-app-state',{detail:{isActive:false}}));
 Object.defineProperty(f.w.document,'hidden',{value:false,configurable:true});f.w.document.dispatchEvent(new f.w.Event('visibilitychange'));f.w.dispatchEvent(new f.w.CustomEvent('swift-app-state',{detail:{isActive:true}}));
 assert.equal(f.calls.length,2,'duplicate WebKit/native foreground signals share one check');assert.equal(f.calls[1].signal.aborted,false);f.calls[1].resolve({is_open:true});await flush();assert.equal(f.entry.open,false);f.close();
 const css=fs.readFileSync(path.join(__dirname,'app-entry.css'),'utf8');assert.match(css,/dialog:not\(\[open\]\)/);
 const html=fs.readFileSync(path.join(__dirname,'index.html'),'utf8');assert.ok(html.indexOf('app-entry.js')<html.indexOf('<body'));assert.ok(!html.includes("classList.remove('swift-entry-loading')"),'DOMContentLoaded cannot prematurely reveal shopping UI');
 console.log('PASS startup/open/closed, foreground revalidation, top-layer ordering, cart preservation, stale-zone races, malformed responses, retry, timeout and blocked storage');
})().catch(error=>{console.error(error);process.exitCode=1;});
