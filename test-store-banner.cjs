const fs=require('fs'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'../district-onboarding/qa-deps/node_modules/jsdom');
const source=fs.readFileSync(__dirname+'/store-banner.js','utf8');
const tick=()=>new Promise(r=>setTimeout(r,0));
function setup(options={}){const dom=new JSDOM('<body><section id="merchantStorePage"><div id="cover"></div></section></body>',{url:'https://swiftshopow.com',runScripts:'outside-only',pretendToBeVisual:true}),w=dom.window;
 let io,plays=0,loads=0,pauses=0,reject=false;const timers=new Map();let timer=0;
 w.setTimeout=(fn)=>{timers.set(++timer,fn);return timer;};w.clearTimeout=id=>timers.delete(id);
 w.matchMedia=()=>({matches:!!options.reduced,addEventListener(){},removeEventListener(){}});
 Object.defineProperty(w.navigator,'connection',{value:{saveData:!!options.saveData,effectiveType:'4g',addEventListener(){},removeEventListener(){}}});
 w.IntersectionObserver=class {constructor(fn){this.fn=fn;io=this;}observe(){}disconnect(){this.disconnected=true;}};
 w.HTMLMediaElement.prototype.play=function(){plays++;Object.defineProperty(this,'paused',{configurable:true,value:false});if(reject)return Promise.reject(Error('Autoplay blocked'));this.dispatchEvent(new w.Event('playing'));return Promise.resolve();};
 w.HTMLMediaElement.prototype.pause=function(){pauses++;Object.defineProperty(this,'paused',{configurable:true,value:true});};w.HTMLMediaElement.prototype.load=function(){loads++;};
 w.eval(source);return {w,dom,host:w.document.getElementById('cover'),show(on=true){io.fn([{isIntersecting:on}]);},counts:()=>({plays,loads,pauses}),timeout(){for(const fn of [...timers.values()])fn();},reject(){reject=true;}};
}
const data={cover_image:'https://example.com/poster.jpg',cover_media_type:'video',cover_video:'https://example.com/banner.mp4?token=signed'};
(async()=>{
 let t=setup();const {w,host}=t;assert.equal(w.SwiftStoreBanner.videoURL('javascript:alert(1)'), '');assert.equal(w.SwiftStoreBanner.videoURL('https://user:pass@example.com/a.mp4'),'');assert.equal(w.SwiftStoreBanner.videoURL('https://youtube.com/watch?v=1'),'');
 w.SwiftStoreBanner.mount(host,data);assert.equal(host.querySelector('video'),null,'No video fetch until the banner is visible');t.show();let first=host.querySelector('video');assert.ok(first.muted&&first.playsInline&&first.loop);assert.equal(first.preload,'none');assert.equal(t.counts().plays,1);assert.ok(host.classList.contains('is-video-playing'));
 t.show(false);assert.ok(first.paused,'Offscreen pauses');t.show();assert.equal(t.counts().plays,2);host.querySelector('button').click();t.show();assert.ok(first.paused,'Manual pause persists');host.querySelector('button').click();assert.ok(!first.paused);
 w.document.getElementById('merchantStorePage').style.display='none';await tick();assert.equal(host.querySelector('video'),null,'Closing releases decoder');assert.equal(first.getAttribute('src'),null);
 w.document.getElementById('merchantStorePage').style.display='block';await tick();assert.equal(host.querySelectorAll('video').length,1);
 let old=host.querySelector('video');w.SwiftStoreBanner.mount(host,{...data,cover_video:'https://example.com/second.mp4'});t.show();assert.equal(old.getAttribute('src'),null);old.dispatchEvent(new w.Event('error'));assert.ok(host.querySelector('video'),'Old callbacks do not break the next store');
 host.querySelector('video').dispatchEvent(new w.Event('error'));assert.equal(host.querySelector('video'),null);assert.equal(host.querySelector('img').src,data.cover_image);assert.equal(host.querySelector('button').textContent,'Retry video');host.querySelector('button').click();assert.ok(host.querySelector('video'));
 const large=host.querySelector('video');Object.defineProperties(large,{duration:{value:31},videoWidth:{value:1280},videoHeight:{value:720}});large.dispatchEvent(new w.Event('loadedmetadata'));assert.equal(host.querySelector('video'),null,'Overlong clip uses poster');
 host.querySelector('button').click();host.querySelector('video').dispatchEvent(new w.Event('waiting'));t.timeout();assert.equal(host.querySelector('video'),null,'Stalled video cannot block the page');
 host.remove();await tick();t.dom.window.close();
 for(const opts of [{saveData:true},{reduced:true}]){t=setup(opts);t.w.SwiftStoreBanner.mount(t.host,data);t.show();assert.equal(t.host.querySelector('video'),null,'Data saver / reduced motion do not auto-download');t.host.querySelector('button').click();assert.equal(t.counts().plays,1,'Explicit play remains available');t.w.dispatchEvent(new t.w.Event('pagehide'));assert.equal(t.host.querySelector('video'),null);t.dom.window.close();}
 t=setup();t.reject();t.w.SwiftStoreBanner.mount(t.host,data);t.show();await tick();assert.equal(t.host.querySelector('button').textContent,'Play video');assert.ok(!t.host.classList.contains('is-video-playing'));t.dom.window.close();
 t=setup();t.w.SwiftStoreBanner.mount(t.host,{cover_image:data.cover_image});assert.equal(t.host.querySelector('video'),null);assert.equal(t.host.querySelector('button'),null);t.dom.window.close();
 t=setup();const hero=t.w.document.createElement('div');hero.className='store-hero';hero.innerHTML='<div class="store-identity"><div class="store-avatar">Logo</div><div class="store-identity-copy"><h1>Brew & Browse</h1></div><div class="store-header-actions"><a>WhatsApp</a></div></div>';t.host.after(hero);const identity=hero.firstChild;let taps=0;hero.querySelector('a').onclick=()=>taps++;
 t.w.SwiftStoreBanner.mount(t.host,data);assert.equal(t.host.parentElement.className,'store-video-header');assert.equal(hero.parentElement,t.host.parentElement);assert.equal(hero.firstChild,identity,'Existing store controls are preserved');hero.querySelector('a').click();assert.equal(taps,1);
 const next=t.w.document.createElement('div');t.host.remove();hero.before(next);await tick();assert.equal(t.w.document.querySelector('.store-video-header'),null,'Store switch unwraps header');assert.equal(hero.parentElement.id,'merchantStorePage');assert.equal(next.nextElementSibling,hero,'Next store cover remains correctly placed');
 t.w.SwiftStoreBanner.mount(next,{cover_image:data.cover_image});assert.equal(t.w.document.querySelector('.store-video-header'),null,'Image stores retain normal header');assert.equal(hero.firstChild,identity);t.dom.window.close();
 t=setup();const h=t.w.document.createElement('div');h.className='store-hero';t.host.after(h);t.w.SwiftStoreBanner.mount(t.host,data);t.w.SwiftStoreBanner.clear();assert.equal(t.host.parentElement.id,'merchantStorePage');assert.equal(h.previousElementSibling,t.host);assert.equal(t.w.document.querySelector('.store-video-header'),null);t.dom.window.close();
 console.log('PASS store video: lifecycle, playback, frame cleanup, video/image switching and original contact controls preserved');
})().catch(e=>{console.error(e);process.exitCode=1;});



