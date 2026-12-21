const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const html=fs.readFileSync(__dirname+'/index.html','utf8'),source=html.slice(html.indexOf('  async function order() {'),html.indexOf('  function doneOrder() {'));
function fixture(){
 let resolve,reject,calls=0;const pending=new Promise((yes,no)=>{resolve=yes;reject=no;});
 const status={textContent:''},button={disabled:false,setAttribute(){},removeAttribute(){}};
 const c={console:{warn(){}},Math,Number,Object,Set,JSON,encodeURIComponent,Event:class{},CustomEvent:class{},
  localStorage:{getItem:key=>({userName:'Test',userPhone:'6080000'}[key]||null),removeItem(){}},
  cart:{meal:{q:1,p:23,cat:'Food'}},total:23,PLATFORM_FEE:0,
  document:{getElementById:id=>id==='paymentMethod'?{value:'SwiftPay'}:id==='orderSubmitStatus'?status:null,querySelector:()=>button},
  alert(){throw Error('Unexpected validation alert');},getCartDeliveryFee:()=>4.5,storePickupCoordinates:()=>null,
  update(){},updateCartBubble(){},renderCartPanel(){},dispatchEvent(){}};
 c.window=c;c.lastCartCoords='18.08,-88.56';c.SwiftCustomerAuth={require:async()=>true};c.readGiftOrder=c.readGroupOrder=()=>null;
 c.SwiftPay={availableCents:1225,refresh:async()=>{throw Error('Network unavailable');}};
 c.SwiftLive={submit(){calls++;return pending;}};
 vm.createContext(c);vm.runInContext(source,c);return{c,status,button,resolve,reject,calls:()=>calls};
}
(async()=>{
 let f=fixture();const first=f.c.order();await new Promise(r=>setImmediate(r));
 assert.equal(f.button.disabled,true);await f.c.order();assert.equal(f.calls(),1,'repeated checkout must not submit twice');
 f.reject(Error('Request timed out'));assert.equal(await first,null);
 assert.equal(f.c.cart.meal.q,1);assert.equal(f.button.disabled,false);assert.equal(f.c.swiftOrderSending,false);
 assert.match(f.status.textContent,/could not confirm/);assert.match(f.status.textContent,/same order/);
 f=fixture();const insufficient=f.c.order();await new Promise(r=>setImmediate(r));f.reject(Error('Insufficient SwiftPay funds'));
 assert.equal(await insufficient,null,'secondary wallet-refresh failure must not escape checkout');
 assert.equal(f.c.cart.meal.q,1);assert.match(f.status.textContent,/could not be refreshed/);assert.ok(!f.status.textContent.includes('12.25'),'stale balance must not be labelled current');
 f=fixture();f.c.renderCartPanel=()=>{throw Error('UI redraw failed');};const success=f.c.order();await new Promise(r=>setImmediate(r));f.resolve('confirmed-order');
 assert.equal(await success,'confirmed-order');assert.equal(Object.keys(f.c.cart).length,0,'confirmed order must not become a repeatable cart when UI redraw fails');assert.equal(f.button.disabled,false);
 console.log('PASS checkout resilience: double-submit, ambiguous network result, wallet-refresh failure, cart retention and confirmed-order UI failure');
})().catch(e=>{console.error(e);process.exitCode=1;});
