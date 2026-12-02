// Medição do motor de leitura num build web (tarefa 2b), como no spike.
// Uso:
//   node run_bench.mjs <build> <dados> <saida.json> [full|client|calib] [cpu]
//   <build>: saída de `flutter build web -t .../bench_main.dart -o <build> --no-web-resources-cdn`
//   <dados>: pasta `data/` dos geradores do spike (cc, cc2, docs, files, pdf). Sintéticos.
//   cpu: corre o Chrome num só núcleo com 3 processos a competir (HOGS=n), um
//        proxy de telemóvel ~4x mais lento que também abranda os Web Workers (o
//        throttling do CDP não os abranda). Não é um telemóvel real.
// Regista todos os pedidos de rede: tem de haver 0 fora de localhost.
import { execSync } from 'child_process';
import fs from 'fs';
import { createRequire } from 'module';
import os from 'os';
import path from 'path';
import { serve } from './server.mjs';

const require = createRequire(path.join(execSync('npm root -g').toString().trim(), '/'));
const { chromium } = require('playwright');

const [build, data, outFile, mode = 'full', cpu = ''] = process.argv.slice(2);
const chrome = process.env.CHROME || '/usr/bin/google-chrome';
const log = [];
const srv = await serve({ root: path.resolve(build), data: path.resolve(data), log });

let exe = chrome;
if (cpu === 'cpu') {
  // Proxy de telemóvel: o Chrome e HOGS processos ocupados no mesmo núcleo e
  // na mesma sessão (o escalonador reparte por sessão; com 3, um ciclo num
  // Web Worker fica ~4x mais lento, medido em `calibWorkerMs`).
  const core = String(os.cpus().length - 1);
  const n = Number(process.env.HOGS || 3);
  exe = path.join(os.tmpdir(), 'pm-bench-chrome.sh');
  fs.writeFileSync(exe, `#!/bin/sh\nfor i in $(seq ${n}); do taskset -c ${core} ${process.execPath} -e "/*pm-bench-hog*/for(;;){}" >/dev/null 2>&1 & done\nexec taskset -c ${core} ${chrome} "$@"\n`, { mode: 0o755 });
}

const browser = await chromium.launch({ executablePath: exe });
const ctx = await browser.newContext();
const page = await ctx.newPage();
const external = [];
const requests = [];
page.on('request', (r) => {
  const u = r.url();
  if (!u.startsWith('http://localhost:8765') && !u.startsWith('data:') && !u.startsWith('blob:')) external.push(u);
  requests.push({ u: u.replace('http://localhost:8765', ''), t: Date.now() });
});
page.on('pageerror', (e) => console.log('pageerror', e.message));

const t0 = Date.now();
await page.goto('http://localhost:8765/');
await page.waitForFunction(() => window.pmReady === true, null, { timeout: 60000 });
const startup = { ms: Date.now() - t0, extractionRequests: requests.filter((r) => r.u.startsWith('/extraction/')).length };

// Calibração: o mesmo ciclo num Web Worker (onde corre o OCR).
const calib = await page.evaluate(async () => {
  const src = 'onmessage=()=>{const t=performance.now();let x=0;for(let i=0;i<3e8;i++)x=(x+i)%1000003;postMessage(performance.now()-t)}';
  const w = new Worker(URL.createObjectURL(new Blob([src], { type: 'text/javascript' })));
  const ms = await new Promise((r) => { w.onmessage = (e) => r(e.data); w.postMessage(0); });
  w.terminate();
  return Math.round(ms);
});

// Tarefas longas e maior intervalo entre frames na thread da interface.
await page.evaluate(() => {
  window.__lt = 0; window.__gap = 0;
  try { new PerformanceObserver((l) => l.getEntries().forEach((e) => { window.__lt = Math.max(window.__lt, e.duration); })).observe({ entryTypes: ['longtask'] }); } catch (_) {}
  let last = performance.now();
  const tick = () => { const n = performance.now(); window.__gap = Math.max(window.__gap, n - last); last = n; requestAnimationFrame(tick); };
  requestAnimationFrame(tick);
});

async function run(q) {
  await page.evaluate(() => { window.__lt = 0; window.__gap = 0; });
  const r = JSON.parse(await page.evaluate((s) => window.pmBench(s), JSON.stringify(q)));
  const ui = await page.evaluate(() => ({ longTask: Math.round(window.__lt), frameGap: Math.round(window.__gap) }));
  return { ...r, ...ui };
}

function rss() {
  try {
    const out = execSync("ps -eo rss,args | grep -E 'chrome' | grep -v grep | awk '{s+=$1} END {print s}'").toString().trim();
    return Math.round(Number(out) / 1024);
  } catch (_) { return null; }
}

