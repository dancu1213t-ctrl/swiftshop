const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
(async()=>{
 const source=fs.readFileSync(__dirname+'/index.html','utf8'),start=source.indexOf('  let storeDotsRead='),end=source.indexOf('  async function updateStoreDots()',start);assert.ok(start>0&&end>start);
 let clock=0,requests=0,fail=false,pendingResolve;const events={},docEvents={};
 const context={Date:{now:()=>clock},Promise,AbortSignal,supabaseClient:{from(){return{select(){return{abortSignal(){requests++;return new Promise(resolve=>{pendingResolve=()=>resolve({data:[],error:fail?Error('offline'):null})})}}}}}},window:{addEventListener:(name,fn)=>events[name]=fn},document:{hidden:false,addEventListener:(name,fn)=>docEvents[name]=fn}};
 vm.createContext(context);vm.runInContext(source.slice(start,end),context);
 const read=()=>vm.runInContext('readStoreDots()',context);
 const burst=Array.from({length:20},read);assert.equal(requests,1,'20 concurrent indicators must share one request');pendingResolve();await Promise.all(burst);await read();assert.equal(requests,1,'warm indicators should reuse the result');
 clock=15001;const expired=read();assert.equal(requests,2);pendingResolve();await expired;
 events['swift-store-publication-changed']();const changed=read();assert.equal(requests,3);pendingResolve();await changed;
 docEvents.visibilitychange();fail=true;const failed=read();pendingResolve();await failed;await Promise.resolve();fail=false;const retry=read();assert.equal(requests,5,'failed reads must not be cached');pendingResolve();await retry;
 assert.ok(source.includes("supabaseClient.from('products').select('*').ilike('active','yes')"),'checkout/favourites fresh verification must stay independent');
 console.log('PASS: 20 concurrent store-status reads reduced to 1; expiry, publication, resume and error retry remain fresh.');
})().catch(e=>{console.error(e);process.exitCode=1});

