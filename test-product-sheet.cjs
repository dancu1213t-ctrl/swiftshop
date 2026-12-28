const fs=require('node:fs'),assert=require('node:assert/strict'),{JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
const flush=()=>new Promise(r=>setImmediate(r));
(async()=>{
 const w=new JSDOM('<body><button id="origin">Open product</button></body>',{url:'https://test.example',runScripts:'outside-only'}).window;
 w.CSS={escape:x=>x};w.matchMedia=()=>({matches:false});let finish,calls=0;
 const product={id:'qa',category:'Cafe',name:'Test item',price:10,active:'yes',image:'app-icon-192.png'};
 w.HTMLDialogElement.prototype.showModal=function(){this.open=true;};w.HTMLDialogElement.prototype.close=function(){this.open=false;this.dispatchEvent(new w.Event('close'));};
 w.supabaseClient={from:()=>({select(){return this;},eq(){return this;},maybeSingle(){return this;},abortSignal:async()=>({data:product})})};
 w.addCatalogItem=()=>{calls++;return new Promise((resolve,reject)=>{finish={resolve,reject};});};
 w.eval(fs.readFileSync(__dirname+'/product-details.js','utf8'));
 const open=async()=>{w.SwiftProductDetails.openProduct(product);await flush();};await open();
 const dialog=w.document.querySelector('dialog'),handle=dialog.querySelector('.spd-drag-handle');
 function pointer(type,x,y,target=handle){const e=new w.Event(type,{bubbles:true});Object.defineProperties(e,{pointerType:{value:'touch'},pointerId:{value:1},clientX:{value:x},clientY:{value:y}});target.dispatchEvent(e);}
 pointer('pointerdown',100,20);pointer('pointermove',110,150);pointer('pointerup',110,150);assert.equal(dialog.open,false,'downward handle drag dismisses');
 await open();let clock=0;w.performance.now=()=>clock;pointer('pointerdown',100,20);clock=300;pointer('pointerup',100,70);assert.equal(dialog.open,true,'slow short drag snaps back');clock=400;pointer('pointerdown',100,20);clock=440;pointer('pointerup',100,70);assert.equal(dialog.open,false,'short deliberate flick dismisses by velocity');
 await open();pointer('pointerdown',100,20);pointer('pointermove',240,24);pointer('pointerup',240,24);assert.equal(dialog.open,true,'horizontal movement does not dismiss');
 pointer('pointerdown',100,20);pointer('pointermove',100,180);pointer('pointercancel',100,180);pointer('pointerup',100,180);assert.equal(dialog.open,true,'cancelled gesture does not dismiss');
 pointer('pointerdown',100,20,dialog.querySelector('.spd-scroll'));pointer('pointerup',100,180,dialog.querySelector('.spd-scroll'));assert.equal(dialog.open,true,'content scrolling never starts dismissal');
 const add=dialog.querySelector('[data-add]');add.click();add.click();assert.equal(calls,1,'pending addition is single-submit');assert.equal(dialog.dataset.adding,'true');
 assert.equal(dialog.querySelector('[data-close]').disabled,true);assert.equal(dialog.querySelector('[data-cart]').disabled,true);
 assert.equal(dialog.dispatchEvent(new w.Event('cancel',{cancelable:true})),false,'Escape cannot dismiss an unfinished add');
 dialog.click();pointer('pointerdown',100,20);pointer('pointerup',100,180);assert.equal(dialog.open,true,'backdrop and swipe preserve pending work');
 finish.reject(new Error('Network interrupted'));await flush();assert.match(dialog.querySelector('[data-error]').textContent,/Network interrupted/);assert.equal(dialog.querySelector('[data-close]').disabled,false);
 add.click();assert.equal(calls,2);finish.resolve(true);await flush();assert.match(dialog.querySelector('[data-added]').textContent,/added to cart/);
 dialog.querySelector('[data-close]').click();assert.equal(dialog.open,false);w.close();
 console.log('PASS product sheet: handle-only dismiss, scroll/horizontal/cancel exclusions, pending-add protection, single-submit, visible failure and retry');
})().catch(e=>{console.error(e);process.exitCode=1;});
