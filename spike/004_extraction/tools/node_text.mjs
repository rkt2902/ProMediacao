// passagem de texto (por, psm 3) sobre as vistas exportadas *_t.png, em Node (CPU 1x ou 4x conforme o ambiente)
import { createRequire } from 'module'; const require = createRequire(import.meta.url);
const { createWorker } = require('tesseract.js'); import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const tag = process.argv[2]; const outf = process.argv[3]; const only = process.argv[4];
const inDir = path.join(here, 'data/ocr_in', tag);
const w = await createWorker('por', 1, { langPath: path.join(here, 'web/vendor/lang'), gzip: true, cacheMethod: 'none', corePath: path.join(here, 'node_modules/tesseract.js-core') });
await w.setParameters({ tessedit_pageseg_mode: '3', tessedit_char_whitelist: '' });
const rows = []; for (const f of fs.readdirSync(inDir).filter(f => /_t\.png$/.test(f) && (!only || new RegExp(only).test(f))).sort()) { const t = performance.now(); await w.recognize(path.join(inDir, f)); rows.push({ f, ms: Math.round(performance.now() - t) }); console.log(f, rows.at(-1).ms); }
console.log('media texto', Math.round(rows.reduce((a, r) => a + r.ms, 0) / rows.length), 'max', Math.max(...rows.map(r => r.ms))); if (outf) fs.writeFileSync(outf, JSON.stringify(rows)); await w.terminate();
