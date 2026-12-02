// OCR das vistas exportadas, em Node (mesmo wasm do tesseract.js). Usado com CPU 4x mais lento (ver slowcpu.mjs / README).
import { createRequire } from 'module'; const require = createRequire(import.meta.url);
const { createWorker } = require('tesseract.js'); import * as cc from '../web/cc.js'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const dir = process.argv[2] || 'cc'; const outf = process.argv[3];
const inDir = path.join(here, 'data/ocr_in', dir);
let t0 = performance.now();
const w = await createWorker('por', 1, { langPath: path.join(here, 'web/vendor/lang'), gzip: true, cacheMethod: 'none', corePath: path.join(here, 'node_modules/tesseract.js-core') });
const loadMs = Math.round(performance.now() - t0);
await w.setParameters({ tessedit_pageseg_mode: '6', tessedit_char_whitelist: 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<' });
const groups = {}; for (const f of fs.readdirSync(inDir).sort()) { if (/_t\.png$/.test(f)) continue; const k = f.replace(/_p\d+\.png$/, ''); (groups[k] ||= []).push(f); }
const rows = [];
for (const [k, files] of Object.entries(groups)) {
  let ms = 0, valid = false;
  for (const f of files) { const t = performance.now(); const r = await w.recognize(path.join(inDir, f)); ms += performance.now() - t;
    const m = cc.parseTD1(r.data.text.split('\n').map(s => s.trim()).filter(Boolean)); if (m && m.valid) { valid = true; break; } }
  rows.push({ k, ms: Math.round(ms), passes: files.length, valid }); console.log(k.padEnd(26), valid ? 'S' : 'N', Math.round(ms) + 'ms');
}
const ts = rows.map(r => r.ms).sort((a, b) => a - b);
console.log(`load=${loadMs}ms validas=${rows.filter(r => r.valid).length}/${rows.length} media=${Math.round(ts.reduce((a, b) => a + b, 0) / ts.length)}ms mediana=${ts[ts.length >> 1]}ms max=${ts[ts.length - 1]}ms`);
if (outf) fs.writeFileSync(outf, JSON.stringify({ loadMs, rows }, null, 1)); await w.terminate();
