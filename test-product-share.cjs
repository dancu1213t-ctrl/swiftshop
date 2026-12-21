const assert=require('node:assert/strict'),fs=require('node:fs'),vm=require('node:vm');
const code=fs.readFileSync('product-share.js','utf8'),tick=()=>new Promise(r=>setImmediate(r));
function setup(options={}){const calls=[],fetches=[];let observed;
 const context={URL,File,Blob,AbortController,Map,Date,setTimeout,clearTimeout,location:{href:'https://swiftshopow.com/'},fetch:async(url,opts)=>{fetches.push({url,opts});if(options.offline)throw Error('offline');return {ok:true,headers:new Headers(),blob:async()=>new Blob(['photo'],{type:options.mime||'image/png'})};},IntersectionObserver:class{constructor(fn){observed=fn;}observe(){}unobserve(){}},navigator:{share:async data=>{calls.push(data);if(options.cancel)throw Object.assign(Error('cancel'),{name:'AbortError'});},canShare:data=>options.files!==false,clipboard:{writeText:async text=>calls.push({copied:text})}},window:{prompt(){throw Error('unexpected prompt');}}};
 if(options.noShare)delete context.navigator.share;
 vm.runInNewContext(code,context);return {...context,calls,fetches,api:context.window.SwiftProductShare};}
(async()=>{const product={name:'DAK Danish Salami',image:'https://i.imgur.com/example.png'},url='https://swiftshopow.com/#store=Household&item=12';
 let t=setup();t.api.prepare(product);await tick();await tick();assert.equal(t.fetches.length,1);assert.equal(t.fetches[0].opts.credentials,'omit');await t.api.share(product,url);assert.equal(t.calls[0].files.length,1);assert.equal(t.calls[0].url,url);assert.equal(t.calls[0].title,product.name);assert.equal(t.fetches.length,1,'share tap does not await or start fetching');
 t=setup();await t.api.share(product,url);assert.equal(t.calls[0].files,undefined,'cold image uses link immediately');
 t=setup({offline:true});t.api.prepare(product);await tick();await t.api.share(product,url);assert.equal(t.calls[0].url,url);
 t=setup({mime:'text/html'});t.api.prepare(product);await tick();await tick();await t.api.share(product,url);assert.equal(t.calls[0].files,undefined,'non-image responses cannot be shared as photos');
 t=setup({files:false});t.api.prepare(product);await tick();await tick();await t.api.share(product,url);assert.equal(t.calls[0].files,undefined);
 t=setup({cancel:true});t.api.prepare(product);await tick();await tick();await assert.rejects(t.api.share(product,url),{name:'AbortError'});assert.equal(t.calls.length,1,'cancellation never opens another share sheet');
 t=setup({noShare:true});assert.equal(await t.api.share(product,url),'copied');assert.equal(t.calls[0].copied,url);
 t=setup();t.api.prepare({...product,image:'javascript:alert(1)'});assert.equal(t.fetches.length,0);
 const html=fs.readFileSync('index.html','utf8'),details=fs.readFileSync('product-details.js','utf8');assert.ok(html.includes('src="product-share.js?'));assert.ok(html.includes('SwiftProductShare?.watch(card,product)'));assert.ok(details.includes('SwiftProductShare.share(item,url.href'));console.log('PASS image + link sharing, immediate fallback, offline, unsupported files, unsafe MIME/URL, cancellation and clipboard');
})().catch(e=>{console.error(e);process.exit(1);});
