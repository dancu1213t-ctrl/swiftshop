import { mkdir, cp } from 'node:fs/promises';
import { rollup } from 'rollup';
import { nodeResolve } from '@rollup/plugin-node-resolve';
import commonjs from '@rollup/plugin-commonjs';
// A production build must always package the current customer source.
await import('./prepare-web.mjs');
const qr = await rollup({input:'src/completion-libs.js',plugins:[nodeResolve({browser:true}),commonjs()]});
await qr.write({file:'www/completion-libs.js',format:'iife',inlineDynamicImports:true});
await qr.close();
await mkdir('dist', { recursive: true });
await cp('www','dist',{recursive:true});
const bundle = await rollup({ input: 'src/native.js', plugins: [nodeResolve({ browser: true })] });
await bundle.write({ file: 'dist/native.js', format: 'iife', inlineDynamicImports: true });
await bundle.close();
const backend = await rollup({ input: 'src/backend.js', plugins: [nodeResolve({ browser: true })] });
await backend.write({ file: 'dist/backend.js', format: 'iife', inlineDynamicImports: true });
await backend.close();
console.log('Shared mobile bundle built in dist/');
