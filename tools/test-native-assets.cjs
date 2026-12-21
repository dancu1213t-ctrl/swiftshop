const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const root=path.resolve(__dirname,'..');let checked=0;
function visit(folder){for(const e of fs.readdirSync(path.join(root,folder),{withFileTypes:true})){const rel=path.join(folder,e.name);if(e.isDirectory())visit(rel);else{const expected=fs.readFileSync(path.join(root,rel));for(const stage of ['www','dist'])assert.deepEqual(fs.readFileSync(path.join(root,'native',stage,rel)),expected,stage+' must retain '+rel);checked++;}}}
for(const folder of ['assets','category-art'])if(fs.existsSync(path.join(root,folder)))visit(folder);
for(const name of ['app-entry.js','app-entry.css','app-availability.js','app-availability.css','pull-refresh.js','pull-refresh.css','storefront-layout.js'])for(const stage of ['www','dist'])assert.deepEqual(fs.readFileSync(path.join(root,'native',stage,name)),fs.readFileSync(path.join(root,name)));
assert.ok(fs.readFileSync(path.join(root,'native/dist/native.js'),'utf8').includes('swift-app-state'),'native foreground event is bundled');
console.log('PASS native packaging: '+checked+' nested image files preserved in www and dist, current startup assets and native lifecycle bridge included');
