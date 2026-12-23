/* Shared search ranking. Inventory and store permissions remain authoritative. */
(()=>{'use strict';
const normalize=value=>String(value||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/[^a-z0-9]+/g,' ').trim();
function near(a,b){if(a.length<4||b.length<4||Math.abs(a.length-b.length)>1)return false;let previous=Array.from({length:b.length+1},(_,i)=>i);for(let i=1;i<=a.length;i++){const next=[i];for(let j=1;j<=b.length;j++)next[j]=Math.min(next[j-1]+1,previous[j]+1,previous[j-1]+Number(a[i-1]!==b[j-1]));previous=next;}return previous[b.length]<=1;}
function score(query,text){const q=normalize(query).slice(0,100),hay=normalize(text);if(!q)return 0;if(hay===q)return 100;if(hay.startsWith(q))return 90;if(hay.includes(q))return 80;const words=hay.split(' '),tokens=q.split(' ').slice(0,8);return tokens.every(t=>words.some(w=>w.startsWith(t)||near(t,w)))?50:0;}
function rank(query,items,text){return items.map((item,index)=>({item,index,score:score(query,text(item))})).filter(r=>r.score>0).sort((a,b)=>b.score-a.score||a.index-b.index).map(r=>r.item);}
window.SwiftSearch={normalize,score,rank};
})();
