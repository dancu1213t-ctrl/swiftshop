import {readdir,copyFile,mkdir,readFile,writeFile} from 'node:fs/promises';
import {resolve,dirname,extname} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=resolve(dirname(fileURLToPath(import.meta.url)),'..'),root=resolve(native,'..');
await mkdir(resolve(native,'www'),{recursive:true});
for(const entry of await readdir(root,{withFileTypes:true}))if(entry.isFile()&&['.html','.js','.css','.json','.png','.jpg','.jpeg','.webp','.svg','.ico','.webmanifest','.txt'].includes(extname(entry.name)))await copyFile(resolve(root,entry.name),resolve(native,'www',entry.name));
const index=resolve(native,'www/index.html');await writeFile(index,(await readFile(index,'utf8')).replace(/src="native\.js(?:\?[^" ]*)?"/g,'src="native.js"'));