const truth = (d) => JSON.parse(fs.readFileSync(path.join(data, d, 'truth.json')));
const mrzTruth = (m) => ({ doc: m[0].slice(5, 14).replace(/</g, ''), dob: m[1].slice(0, 6), exp: m[1].slice(8, 14) });
const ddmmyyyy = (yymmdd, century) => `${yymmdd.slice(4, 6)}/${yymmdd.slice(2, 4)}/${century}${yymmdd.slice(0, 2)}`;
function ccFieldsOk(r, m) {
  if (!m || !r.fields) return null;
  const t = mrzTruth(m);
  const vals = Object.values(r.fields).map((f) => f.v);
  const dobC = Number(t.dob.slice(0, 2)) > 30 ? '19' : '20';
  return vals.includes(t.doc) && vals.includes(ddmmyyyy(t.dob, dobC)) && vals.includes(ddmmyyyy(t.exp, '20'));
}
function wrongCc(r, m) {
  // Campo errado = MRZ validada mas valores diferentes do gerado.
  if (!m || !r.cc || !r.cc.mrzValid) return false;
  return !ccFieldsOk(r, m);
}

const out = { mode, cpu: cpu === 'cpu', calibWorkerMs: calib, startup };
const memBefore = rss();

if (mode === 'full') {
  // 1. PDF com texto
  out.pdf = [];
  for (const f of ['caderneta.pdf', 'cp_small.pdf', 'cp_1mb.pdf', 'cp_10mb.pdf']) {
    const size = fs.statSync(path.join(data, 'pdf', f)).size;
    for (let i = 0; i < 3; i++) {
      const r = await run({ op: 'read', url: `/data/pdf/${f}`, mime: 'application/pdf', key: `${f}-${i}` });
      out.pdf.push({ f, size, ms: r.ms, docType: r.docType, status: r.status, fields: Object.keys(r.fields).length, coverages: r.coverages, longTask: r.longTask, frameGap: r.frameGap });
    }
  }
  const memAfterPdf = rss();

  // 2. CC no mediador (20 imagens)
  out.ccMediator = [];
  for (const m of truth('cc')) {
    const r = await run({ op: 'read', url: `/data/cc/${m.file}`, mime: 'image/jpeg', hint: 'cc' });
    out.ccMediator.push({ file: m.file, ms: r.ms, mrzValid: !!(r.cc && r.cc.mrzValid), fieldsOk: ccFieldsOk(r, m.mrz), wrong: wrongCc(r, m.mrz), nif: (r.fields['tomador.nif'] || {}).v === m.nif ? 'certo' : (r.fields['tomador.nif'] ? 'errado' : 'vazio'), angle: r.angles['1'], status: r.status, longTask: r.longTask, frameGap: r.frameGap, warnings: r.warnings });
  }
  const memAfterOcr = rss();
  await run({ op: 'dispose' });
  await new Promise((r) => setTimeout(r, 2000));
  out.memoryMb = { before: memBefore, afterPdf: memAfterPdf, afterOcr: memAfterOcr, afterDispose: rss() };

  // 3. Cache: a mesma leitura outra vez
  const a = await run({ op: 'read', url: '/data/cc/01_scan_300dpi.jpg', mime: 'image/jpeg', key: 'cache' });
  const b = await run({ op: 'read', url: '/data/cc/01_scan_300dpi.jpg', mime: 'image/jpeg', key: 'cache' });
  const c = await run({ op: 'read', url: '/data/cc/01_scan_300dpi.jpg', mime: 'image/jpeg', key: 'cache', refresh: true });
  out.cache = { first: a.ms, second: b.ms, secondFromCache: b.fromCache, refresh: c.ms, refreshFromCache: c.fromCache };

  // 4. Carta e DUA em foto
  out.docs = [];
  for (const m of truth('docs')) {
    // O item dá a pista do tipo (só usada se o texto não chega, 4.24).
    const hint = m.kind === 'dua' ? 'dua' : 'cartaConducao';
    const r = await run({ op: 'read', url: `/data/docs/${m.file}`, mime: 'image/jpeg', hint });
    const exp = {
      carta_front: { 'tomador.data_nascimento': m.dob.replace(/\./g, '/'), 'carta.validade': m.exp.replace(/\./g, '/') },
      carta_back: { 'carta.data_categoria_b': m.b.replace(/\./g, '/') },
      dua: { 'veiculo.matricula': m.mat, 'veiculo.data_matricula': m.data.replace(/\./g, '/') },
    }[m.kind];
    const res = {};
    // "errado" = valor dado como válido e diferente do gerado; "invalido" =
    // lido mas recusado pelo formato (fica candidato inválido, não se aceita).
    for (const [k, want] of Object.entries(exp)) {
      const f = r.fields[k];
      res[k] = !f ? 'vazio' : f.v === want ? 'certo' : f.valid ? `errado(${f.v})` : `invalido(${f.v})`;
    }
    out.docs.push({ file: m.file, kind: m.kind, docType: r.docType, ms: r.ms, res, warnings: r.warnings });
  }

  // 5. Mais formatos: PDF digitalizado, PDF digital do CC, Word
  out.files = [];
  for (const f of ['scan_1pag_frente_verso.pdf', 'scan_2pag.pdf', 'scan_1pag_rot4_ruido.pdf', 'scan_so_verso_180.pdf', 'cc_digital.pdf']) {
    const r = await run({ op: 'read', url: `/data/files/${f}`, mime: 'application/pdf', hint: 'cc' });
    const cl = await run({ op: 'client', url: `/data/files/${f}`, mime: 'application/pdf', expected: 'cc', key: `cl-${f}` });
    out.files.push({ f, read: { ms: r.ms, docType: r.docType, status: r.status, mrzValid: !!(r.cc && r.cc.mrzValid), nif: (r.fields['tomador.nif'] || {}).v, frontFields: r.cc && r.cc.frontFields, angles: r.angles }, client: { ms: cl.ms, quickMs: cl.quickMs, issues: cl.issues, completed: cl.completed, sidesReliable: cl.sidesReliable } });
  }
  for (const f of ['cc_2imagens.docx', 'so_texto.docx']) {
    const r = await run({ op: 'word', url: `/data/files/${f}`, mime: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' });
    out.files.push({ f, word: r });
  }
  const r404 = await run({ op: 'render', url: '/data/pdf/cp_small.pdf', mime: 'application/pdf', page: 1 });
  out.render = { ms: r404.ms, w: r404.w, h: r404.h, jpegKB: Math.round((r404.jpeg || 0) / 1024) };
  await run({ op: 'dispose' });
}

// 6. Cliente: verificação rápida (qualidade) em todas as imagens
if (mode !== 'calib') {
out.quality = [];
for (const d of ['cc', 'cc2', 'docs']) {
  for (const m of truth(d)) {
    const r = await run({ op: 'quick', url: `/data/${d}/${m.file}`, mime: 'image/jpeg', key: `q-${d}-${m.file}` });
    out.quality.push({ d, file: m.file, kind: m.kind || m.desc, issues: r.issues, ms: r.ms, longTask: r.longTask });
  }
}

// 7. Cliente: fluxo do CC (rápida + pesada) no item CC
out.ccClient = [];
for (const d of ['cc', 'cc2']) {
  for (const m of truth(d)) {
    const r = await run({ op: 'client', url: `/data/${d}/${m.file}`, mime: 'image/jpeg', expected: 'cc', key: `c-${d}-${m.file}` });
    const rd = r.reading || {};
    out.ccClient.push({ d, file: m.file, kind: m.kind || 'verso', ms: r.ms, quickMs: r.quickMs, issues: r.issues, completed: r.completed, sidesReliable: r.sidesReliable, cc: rd.cc || null, wrong: wrongCc(rd, m.mrz), longTask: r.longTask });
  }
}
await run({ op: 'dispose' });

// 8. Cliente, só a MRZ na faixa de baixo (como o spike mediu o 1.º tempo)
out.ccClientMrz = [];
for (const m of truth('cc')) {
  const r = await run({ op: 'mrz', url: `/data/cc/${m.file}`, mime: 'image/jpeg', expected: 'cc', key: `m-${m.file}` });
  out.ccClientMrz.push({ file: m.file, ms: r.ms, mrzValid: !!(r.reading && r.reading.cc && r.reading.cc.mrzValid), completed: r.completed });
}
await run({ op: 'dispose' });
}

out.network = { external, extractionFiles: [...new Set(requests.filter((r) => r.u.startsWith('/extraction/')).map((r) => r.u))], bytes: log.filter((l) => l.p.startsWith('/extraction/')).reduce((a, l) => a + l.bytes, 0) };
fs.writeFileSync(outFile, JSON.stringify(out, null, 1));
await browser.close();
srv.close();
if (cpu === 'cpu') { try { execSync("pkill -f 'pm-bench-hog'"); } catch (_) { /* já terminados */ } }
console.log(`ok ${outFile} externos=${external.length} calib=${calib}ms`);
