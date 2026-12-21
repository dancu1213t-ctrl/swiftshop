/* Prepare visible product photos before a tap so iOS keeps its share gesture. */
(()=>{'use strict';
const cache=new Map(),queue=[];let active=0;
const limit=4*1024*1024;
function imageURL(product,image){
 try{const url=new URL(image?.currentSrc||image?.src||product?.image||'',location.href);return /^https?:$/.test(url.protocol)&&!url.username&&!url.password?url.href:'';}catch{return '';}
}
function supported(){return typeof navigator.share==='function'&&typeof navigator.canShare==='function'&&typeof File==='function';}
function drain(){
 while(active<2&&queue.length){const entry=queue.shift();active++;
  (async()=>{const controller=new AbortController(),timer=setTimeout(()=>controller.abort(),6000);
   try{const response=await fetch(entry.url,{mode:'cors',credentials:'omit',signal:controller.signal});
    if(!response.ok||Number(response.headers.get('content-length'))>limit)return;
    const blob=await response.blob(),type=blob.type.split(';')[0].toLowerCase();
    const ext={'image/jpeg':'jpg','image/png':'png','image/webp':'webp','image/gif':'gif'}[type];
    if(!ext||!blob.size||blob.size>limit)return;
    const file=new File([blob],'swiftshop-product.'+ext,{type});
    if(navigator.canShare({files:[file]}))entry.file=file;
   }catch{/* Images must never prevent sharing the product link. */}
   finally{clearTimeout(timer);entry.done=true;active--;drain();}
  })();
 }
}
function prepare(product,image){
 if(!supported())return;
 const url=imageURL(product,image);if(!url)return;
 const old=cache.get(url);if(old&&(!old.done||old.file||Date.now()-old.time<30000))return;
 if(cache.size>=12){const key=[...cache].find(([,v])=>v.done)?.[0];if(!key)return;cache.delete(key);}
 const entry={url,time:Date.now(),file:null,done:false};cache.set(url,entry);queue.push(entry);drain();
}
const observer=typeof IntersectionObserver==='function'?new IntersectionObserver(entries=>{
 for(const entry of entries)if(entry.isIntersecting){observer.unobserve(entry.target);const card=entry.target,product=window.SwiftProductCards?.get(card);if(product)prepare(product,card.querySelector('img'));}
},{rootMargin:'80px'}):null;
function watch(card,product){
 if(!supported())return;
 observer?.observe(card);
 for(const event of ['pointerenter','touchstart','focusin'])card.addEventListener(event,()=>prepare(product,card.querySelector('img')),{passive:true});
}
async function share(product,url,image){
 const data={title:product.name,text:'See '+product.name+' on SwiftShop OW',url};
 const file=cache.get(imageURL(product,image))?.file;
 if(file&&supported()){
  const payload={...data,files:[file]};
  // Invoke synchronously from the tap; never wait for a network request here.
  if(navigator.canShare(payload)){
   try{await navigator.share(payload);return;}catch(error){
    if(error.name==='AbortError')throw error;
    // Do not open a second share sheet after cancellation or loss of activation.
    if(!['TypeError','NotSupportedError','DataError'].includes(error.name))throw error;
   }
  }
 }
 if(navigator.share){await navigator.share(data);return;}
 if(navigator.clipboard?.writeText){await navigator.clipboard.writeText(url);return 'copied';}
 window.prompt('Copy this item link:',url);
}
window.SwiftProductShare={prepare,watch,share};
})();
