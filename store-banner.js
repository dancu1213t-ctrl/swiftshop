/* One lightweight video decoder, attached only to the visible store header. */
(()=>{'use strict';let dispose=()=>{};
function videoURL(value){try{const u=new URL(String(value||''));return u.protocol==='https:'&&!u.username&&!u.password&&/\.(mp4|webm)$/i.test(u.pathname)&&u.href.length<=2048?u.href:'';}catch{return '';}}
function mount(host,data){
 dispose();if(!host)return;host.removeAttribute('aria-hidden');
 let dead=false,video=null,timer=0,visible=false,paused=false,failed=false,suspended=false,observer;
 const poster=document.createElement('img');poster.alt='';poster.decoding='async';
 const image=typeof data.cover_image==='string'&&/^(https:\/\/|data:image\/(?:png|jpeg|webp);base64,)/i.test(data.cover_image)?data.cover_image:'';
 host.replaceChildren();if(image){poster.src=image;host.append(poster);}
 const url=data.cover_media_type==='video'?videoURL(data.cover_video):'';if(!url){dispose=()=>{};return;}
 host.classList.add('has-store-video');const control=document.createElement('button');control.type='button';control.className='store-banner-control';control.textContent='Play video';control.setAttribute('aria-label','Play store banner video');host.append(control);
 const page=host.closest('#merchantStorePage'),hero=page?.querySelector('.store-hero');let frame;
 // Keep the original identity and contact controls together; no clones or extra requests.
 if(hero&&host.parentNode===hero.parentNode){frame=document.createElement('div');frame.className='store-video-header';host.before(frame);frame.append(host,hero);}
 const motion=window.matchMedia?.('(prefers-reduced-motion: reduce)');const connection=navigator.connection;
 const limited=()=>!!(motion?.matches||connection?.saveData||/^(slow-)?2g$/.test(connection?.effectiveType||''));
 function label(playing){control.textContent=playing?'Pause video':'Play video';control.setAttribute('aria-label',(playing?'Pause':'Play')+' store banner video');}
 function release(){clearTimeout(timer);if(video){video.pause();video.removeAttribute('src');video.load();video.remove();video=null;}host.classList.remove('is-video-playing');label(false);}
 function fallback(){if(dead)return;failed=true;release();control.textContent='Retry video';control.setAttribute('aria-label','Retry store banner video');}
 function watchdog(){clearTimeout(timer);timer=setTimeout(fallback,8000);}
 function active(){return !dead&&host.isConnected&&visible&&!document.hidden&&!suspended&&(!page||(!page.hidden&&page.style.display!=='none'));}
 function play(user=false){
  if(!active()||paused||failed||(!user&&limited()))return;
  if(!video){video=document.createElement('video');const current=video;video.muted=true;video.defaultMuted=true;video.loop=true;video.playsInline=true;video.preload='none';video.disablePictureInPicture=true;video.setAttribute('muted','');video.setAttribute('playsinline','');video.setAttribute('aria-hidden','true');video.tabIndex=-1;if(image)video.poster=image;
   video.addEventListener('loadedmetadata',()=>{if(dead||video!==current)return;if(!Number.isFinite(current.duration)||current.duration>30||current.videoWidth>1920||current.videoHeight>1920||current.videoWidth*current.videoHeight>2073600)fallback();});
   video.addEventListener('playing',()=>{if(video!==current||!active()){current.pause();return;}clearTimeout(timer);host.classList.add('is-video-playing');label(true);});
   video.addEventListener('waiting',()=>{if(video===current&&active())watchdog();});video.addEventListener('error',()=>{if(video===current)fallback();});
   host.insertBefore(video,control);video.src=url;
  }
  const current=video;watchdog();try{const promise=current.play();promise?.catch(()=>{if(video===current&&!dead){clearTimeout(timer);current.pause();host.classList.remove('is-video-playing');label(false);paused=true;}});}catch{fallback();}
 }
 function sync(){if(!host.isConnected){cleanup();return;}if(!active()){clearTimeout(timer);video?.pause();label(false);return;}if(limited()){release();return;}play();}
 control.onclick=()=>{if(video&&!video.paused){paused=true;video.pause();clearTimeout(timer);label(false);}else{paused=false;failed=false;play(true);}};
 if('IntersectionObserver' in window){observer=new IntersectionObserver(entries=>{visible=entries[0]?.isIntersecting===true;sync();},{threshold:0.1});observer.observe(host);} // No observer: poster and an explicit play action only.
 else {visible=true;}
 const mutations=new MutationObserver(records=>{if(!host.isConnected)cleanup();else if(records.some(r=>r.type==='attributes'&&r.target===page)){if(page?.style.display==='none'||page?.hidden)release();else sync();}});mutations.observe(host.parentNode,{childList:true});if(page)mutations.observe(page,{childList:true,attributes:true,attributeFilter:['style','hidden']});
 const background=()=>{suspended=true;release();},foreground=()=>{suspended=false;sync();};
 const visibility=()=>{if(document.hidden)release();else sync();};document.addEventListener('visibilitychange',visibility);window.addEventListener('pagehide',background);window.addEventListener('pageshow',foreground);motion?.addEventListener?.('change',sync);connection?.addEventListener?.('change',sync);
 function cleanup(){if(dead)return;dead=true;observer?.disconnect();mutations.disconnect();release();control.remove();host.classList.remove('has-store-video');if(frame?.isConnected)frame.replaceWith(...frame.childNodes);document.removeEventListener('visibilitychange',visibility);window.removeEventListener('pagehide',background);window.removeEventListener('pageshow',foreground);motion?.removeEventListener?.('change',sync);connection?.removeEventListener?.('change',sync);}
 dispose=cleanup;
}
window.SwiftStoreBanner={mount,videoURL,clear(){dispose();dispose=()=>{};}};
})();



