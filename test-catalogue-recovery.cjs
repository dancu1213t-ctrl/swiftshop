const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
(async()=>{
 const html=fs.readFileSync(__dirname+'/index.html','utf8');
 const source=html.match(/async function freshCatalogue\(\)\{([\s\S]*?)\n  \}/)?.[0];
 assert.ok(source,'favourites/reorder catalogue refresh must exist');
 let mode='success',signals=[];
 const rpc={from(table){const query={select(){return query;},ilike(){return query;},abortSignal(signal){signals.push(signal);return Promise.resolve(mode==='error'?{error:{message:'Network unavailable'}}:{data:table==='products'?[{id:1}]:[{category:'Brew',is_open:'yes'}]});}};return query;}};
 const load=vm.runInNewContext('('+source+')',{supabaseClient:rpc,AbortSignal,Error});
 const data=await load();assert.equal(data.products[0].id,1);assert.equal(data.stores[0].category,'Brew');assert.equal(signals.length,2);assert.ok(signals.every(s=>s instanceof AbortSignal),'both requests must be abortable');
 mode='error';await assert.rejects(load(),/Could not verify/);
 console.log('PASS favourites/reorder catalogue recovery: bounded requests and explicit failure rather than false empty results');
})().catch(e=>{console.error(e);process.exitCode=1;});
