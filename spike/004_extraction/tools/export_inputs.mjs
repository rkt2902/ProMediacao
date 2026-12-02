// exporta, para cada imagem do conjunto, as vistas que o pipeline entrega ao OCR (para o teste de CPU lento em Node)
import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const dir = process.argv[2] || 'cc'; const extra = JSON.parse(process.argv[3] || '{}'); const tag = process.argv[4] || dir;
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready); await page.evaluate(() => window.initWorker('por', 'none'));
const out = path.join(here, 'data/ocr_in', tag); fs.mkdirSync(out, { recursive: true });
const truth = JSON.parse(fs.readFileSync(path.join(here, `data/${dir}/truth.json`)));
for (const m of truth) { const r = await page.evaluate(u => window.getBlob(u[0]).then(b => window.readCC(b, { only180: true, exportInputs: true, ...u[1] })), [`/data/${dir}/${m.file}`, extra]);
  if (r.exportedText) fs.writeFileSync(path.join(out, `${m.file.replace('.jpg', '')}_t.png`), Buffer.from(r.exportedText.split(',')[1], 'base64'));
  r.exported.forEach((d, i) => fs.writeFileSync(path.join(out, `${m.file.replace('.jpg', '')}_p${i + 1}.png`), Buffer.from(d.split(',')[1], 'base64'))); console.log(m.file, r.exported.length); }
await b.close(); srv.close();
