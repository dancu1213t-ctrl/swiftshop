const fs=require('fs'),assert=require('node:assert/strict'),vm=require('vm');const {JSDOM}=require(process.env.SWIFT_JSDOM||'jsdom');
const fixture='<div id="appScreen"><div class="header"><button class="sd-header-balance">SwiftPay</button><button class="sd-header-group">Group Order</button></div></div><input type="checkbox" id="giftEnabled"><div id="giftFields">'+['giftName','giftPhone','giftAddress','giftMessage'].map(id=>'<input id="'+id+'">').join('')+'</div><nav class="shop-bottom-nav"></nav>';
const dom=new JSDOM(fixture,{url:'https://swiftshopow.com',runScripts:'outside-only',pretendToBeVisual:true}),w=dom.window,$=id=>w.document.getElementById(id);let confirmed='',fail=false,calls=0;
w.scrollTo=()=>{};w.SwiftRegions={zone:'corozal',zones:[{id:'corozal',name:'Corozal'}],ready:Promise.resolve(),quote:async()=>{},select:async()=>{}};
w.SwiftDistrictCheckout={recipientCoordinates:()=>confirmed,confirmRecipient:async p=>{confirmed=p.lat+','+p.lng;return confirmed;}};
w.supabaseClient={rpc:()=>({abortSignal:async()=>{if(fail)throw Error('Connection interrupted');return {data:'corozal'};}})};
class MapStub{constructor(e,{center}){this.center=center;calls++;}getCenter(){const p=this.center;return {lat:()=>p.lat,lng:()=>p.lng};}setCenter(p){this.center=p;}setZoom(){}getZoom(){return 18;}}
w.google={maps:{Map:MapStub,event:{trigger(){}}}};w.localStorage.setItem('userPhone','fixture');
const full=new JSDOM(fs.readFileSync(__dirname+'/index.html','utf8'));const nav=[...full.window.document.querySelectorAll('script:not([src])')].find(s=>s.textContent.includes('window.SwiftNavigation={'));assert.ok(nav);w.eval(nav.textContent);
w.eval(fs.readFileSync(__dirname+'/gift-delivery.js','utf8'));const tick=()=>new Promise(r=>setTimeout(r,40));
(async()=>{await tick();$('homeSendGift').click();await tick();assert.equal($('giftSetupPage').tagName,'SECTION');assert.equal($('giftSetupPage').hidden,false);assert.equal($('giftSetupPage').inert,false);
$('giftDraftName').value='Test friend';$('giftDraftPhone').value='6001234';$('giftDraftAddress').value='Blue house at test entrance';
for(let i=0;i<3;i++){await $('giftDraftPin').onclick();assert.equal($('giftMapStep').hidden,false);assert.equal(w.document.querySelector('dialog[open]'),null);await $('giftMapConfirm').onclick();await tick();assert.equal($('giftSetupPage').inert,false);assert.equal($('giftSetupForm').hidden,false);}
assert.equal(calls,1);assert.match($('giftDraftPinStatus').textContent,/selected/);
await $('giftDraftPin').onclick();fail=true;await $('giftMapConfirm').onclick();assert.equal($('giftMapConfirm').disabled,false);assert.equal($('giftMapBack').disabled,false);assert.match($('giftMapStatus').textContent,/interrupted/);$('giftMapBack').click();fail=false;
await $('giftSetupForm').onsubmit({preventDefault(){}});await tick();assert.equal($('giftSetupPage').hidden,true);assert.equal(confirmed,'18.393004,-88.389');assert.equal($('giftEnabled').checked,true);
$('homeSendGift').click();await tick();await $('giftDraftPin').onclick();w.SwiftNavigation.back();assert.equal($('giftMapStep').hidden,true);assert.equal($('giftSetupPage').hidden,false);w.SwiftNavigation.back();assert.equal($('giftSetupPage').hidden,true);
$('homeSendGift').click();await tick();delete w.google;await $('giftDraftPin').onclick();assert.equal($('giftSetupForm').hidden,false);assert.match($('giftDraftError').textContent,/map is still loading/);assert.equal($('giftSetupPage').inert,false);
new vm.Script(fs.readFileSync(__dirname+'/gift-delivery.js','utf8'));console.log('PASS: full page, actual navigation manager, repeated inline pin confirmation, map reuse, network recovery, saved coordinates, save/close and Back, SDK failure. No nested modal or inert freeze.');w.close();})().catch(e=>{console.error(e);w.close();process.exitCode=1;});


