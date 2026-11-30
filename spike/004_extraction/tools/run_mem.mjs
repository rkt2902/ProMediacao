import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs'; import { execSync } from 'child_process';
const rss = () => Math.round(Number(execSync("ps -eo rss,args | grep chrome-headless | grep -v grep | awk '{s+=$1} END {print s}'").toString()) / 1024);
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready); console.log('RSS inicial (MB):', rss());
await page.evaluate(() => window.initWorker('por', 'none')); console.log('apos criar worker + modelo:', rss());
for (let i = 0; i < 3; i++) { await page.evaluate(u => window.getBlob(u).then(b => window.readCC(b, { only180: true })), '/data/cc/03_foto_limpa.jpg'); console.log('apos leitura', i + 1, ':', rss()); }
await page.evaluate(() => window.killWorker()); await new Promise(r => setTimeout(r, 1500)); console.log('apos terminar worker:', rss());
await b.close(); srv.close();
