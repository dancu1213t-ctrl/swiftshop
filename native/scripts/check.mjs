import { readFile } from 'node:fs/promises';
import vm from 'node:vm';
const html = await readFile('www/index.html', 'utf8');
let count = 0;
for (const match of html.matchAll(/<script\b([^>]*)>([\s\S]*?)<\/script>/gi)) {
  if (/\bsrc\s*=|application\/ld\+json/i.test(match[1]) || !match[2].trim()) continue;
  new vm.Script(match[2], { filename: `inline-${++count}.js` });
}
if (!html.includes('src="native.js"')) throw Error('Native bridge missing');
console.log(`Checked syntax of ${count} existing inline scripts and native bridge inclusion.`);

if ((html.match(/src="delivery-notifications\.js(?:\?[^"\s]*)?"/g)||[]).length !== 1) throw Error('Notification controller must load exactly once');
