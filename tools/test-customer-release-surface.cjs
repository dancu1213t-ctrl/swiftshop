const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict');
const {JSDOM}=require(process.env.SWIFT_JSDOM||'../../district-onboarding/qa-deps/node_modules/jsdom');
const root=path.resolve(__dirname,'..');let pages=0,references=0;const missing=[],credentials=[];
for(const name of fs.readdirSync(root)){
 if(!/\.(?:js|html|json)$/.test(name))continue;
 const source=fs.readFileSync(path.join(root,name),'utf8');
 for(const token of source.match(/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+/g)||[]){
  try{if(JSON.parse(Buffer.from(token.split('.')[1],'base64url')).role==='service_role')credentials.push(name+': service-role token');}catch{}
 }
 if(/-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----|\bsk-proj-[A-Za-z0-9_-]{30,}/.test(source))credentials.push(name+': private credential pattern');
 if(!name.endsWith('.html'))continue;
 const w=new JSDOM(source).window;pages++;
 for(const el of w.document.querySelectorAll('[src],[href]')){
  const raw=el.getAttribute('src')||el.getAttribute('href');
  if(!raw||/^(?:https?:|data:|blob:|tel:|mailto:|javascript:|#|\/\/)/i.test(raw)||raw.includes('${'))continue;
  const target=decodeURIComponent(raw.split(/[?#]/)[0]);
  if(!target||target.startsWith('/'))continue;
  references++;if(!fs.existsSync(path.resolve(root,target)))missing.push(name+': '+target);
 }
 w.close();
}
assert.deepEqual(missing,[],'local release references must resolve');
assert.deepEqual(credentials,[],'private credentials must not ship in public root assets');
console.log('PASS release surface: '+pages+' HTML pages, '+references+' local references, no missing files or scanned private-credential patterns');
