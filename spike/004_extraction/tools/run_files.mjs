import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs';
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage(); page.on('pageerror', e => console.log('PAGEERR', e.message));
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready); await page.evaluate(() => window.initWorker('por', 'none'));
const res = {};
for (const f of ['scan_1pag_frente_verso.pdf', 'scan_2pag.pdf', 'scan_1pag_rot4_ruido.pdf', 'scan_so_verso_180.pdf', 'cc_digital.pdf']) { const r = await page.evaluate(u => window.readPdf(u), `/data/files/${f}`); res[f] = r; console.log(f, JSON.stringify(r)); }
for (const f of ['caderneta.pdf', 'cp_small.pdf']) { const r = await page.evaluate(u => window.readPdf(u), `/data/pdf/${f}`); res[f] = r; console.log(f, JSON.stringify(r)); }
for (const f of ['cc_2imagens.docx', 'so_texto.docx']) { const r = await page.evaluate(u => window.readDocx(u), `/data/files/${f}`); res[f] = r; console.log(f, JSON.stringify(r)); }
fs.writeFileSync('results/files_x1.json', JSON.stringify(res, null, 1)); await b.close(); srv.close();
