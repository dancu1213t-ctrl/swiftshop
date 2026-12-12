const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),{JSDOM}=require('../district-onboarding/qa-deps/node_modules/jsdom');
const w=new JSDOM(fs.readFileSync(__dirname+'/index.html','utf8'),{runScripts:'outside-only'}).window;
const buttons=[...w.document.querySelectorAll('#panel-general .cat-btn')];assert.equal(buttons.length,6);
let chosen=null,pickup=false;w.setCategory=(category,node)=>{chosen=category;assert.equal(node.tagName,'BUTTON')};w.openPickupOrder=()=>pickup=true;
for(const button of buttons){assert.equal(button.tagName,'BUTTON');assert.equal(button.type,'button');assert.ok(button.textContent.trim());w.Function('event',button.getAttribute('onclick')).call(button,new w.Event('click'));if(button.dataset.cat)assert.equal(chosen,button.dataset.cat);else assert.ok(pickup);const image=button.querySelector('img');assert.equal(image.alt,'');assert.equal(image.draggable,false,'category art must not be draggable');if(image.getAttribute('src').startsWith('category-art/')){const file=path.join(__dirname,image.getAttribute('src')),data=fs.readFileSync(file);assert.equal(data[25],6,'PNG must preserve alpha');assert.ok(data.length<200000,'category images must stay lightweight');}}
assert.equal(w.document.querySelectorAll('#panel-general img[src^="category-art/"]').length,6);
const legacy=fs.readFileSync(__dirname+'/shopping-refresh.js','utf8'),start=legacy.indexOf("for(const category of ['Snack'"),end=legacy.indexOf('const openCart=window.openCart;',start);assert.ok(start>0&&end>start);w.eval(legacy.slice(start,end));
assert.equal(w.document.querySelectorAll('#panel-general img[src^="category-art/"]').length,6,'legacy startup must not replace supplied category art');
w.close();console.log('PASS: all 6 native category buttons retain their actions; 6 compact transparent PNGs load with accessible labels.');

