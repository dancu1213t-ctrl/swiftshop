/* Local diagnostics only: no URLs, names, interaction targets or network reporting. */
(()=>{'use strict';const metrics={lcpMs:null,cls:0,maxInteractionMs:null},observers=[];let sum=0,start=0,last=0;
function watch(type,callback,extra={}){try{const observer=new PerformanceObserver(list=>callback(list.getEntries()));observer.observe({type,buffered:true,...extra});observers.push(observer);}catch{}}
watch('largest-contentful-paint',entries=>{for(const e of entries)metrics.lcpMs=Math.round(e.startTime);});
watch('layout-shift',entries=>{for(const e of entries){if(e.hadRecentInput)continue;if(!last||e.startTime-last>1000||e.startTime-start>5000){start=e.startTime;sum=0;}sum+=e.value;last=e.startTime;metrics.cls=Math.max(metrics.cls,Math.round(sum*10000)/10000);}});
watch('event',entries=>{for(const e of entries)if(e.interactionId)metrics.maxInteractionMs=Math.max(metrics.maxInteractionMs||0,Math.round(e.duration));},{durationThreshold:40});
window.SwiftCustomerVitals={snapshot:()=>({...metrics}),stop:()=>observers.forEach(o=>o.disconnect())};
})();
