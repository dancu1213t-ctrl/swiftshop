const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict');
const listeners={},events=[];let minimized=0,back=0,nav=0,consumed=false;
const window={open(){},dispatchEvent:e=>events.push(e),SwiftAppEntry:{phase:'checking'},SwiftNavigation:{back(){nav++;return consumed;}}};
const sandbox={window,navigator:{},document:{documentElement:{classList:{add(){}}},addEventListener(){}},Capacitor:{isNativePlatform:()=>true},App:{addListener:(name,fn)=>listeners[name]=fn,minimizeApp:()=>minimized++},Browser:{open:async()=>{}},Share:{share:async()=>{}},Geolocation:{},history:{back:()=>back++},CustomEvent:class{constructor(type,options){this.type=type;this.detail=options.detail;}},location:{origin:'https://localhost'},URL,Map,DOMException,alert(){}};
vm.runInNewContext(fs.readFileSync(__dirname+'/native/src/native.js','utf8').replace(/^import[^\n]*\n/gm,''),sandbox);
listeners.appStateChange({isActive:false});assert.deepEqual(JSON.parse(JSON.stringify(events[0].detail)),{isActive:false});assert.equal(events[0].type,'swift-app-state');
for(const phase of ['checking','closed','unavailable']){window.SwiftAppEntry.phase=phase;listeners.backButton({canGoBack:true});}
assert.equal(minimized,3);assert.equal(back,0);assert.equal(nav,0,'blocked entry minimizes without navigating hidden customer screens');
window.SwiftAppEntry.phase='open';consumed=true;listeners.backButton({canGoBack:true});assert.equal(back,0,'an open overlay gets first refusal');
consumed=false;listeners.backButton({canGoBack:true});assert.equal(back,1);listeners.backButton({canGoBack:false});assert.equal(minimized,4);
console.log('PASS native foreground forwarding and Android back: entry minimizes, overlays consume back, history and home fallbacks remain intact');
