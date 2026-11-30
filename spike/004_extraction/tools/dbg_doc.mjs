import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs';
const [file, kind, optsS] = process.argv.slice(2);
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready); await page.evaluate(() => window.initWorker('por', 'none'));
const r = await page.evaluate(([u, k, o]) => window.getBlob(u).then(b => window.readDoc(b, k, o)), [`/data/docs/${file}`, kind, { keepText: true, ...JSON.parse(optsS || '{}') }]);
console.log(r.text, JSON.stringify(r.parsed), r.ori); await b.close(); srv.close();
