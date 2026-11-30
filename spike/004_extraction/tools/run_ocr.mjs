// uso: node run_ocr.mjs [throttle] [mobile 0|1] [opcoes JSON] [ficheiro de saida]
import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium, devices } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..');
const throttle = Number(process.argv[2] || 1), mobile = process.argv[3] === '1'; const opts = JSON.parse(process.argv[4] || '{}'); const outf = process.argv[5];
const lang = opts.lang || 'por'; const only = opts.only; const dir = opts.dir || 'cc';
const srv = await serve(); const b = await chromium.launch({ headless: true });
const ctx = await b.newContext(mobile ? { ...devices['Pixel 5'] } : {}); const page = await ctx.newPage();
const reqs = []; page.on('request', r => reqs.push(r.url())); page.on('pageerror', e => console.log('PAGEERR', e.message));
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready);
const cdp = await ctx.newCDPSession(page); if (throttle > 1) await cdp.send('Emulation.setCPUThrottlingRate', { rate: throttle });
const loadMs = await page.evaluate(l => window.initWorker(l, 'none'), lang);
console.log(`worker+modelo carregado em ${loadMs} ms (cpu x${throttle}${mobile ? ', viewport movel' : ''})`);
const truth = JSON.parse(fs.readFileSync(path.join(here, `data/${dir}/truth.json`)));
const rows = []; let ok = 0, tot = 0; let nameOkN = 0;
for (const m of truth) {
  if (only && !m.file.match(only)) continue;
  const r = await page.evaluate(([u, o]) => window.getBlob(u).then(b => window.readCC(b, o)), [`/data/${dir}/${m.file}`, opts]);
  const tf = m.mrz ? { doc: m.mrz[0].slice(5, 14), dob: m.mrz[1].slice(0, 6), exp: m.mrz[1].slice(8, 14), name: m.mrz[2].replace(/<<+/, '|').replace(/</g, ' ').trim() } : null;
  const rf = r.mrz && r.mrz.fields ? { doc: r.mrz.l[0].slice(5, 14), dob: r.mrz.l[1].slice(0, 6), exp: r.mrz.l[1].slice(8, 14), name: r.mrz.fields.name } : null;
  const fieldsOk = !!(rf && tf && rf.doc === tf.doc && rf.dob === tf.dob && rf.exp === tf.exp);
  const nameOk = !!(rf && tf && rf.name === tf.name);
  const exact = fieldsOk && nameOk;
  const nifOk = r.nif && m.nif ? r.nif.nif === m.nif : null;
  tot++; if (r.valid && fieldsOk) ok++; if (r.valid && !fieldsOk) console.log('  FALSO POSITIVO de validacao');
  rows.push({ file: m.file, kind: m.kind, desc: m.desc, valid: r.valid, fieldsOk, nameOk, nifOk, ori: r.ori, deg: r.deg, passes: r.passes, T: r.T, q: r.q, nif: r.nif, front: r.front, mrzScore: r.mrz && r.mrz.score, strict: r.mrz && r.mrz.strict, expired: r.mrz && r.mrz.expired });
  console.log(m.file.padEnd(26), `MRZ valida=${r.valid ? 'S' : 'N'} campos=${fieldsOk ? 'S' : 'N'} nome=${nameOk ? 'S' : 'N'} strict=${r.mrz && r.mrz.strict ? 'S' : 'N'} score=${r.mrz ? r.mrz.score : '-'} nif=${nifOk === null ? '-' : nifOk ? 'S' : 'N'} rot90=${r.ori.rot90 ? 1 : 0} skew=${r.ori.skew} passes=${r.passes} total=${r.T.total}ms (ocr=${r.T.mrzOcr} txt=${r.T.text} orient=${r.T.orient})`);
}
nameOkN = rows.filter(r => r.valid && r.nameOk).length; console.log(`nome MRZ exato nas validadas: ${nameOkN}`); console.log(`MRZ lidas e validadas: ${ok}/${tot} = ${(100 * ok / tot).toFixed(0)}%`);
const external = reqs.filter(u => !u.startsWith('http://localhost')); console.log('pedidos externos:', external.length, external.slice(0, 3));
console.log('ficheiros de modelo/core pedidos:', [...new Set(reqs.filter(u => /traineddata|wasm|worker/.test(u)).map(u => u.replace('http://localhost:8765', '')))].join(', '));
if (outf) fs.writeFileSync(outf, JSON.stringify({ loadMs, throttle, mobile, opts, rows }, null, 1));
await b.close(); srv.close();
