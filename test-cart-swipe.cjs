const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
(async()=>{
 const dom=new JSDOM('<div id="cartPanelItems"><div class="customer-cart-item" data-cart-name="meal"><div class="customer-cart-item-copy"><strong>Meal</strong></div><div class="customer-cart-item-actions"><button id="minus">−</button></div></div></div>',{url:'https://swiftshopow.com',runScripts:'outside-only'}),w=dom.window;
 await new Promise(r=>setImmediate(r));let calls=0;w.removeCartItem=()=>{calls++;return true;};w.localStorage.setItem('userPhone','A');w.eval(fs.readFileSync(__dirname+'/cart-swipe.js','utf8'));
 const row=w.document.querySelector('.customer-cart-item'),copy=row.querySelector('strong'),remove=row.querySelector('.cs-remove');
 function fire(type,x,y,target=copy,count=1){const e=new w.Event(type,{bubbles:true,cancelable:true});Object.defineProperty(e,'touches',{value:type==='touchend'?[]:Array(count).fill({clientX:x,clientY:y})});target.dispatchEvent(e);return e;}
 function swipe(x,y,target=copy){fire('touchstart',180,100,target);const e=fire('touchmove',x,y,target);fire('touchend',x,y,target);return e;}
 swipe(175,180);assert.equal(remove.hidden,true,'vertical scrolling is preserved');
 swipe(155,100);assert.equal(remove.hidden,true,'short drags do nothing');
 const moved=swipe(90,100);assert.equal(moved.defaultPrevented,true);assert.equal(remove.hidden,false);assert.equal(calls,0,'swiping never commits deletion');
 remove.click();assert.equal(calls,1);assert.match(w.document.querySelector('[role=status]').textContent,/Meal removed/);
 w.swiftOrderSending=true;swipe(90,100);assert.equal(remove.hidden,true);remove.click();assert.equal(calls,1,'checkout protects cart');w.swiftOrderSending=false;
 swipe(90,100,w.document.getElementById('minus'));assert.equal(remove.hidden,true,'quantity buttons retain their gesture');
 fire('touchstart',180,100);fire('touchmove',90,100);fire('touchcancel',90,100);fire('touchend',90,100);assert.equal(remove.hidden,true);
 row.dispatchEvent(new w.KeyboardEvent('keydown',{key:'Enter',bubbles:true,cancelable:true}));assert.equal(remove.hidden,false,'keyboard can reveal action');
 w.localStorage.setItem('userPhone','B');remove.click();assert.equal(calls,1,'stale account row cannot change another cart');
 dom.window.close();
 const html=fs.readFileSync(__dirname+'/index.html','utf8'),source=html.slice(html.indexOf('  function removeCartItem('),html.indexOf('  function update() {'));
 const c={cart:{meal:{p:9,q:3},drink:{p:2,q:2}},total:31,window:{},buzz(){},update(){},updateCartBubble(){},renderCartPanel(){},Object,Number};vm.createContext(c);vm.runInContext(source,c);
 assert.equal(c.removeCartItem('meal'),true);assert.equal(c.total,4);assert.equal(c.cart.drink.q,2);assert.equal(c.removeCartItem('unknown'),false);c.window.swiftOrderSending=true;assert.equal(c.removeCartItem('drink'),false);
 console.log('PASS cart swipe: scroll/cancel/control safety, explicit removal, keyboard, checkout and account isolation, whole-line totals');
})().catch(e=>{console.error(e);process.exitCode=1;});
