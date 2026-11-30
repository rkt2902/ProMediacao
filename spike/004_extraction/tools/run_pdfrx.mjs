import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import http from 'http'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const web = path.join(here, 'pdfrx_probe/build/web');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.pdf': 'application/pdf' };
const srv = http.createServer((q, r) => { let p = decodeURIComponent(q.url.split('?')[0]); if (p === '/') p = '/index.html';
  const f = p.startsWith('/data/') ? path.join(here, p) : path.join(web, p); if (!fs.existsSync(f) || fs.statSync(f).isDirectory()) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { 'content-type': types[path.extname(f)] || 'application/octet-stream' }); fs.createReadStream(f).pipe(r); }).listen(8766);
const throttle = Number(process.argv[2] || 1);
const b = await chromium.launch({ headless: true }); const ctx = await b.newContext(); const page = await ctx.newPage();
page.on('console', m => { if (!m.text().startsWith('RESULT')) console.log('CONSOLE', m.text().slice(0,200)); }); page.on('pageerror', e => console.log('PAGEERR', e.message.slice(0,300))); const ext = new Set(); page.on('request', r => { if (!r.url().startsWith('http://localhost')) ext.add(new URL(r.url()).host); });
if (throttle > 1) { const c = await ctx.newCDPSession(page); await c.send('Emulation.setCPUThrottlingRate', { rate: throttle }); }
const done = new Promise(res => page.on('console', m => { const t = m.text(); if (t.startsWith('RESULT')) { if (t.includes('DONE')) res(); else { const j = JSON.parse(t.slice(7)); console.log(j.file, 'run' + j.run, `MB=${(j.bytes / 1e6).toFixed(1)} pag=${j.pages} open=${j.openMs}ms texto=${j.textMs}ms frag=${j.fragments} acentos=${j.accents}`, j.run === 1 && j.sample ? JSON.stringify([j.sample, j.box]) : ''); } } }));
await page.goto('http://localhost:8766/'); await Promise.race([done, new Promise(r => setTimeout(r, 40000))]);
console.log('hosts externos:', [...ext]); await b.close(); srv.close();
