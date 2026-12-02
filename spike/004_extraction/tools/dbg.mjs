import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs';
const [file, optsS] = process.argv.slice(2); const opts = { debug: true, ...JSON.parse(optsS || '{}') };
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready);
await page.evaluate(l => window.initWorker(l, 'none'), opts.lang || 'por');
const r = await page.evaluate(([u, o]) => window.getBlob(u).then(b => window.readCC(b, o)), [`/data/cc/${file}`, opts]);
console.log(JSON.stringify({ ori: r.ori, tries: r.tries, T: r.T }, null, 1)); await b.close(); srv.close();
