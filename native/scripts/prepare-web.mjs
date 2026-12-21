import {readdir,copyFile,cp,mkdir,readFile,writeFile} from 'node:fs/promises';
import {resolve,dirname,extname} from 'node:path';
import {fileURLToPath} from 'node:url';
const native=resolve(dirname(fileURLToPath(import.meta.url)),'..'),root=resolve(native,'..');
await mkdir(resolve(native,'www'),{recursive:true});
for(const entry of await readdir(root,{withFileTypes:true}))if(entry.isFile()&&['.html','.js','.css','.json','.png','.jpg','.jpeg','.webp','.svg','.ico','.webmanifest','.txt'].includes(extname(entry.name)))await copyFile(resolve(root,entry.name),resolve(native,'www',entry.name));
// Preserve local product/category images in installed apps as well as the website.
for(const name of ['assets','category-art']){
 try{await cp(resolve(root,name),resolve(native,'www',name),{recursive:true});}
 catch(error){if(error.code!=='ENOENT')throw error;}
}
const index=resolve(native,'www/index.html');await writeFile(index,(await readFile(index,'utf8')).replace(/src="native\.js(?:\?[^" ]*)?"/g,'src="native.js"'));
