const fs=require('fs'),assert=require('node:assert/strict'),{JSDOM}=require(process.env.SWIFT_JSDOM||'../district-onboarding/qa-deps/node_modules/jsdom');
(async()=>{const w=new JSDOM('<section id="shopStoreDirectory"><article class="store-directory-card" data-store-category="Cafe"><strong>Cafe</strong></article></section><article class="product"><h3>Item</h3></article>',{url:'https://swiftshopow.com',runScripts:'outside-only',pretendToBeVisual:true}).window;
const start=new Date(Date.now()-60000).toISOString(),end=new Date(Date.now()+60000).toISOString();let rules=[
{category:'Cafe',target:'products',mode:'percent',value:3000,starts_at:start,ends_at:end,product_ids:['1']},
{category:'Cafe',target:'delivery',mode:'percent',value:2000,starts_at:start,ends_at:end},
{category:'Cafe',target:'offers',mode:'percent',value:1000,starts_at:start,ends_at:end,offer_ids:['o1']},
{category:'Other',target:'products',mode:'percent',value:9000,starts_at:start,ends_at:end,product_ids:['1']}];
w.customerDataClient={rpc:()=>({abortSignal:async()=>({data:rules})})};w.AbortSignal=AbortSignal;w.SwiftRegions={zone:'orange-walk'};w.SwiftProductCards=new WeakMap();
w.eval(fs.readFileSync(__dirname+'/discounts.js','utf8'));w.eval(fs.readFileSync(__dirname+'/product-labels.js','utf8'));await w.SwiftDiscounts.ready;await new Promise(r=>setTimeout(r,50));
const p={id:'1',category:'Cafe',price:10,tags:['New']},c=w.document.querySelector('.product');w.SwiftProductCards.set(c,p);w.SwiftProductLabels.render(c,p);
assert.deepEqual(Array.from(c.querySelectorAll('.swift-product-labels span'),n=>n.textContent),['30% off','20% off delivery','New']);
const other=w.SwiftProductLabels.values({...p,id:'2'});assert.ok(!other.includes('30% off'));assert.ok(other.includes('20% off delivery'));
assert.match(w.document.querySelector('.swift-store-offer-labels').textContent,/30% off selected items/);
const offer=w.document.createElement('article');w.SwiftProductLabels.render(offer,{category:'Cafe',offer_id:'o1',tags:['SwiftShop offer']});assert.match(offer.textContent,/10% off/);assert.match(offer.textContent,/SwiftShop offer/);
rules=[];await w.SwiftDiscounts.refresh(true);await new Promise(r=>setTimeout(r,50));assert.equal(c.querySelector('.swift-product-labels').textContent,'New');assert.equal(w.document.querySelector('.swift-store-offer-labels'),null);
const css=fs.readFileSync(__dirname+'/product-labels.css','utf8');assert.ok(css.includes('background:#be242a!important;color:#fff!important'));
w.close();console.log('PASS eligible item/delivery/SwiftOffer red labels, store summaries, untouched merchant labels, expiry removal and existing red palette');})().catch(e=>{console.error(e);process.exitCode=1});
