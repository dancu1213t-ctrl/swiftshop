/* Account shortcuts and unobtrusive feedback; original page actions are retained. */
(()=>{'use strict';
function boot(){
 const app=document.getElementById('appScreen'),directory=document.getElementById('shopStoreDirectory');
 if(app&&directory&&!document.getElementById('homeBuyAgain')){const shortcut=document.createElement('button');shortcut.type='button';shortcut.id='homeBuyAgain';shortcut.className='buy-again-entry';const copy=document.createElement('span'),title=document.createElement('strong'),subtitle=document.createElement('small'),arrow=document.createElement('b');title.textContent='Buy again';subtitle.textContent='Your orders, with today’s prices and availability';arrow.textContent='→';arrow.setAttribute('aria-hidden','true');copy.append(title,subtitle);shortcut.append(copy,arrow);shortcut.onclick=()=>window.SwiftShopping?.openHistory();directory.after(shortcut);}
 const notice=document.createElement('div');notice.className='shopping-cart-feedback';notice.setAttribute('role','status');notice.setAttribute('aria-live','polite');notice.setAttribute('aria-atomic','true');document.body.append(notice);let timer;
 window.addEventListener('swift-cart-added',event=>{clearTimeout(timer);const n=Number(event.detail?.quantity)||1,total=Number(event.detail?.totalQuantity)||n;notice.textContent=n+' '+(n===1?'item':'items')+' added · '+total+' in your cart';timer=setTimeout(()=>{notice.textContent='';},2200);});
 const profile=document.querySelector('#profileOverlay .profile-card');if(!profile)return;
 const title=profile.querySelector('.profile-page-title');if(title)title.textContent='Your account';
 const top=profile.querySelector('.profile-top'),services=profile.querySelector('.profile-services'),rewards=profile.querySelector('.gamification-box'),stats=profile.querySelector('.stats-grid');
 if(top&&rewards){top.after(rewards);if(stats)rewards.after(stats);if(services)(stats||rewards).after(services);}
 const fields=[...profile.querySelectorAll(':scope > .profile-field')];if(fields.length){const section=document.createElement('section');section.className='profile-account-details';section.setAttribute('aria-labelledby','profileDetailsHeading');const h=document.createElement('h3');h.id='profileDetailsHeading';h.textContent='Personal details';section.append(h,...fields);const preferences=profile.querySelector('.profile-preferences');if(preferences)preferences.before(section);else profile.append(section);}
 for(const [id,label] of [['profileName','Full name'],['profilePhone','Phone number']]){const input=document.getElementById(id);if(!input)continue;input.setAttribute('aria-label',label);input.autocomplete=id==='profileName'?'name':'tel';}
 const progress=document.getElementById('xpBarFill');if(progress){progress.parentElement.setAttribute('role','progressbar');progress.parentElement.setAttribute('aria-label','Progress toward your next reward');const update=()=>{progress.parentElement.setAttribute('aria-valuemin','0');progress.parentElement.setAttribute('aria-valuemax','100');progress.parentElement.setAttribute('aria-valuenow',String(Math.max(0,Math.min(100,parseFloat(progress.style.width)||0))));};update();new MutationObserver(update).observe(progress,{attributes:true,attributeFilter:['style']});}
}
if(document.readyState==='loading')document.addEventListener('DOMContentLoaded',boot);else boot();
})();
