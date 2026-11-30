// verificacoes de qualidade baratas (sem OCR) em todas as imagens; opcional: CPU throttle 4x (thread principal) e viewport movel
import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium, devices } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const throttle = Number(process.argv[2] || 1); const outf = process.argv[3];
const srv = await serve(); const b = await chromium.launch(); const ctx = await b.newContext(throttle > 1 ? { ...devices['Pixel 5'] } : {}); const page = await ctx.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready);
if (throttle > 1) { const c = await ctx.newCDPSession(page); await c.send('Emulation.setCPUThrottlingRate', { rate: throttle }); }
const rows = [];
for (const dir of ['cc', 'cc2', 'docs']) { const truth = JSON.parse(fs.readFileSync(path.join(here, `data/${dir}/truth.json`)));
  for (const m of truth) { const r = await page.evaluate(u => window.getBlob(u).then(b => window.qualityOnly(b, 1600)), `/data/${dir}/${m.file}`); const t = await page.evaluate(u => window.getBlob(u).then(async b => { const t0 = performance.now(); await window.qualityOnly(b, 1600); return performance.now() - t0; }), `/data/${dir}/${m.file}`);
    rows.push({ dir, file: m.file, kind: m.kind || 'verso', ...r, ms2: Math.round(t) }); } }
const ms = rows.map(r => r.ms + r.decodeMs).sort((a, b) => a - b);
console.log(`throttle x${throttle}: decode+qualidade mediana=${ms[ms.length >> 1]}ms max=${ms[ms.length - 1]}ms (n=${rows.length})`);
if (outf) fs.writeFileSync(outf, JSON.stringify(rows, null, 1)); await b.close(); srv.close();
