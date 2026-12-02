import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs';
const throttle = Number(process.argv[2] || 1);
const srv = await serve();
const b = await chromium.launch({ headless: true });
const ctx = await b.newContext(); const page = await ctx.newPage();
const reqs = []; page.on('request', r => reqs.push(r.url()));
await page.goto('http://localhost:8765/web/pdftest.html'); await page.waitForFunction(() => window.ready);
if (throttle > 1) { const c = await ctx.newCDPSession(page); await c.send('Emulation.setCPUThrottlingRate', { rate: throttle }); }
for (const f of ['caderneta', 'cp_small', 'cp_1mb', 'cp_10mb']) {
  for (let i = 0; i < 3; i++) {
    const r = await page.evaluate(u => window.runPdf(u), `/data/pdf/${f}.pdf`);
    if (i === 0 && f !== 'cp_10mb') console.log(f, 'campos:', JSON.stringify(r.fields), JSON.stringify(r.boxes.capEdificio), r.euro, r.hasAccents);
    console.log(f, `run${i + 1}`, `MB=${(r.bytes / 1e6).toFixed(1)} pag=${r.pages} open=${r.openMs}ms texto=${r.textMs}ms total=${r.totalMs}ms longtask=${r.maxLongTaskMs}ms gap=${r.maxFrameGapMs}ms heap=${r.heapMB}MB`);
  }
}
console.log('pedidos externos:', reqs.filter(u => !u.startsWith('http://localhost')).length);
await b.close(); srv.close();
