/* Native touch scrolling with centred, accessible product-category selection. */
(()=>{'use strict';
function init(){
const style=document.createElement('style');style.textContent=String.raw`
html.swift-design body #appScreen #shopStoreDirectory#shopStoreDirectory .directory-category-filters{display:flex!important;flex-wrap:nowrap!important;overflow-x:auto!important;overflow-y:hidden!important;justify-content:flex-start!important;gap:8px!important;padding:6px 0 12px!important;scroll-behavior:auto;overscroll-behavior-x:contain;scrollbar-width:none;-webkit-overflow-scrolling:touch}
html.swift-design body #appScreen #shopStoreDirectory#shopStoreDirectory .directory-category-filters::-webkit-scrollbar{display:none}
html.swift-design body #appScreen #shopStoreDirectory#shopStoreDirectory .directory-category-filters .main-tab-btn{flex:0 0 auto!important;width:auto!important;min-width:max-content!important;padding:12px 20px!important;white-space:nowrap!important}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general .categories.uber-eats-row.swift-category-carousel{position:relative!important;display:flex!important;flex-wrap:nowrap!important;height:180px!important;min-height:180px!important;width:100%!important;max-width:100%!important;box-sizing:border-box!important;padding:18px max(0px,calc(50% - 72px))!important;gap:12px!important;overflow-x:auto!important;overflow-y:hidden!important;scroll-snap-type:none!important;scroll-padding:0!important;overscroll-behavior-x:contain;touch-action:pan-x pan-y pinch-zoom;scrollbar-width:none;-webkit-overflow-scrolling:touch}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general .swift-category-carousel::-webkit-scrollbar{display:none}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general .swift-category-carousel .cat-btn{flex:0 0 144px!important;width:144px!important;min-width:144px!important;max-width:144px!important;min-height:140px!important;scroll-snap-align:center!important;scroll-snap-stop:normal;transform:scale(.86)!important;opacity:.66;transition:transform .14s cubic-bezier(.2,.8,.2,1),opacity .14s cubic-bezier(.2,.8,.2,1)!important;touch-action:pan-x pan-y pinch-zoom}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general .swift-category-carousel .cat-btn.active{transform:scale(1.08)!important;opacity:1}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general .swift-category-carousel .cat-btn .uber-3d-icon{width:120px!important;max-width:120px!important;height:90px!important;flex-basis:90px!important}
@media(prefers-reduced-motion:reduce){html.swift-design body #appScreen .swift-category-carousel .cat-btn{transition:none!important}}
html.swift-design body #appScreen .store-navigation-wrapper #panel-general#panel-general .swift-category-carousel .cat-btn>span:not(.status-dot){color:#111!important}
`;document.head.append(style);
const row=document.querySelector('#panel-general .categories');if(!row)return;
row.classList.add('swift-category-carousel');row.setAttribute('aria-label','Product categories. Swipe or use arrow keys to choose.');
const buttons=[...row.querySelectorAll('.cat-btn')];let timer,touching=false,selecting=false,programmatic=false;
const behavior=()=>matchMedia('(prefers-reduced-motion: reduce)').matches?'auto':'smooth';
function center(b,mode=behavior()){programmatic=true;row.scrollTo({left:b.offsetLeft-(row.clientWidth-b.offsetWidth)/2,behavior:mode});}
function mark(){for(const b of buttons)b.setAttribute('aria-pressed',String(b.classList.contains('active')));}
row.addEventListener('click',e=>{const b=e.target.closest('.cat-btn');if(b){if(!selecting)center(b);mark();}});
function settle(){clearTimeout(timer);if(touching)return;if(programmatic){programmatic=false;return;}if(row.hidden)return;const available=buttons.filter(b=>!b.hidden);if(!available.length)return;const middle=row.scrollLeft+row.clientWidth/2;const nearest=available.reduce((a,b)=>Math.abs(b.offsetLeft+b.offsetWidth/2-middle)<Math.abs(a.offsetLeft+a.offsetWidth/2-middle)?b:a);if(nearest&&!nearest.classList.contains('active')){selecting=true;try{nearest.click();}finally{selecting=false;}}}
const later=()=>{clearTimeout(timer);timer=setTimeout(settle,180);};
row.addEventListener('pointerdown',()=>{touching=true;programmatic=false;clearTimeout(timer);},{passive:true});
const release=()=>{if(touching){touching=false;later();}};
window.addEventListener('pointerup',release,{passive:true});window.addEventListener('pointercancel',event=>{if(event.pointerType!=='touch')release();},{passive:true});
row.addEventListener('touchstart',()=>{touching=true;programmatic=false;clearTimeout(timer);},{passive:true});window.addEventListener('touchend',release,{passive:true});window.addEventListener('touchcancel',release,{passive:true});
row.addEventListener('scroll',later,{passive:true});
row.addEventListener('scrollend',settle,{passive:true});
row.addEventListener('keydown',e=>{if(!['ArrowLeft','ArrowRight','Home','End'].includes(e.key))return;e.preventDefault();const i=buttons.findIndex(b=>b.classList.contains('active'));const next=e.key==='Home'?0:e.key==='End'?buttons.length-1:Math.max(0,Math.min(buttons.length-1,i+(e.key==='ArrowRight'?1:-1)));buttons[next].click();buttons[next].focus({preventScroll:true});});
let previousWidth=-1;new ResizeObserver(()=>{if(row.hidden||!row.clientWidth||row.clientWidth===previousWidth)return;previousWidth=row.clientWidth;const b=buttons.find(b=>b.classList.contains('active'));if(b)center(b,'auto');}).observe(row);
window.addEventListener('swift-region-change',()=>{clearTimeout(timer);touching=false;selecting=false;programmatic=true;previousWidth=-1;requestAnimationFrame(()=>{if(row.hidden)return;const selected=buttons.find(b=>b.classList.contains('active')&&!b.hidden)||buttons.find(b=>!b.hidden);if(selected)center(selected,'auto');});});
mark();const active=buttons.find(b=>b.classList.contains('active'))||buttons[0];center(active,'auto');
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',()=>queueMicrotask(init));else init();
})();