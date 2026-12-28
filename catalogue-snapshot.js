/* Public browsing snapshots only. Current prices, hours and district rules remain server-enforced. */
(()=>{'use strict';const prefix='swiftshop.catalogue-preview.v1:',memory=new Map(),writes=new Map();
function read(zone){try{if(memory.has(zone))return memory.get(zone);const raw=localStorage.getItem(prefix+zone);if(!raw||raw.length>750000)return null;const x=JSON.parse(raw);if(x.zone!==zone||!Number.isFinite(x.at)||Date.now()-x.at<0||Date.now()-x.at>86400000||!Array.isArray(x.products)||!x.products.length||x.products.length>1000)return null;
 if(!x.products.every(p=>p&&p.id!=null&&typeof p.name==='string'&&typeof p.category==='string'&&Number.isFinite(p.price)&&p.price>=0))return null;
 const result=x.products.filter(p=>!window.SwiftRegions||window.SwiftRegions.allowed(p.category)).map(p=>({...p,image:window.SwiftProductImages?.reference(p.id)||'',active:'yes'}));if(!result.length)return null;memory.set(zone,result);return result;
}catch{return null;}}
function remember(zone,products){if(!Array.isArray(products)||!products.length||products.length>1000)return;const publicRows=products.map(({image,...p})=>p);memory.set(zone,products);clearTimeout(writes.get(zone));writes.set(zone,setTimeout(()=>{writes.delete(zone);try{const raw=JSON.stringify({zone,at:Date.now(),products:publicRows});if(raw.length<=750000)localStorage.setItem(prefix+zone,raw);}catch{}},200));}
function clear(){memory.clear();for(const t of writes.values())clearTimeout(t);writes.clear();try{for(const zone of ['orange-walk','corozal'])localStorage.removeItem(prefix+zone);}catch{}}
function area(){try{return localStorage.getItem('swift-service-zone')||'orange-walk';}catch{return 'orange-walk';}}
window.SwiftCatalogueSnapshots={read,remember,area};window.addEventListener('swift-store-publication-changed',clear);
})();
