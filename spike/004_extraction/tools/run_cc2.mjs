// Casos extra: lados presentes, validade, deteccao de bloqueio (branco, resolucao, expirado, um lado), outro tipo de documento.
import { createRequire } from 'module'; const require = createRequire('/opt/node22/lib/node_modules/');
const { chromium, devices } = require('playwright'); import { serve } from './server.mjs'; import fs from 'fs'; import path from 'path';
const here = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..'); const throttle = Number(process.argv[2] || 1); const outf = process.argv[3];
const srv = await serve(); const b = await chromium.launch(); const ctx = await b.newContext(throttle > 1 ? { ...devices['Pixel 5'] } : {}); const page = await ctx.newPage();
await page.goto('http://localhost:8765/web/ocrtest.html'); await page.waitForFunction(() => window.ready);
if (throttle > 1) { const c = await ctx.newCDPSession(page); await c.send('Emulation.setCPUThrottlingRate', { rate: throttle }); }
await page.evaluate(ms => { window.__MS = ms; return window.initWorker('por', 'none'); }, process.env.MAXSIDE || 1600);
const norm = s => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toUpperCase();
const WORDS = ['CARTAO DE CIDADAO', 'REPUBLICA PORTUGUESA', 'NACIONALIDADE', 'APELIDO', 'NOME', 'DATA DE NASCIMENTO', 'VALIDADE', 'SEXO', 'DOCUMENTO'];
function sides(r) { const t = norm(r.textRaw || ''); const hits = WORDS.filter(w => t.includes(w.replace(/ /g, ' '))).length;
  const hasMrz = !!r.valid; const hasFront = hits >= 3; return { hasMrz, hasFront, hits }; }
function cross(r, truthFront) { if (!r.mrz || !r.mrz.fields || !r.textRaw) return null; const t = norm(r.textRaw).replace(/\s+/g, ' ');
  const nameTokens = norm(r.mrz.fields.name.replace('|', ' ')).split(' ').filter(Boolean); const nameOk = nameTokens.every(x => t.includes(x));
  const [y, m, d] = r.mrz.fields.dob.split('-'); const dobOk = t.includes(`${d} ${m} ${y}`) || t.includes(`${d}${m}${y}`) || t.includes(`${d}.${m}.${y}`) || t.includes(`${d} ${m}${y}`);
  return { nameOk, dobOk }; }
const truth = JSON.parse(fs.readFileSync(path.join(here, 'data/cc2/truth.json'))); const rows = [];
for (const m of truth.filter(m => !process.env.ONLY || m.kind.match(process.env.ONLY))) {
  const r = await page.evaluate(u => window.getBlob(u).then(b => window.readCC(b, { only180: true, withText: true, keepText: true, maxSide: Number(window.__MS || 1600) })), `/data/cc2/${m.file}`);
  const s = sides(r); const x = cross(r); const q = r.q;
  const blank = q.std < 8 && (r.ori.nPts < 300); const lowRes = Math.max(q.srcW, q.srcH) < 700 || Math.min(q.srcW, q.srcH) < 480;
  const expired = r.valid && r.mrz.expired; const row = { file: m.file, kind: m.kind, valid: r.valid, ...s, cross: x, expired, blank, lowRes, q, T: r.T, nif: r.nif && r.nif.nif, nifOk: r.nif ? r.nif.nif === m.nif : null, fieldsOk: r.mrz && m.mrz ? r.mrz.l[0].slice(5, 14) === m.mrz[0].slice(5, 14) && r.mrz.l[1].slice(0, 6) === m.mrz[1].slice(0, 6) && r.mrz.l[1].slice(8, 14) === m.mrz[1].slice(8, 14) : null };
  rows.push(row); console.log(m.file.padEnd(28), m.kind.padEnd(11), `MRZ=${s.hasMrz ? 'S' : 'N'} frente=${s.hasFront ? 'S' : 'N'}(${s.hits}) cross=${x ? (x.nameOk ? 'nome' : '-') + '/' + (x.dobOk ? 'data' : '-') : '-'} exp=${expired ? 'S' : 'N'} branco=${blank ? 'S' : 'N'} lowRes=${lowRes ? 'S' : 'N'} nif=${row.nifOk === null ? '-' : row.nifOk ? 'S' : 'N'} total=${r.T.total}ms std=${q.std} lap90=${q.lapP90} mean=${q.mean}`);
}
if (outf) fs.writeFileSync(outf, JSON.stringify(rows, null, 1)); await b.close(); srv.close();
