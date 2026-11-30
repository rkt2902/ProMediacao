// precisao por campo (certo / errado / vazio) em cartas de conducao e DUA sinteticos
import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const outf = process.argv[2];
const srv = await serve(); const b = await chromium.launch(); const page = await b.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready); await page.evaluate(() => window.initWorker('por', 'none'));
const truth = JSON.parse(fs.readFileSync(path.join(here, 'data/docs/truth.json'))); const iso = s => s.split('.').reverse().join('-');
const norm = s => (s || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toUpperCase().replace(/\s+/g, ' ').trim();
const stats = {}; const rows = []; const mark = (doc, field, got, want) => { const k = doc + '.' + field; stats[k] ||= { certo: 0, errado: 0, vazio: 0 }; const r = got == null || got === '' ? 'vazio' : got === want ? 'certo' : 'errado'; stats[k][r]++; return r; };
const prev = {}; // dob lido na frente da carta (para validar o verso)
for (const m of truth) {
  const kind = m.kind; const r = await page.evaluate(([u, k, o]) => window.getBlob(u).then(b => window.readDoc(b, k, o)), [`/data/docs/${m.file}`, kind, { dob: prev[m.file.replace('_back', '_front')], psm: kind === 'carta_back' ? 6 : Number(process.env.PSM || 3) }]);
  const p = r.parsed; const res = {};
  if (kind === 'carta_front') { prev[m.file] = p.dob; res.sobrenome = mark('carta', 'apelido(1)', p.sur && norm(p.sur), norm(m.sur)); res.nome = mark('carta', 'nome(2)', p.giv && norm(p.giv), norm(m.giv)); res.dob = mark('carta', 'nascimento(3)', p.dob, iso(m.dob));
    res.emissao = mark('carta', 'emissao(4a)', p.issue, iso(m.issue)); res.validade = mark('carta', 'validade(4b)', p.expiry, iso(m.exp)); res.num = mark('carta', 'numero(5)', p.num && p.num.replace(/\s/g, ''), m.num.replace(/\s/g, '')); }
  else if (kind === 'carta_back') { res.catB = mark('carta', 'emissao_cat_B(10)', p.bIssue, iso(m.b)); }
  else { res.plate = mark('dua', 'matricula', p.plate, m.mat); res.make = mark('dua', 'marca', p.make, m.marca); res.model = mark('dua', 'modelo', p.model, m.modelo); res.reg = mark('dua', 'data_1a_matricula', p.firstReg, iso(m.data)); res.vin = mark('dua', 'VIN', p.vin, m.vin); }
  // validacao cruzada com o CC: nome e data de nascimento iguais aos da MRZ
  if (kind === 'carta_front') { const ccName = norm(m.sur + ' ' + m.giv), got = norm((p.sur || '') + ' ' + (p.giv || '')); res.cruzado = p.dob === iso(m.dob) && got === ccName ? 'sobe' : 'nao'; }
  rows.push({ file: m.file, kind, passes: r.passes, ms: r.total, res }); console.log(m.file.padEnd(34), JSON.stringify(res), `passes=${r.passes} ${r.total}ms`);
}
console.log('\nPRECISAO POR CAMPO'); for (const [k, v] of Object.entries(stats)) { const n = v.certo + v.errado + v.vazio; console.log(k.padEnd(28), `certo ${v.certo}/${n}  errado ${v.errado}  vazio ${v.vazio}`); }
if (outf) fs.writeFileSync(outf, JSON.stringify({ stats, rows }, null, 1)); await b.close(); srv.close();
