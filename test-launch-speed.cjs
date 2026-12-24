const fs=require('fs'),assert=require('assert/strict'),{JSDOM}=require('../district-onboarding/qa-deps/node_modules/jsdom');
const source=fs.readFileSync(__dirname+'/swift-launch.js','utf8');
for(const reduced of [false,true]){
 const w=new JSDOM('<body></body>',{runScripts:'outside-only',url:'https://swiftshopow.com'}).window;let deadline;
 w.matchMedia=()=>({matches:reduced});w.setTimeout=(fn,ms)=>{deadline=ms;return 1};w.eval(source);
 const cover=w.document.getElementById('swiftLaunch');
 if(reduced)assert.equal(cover,null);else{assert.equal(deadline,4100);assert.equal(cover.style.animationDelay,'3400ms');w.document.dispatchEvent(new w.Event('pointerdown'));assert.equal(w.document.getElementById('swiftLaunch'),null);w.eval(source);assert.equal(w.document.getElementById('swiftLaunch'),null,'repeat launches skip the cover');}
 w.close();
}
console.log('PASS: launch animation completes before its 3.4s fade; tap, reduced motion and repeat visits skip it.');

