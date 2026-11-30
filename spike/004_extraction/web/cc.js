// Biblioteca do spike: qualidade, orientacao, MRZ TD1, NIF. Tudo em memoria, no navegador. Descartavel.
export const now = () => performance.now();

export async function toCanvas(src, maxSide = 1600) {
  const bmp = await createImageBitmap(src);
  const s = Math.min(1, maxSide / Math.max(bmp.width, bmp.height));
  const c = document.createElement('canvas'); c.width = Math.round(bmp.width * s); c.height = Math.round(bmp.height * s);
  c.getContext('2d').drawImage(bmp, 0, 0, c.width, c.height);
  const info = { srcW: bmp.width, srcH: bmp.height }; bmp.close(); return { canvas: c, info };
}
export function gray(c) {
  const { width: w, height: h } = c; const d = c.getContext('2d').getImageData(0, 0, w, h).data; const g = new Uint8Array(w * h);
  for (let i = 0, j = 0; j < g.length; i += 4, j++) g[j] = (d[i] * 77 + d[i + 1] * 150 + d[i + 2] * 29) >> 8;
  return { g, w, h };
}
function resizeGray(c, target) {
  const s = Math.min(1, target / Math.max(c.width, c.height)); const t = document.createElement('canvas');
  t.width = Math.max(1, Math.round(c.width * s)); t.height = Math.max(1, Math.round(c.height * s));
  t.getContext('2d').drawImage(c, 0, 0, t.width, t.height); return gray(t);
}

// ---------- verificacoes de qualidade (sem OCR) ----------
export function quality(canvas, srcW, srcH) {
  const t0 = now(); const { g, w, h } = resizeGray(canvas, 800);
  let sum = 0, dark = 0, bright = 0; for (const v of g) { sum += v; if (v < 40) dark++; if (v > 230) bright++; }
  const n = g.length, mean = sum / n; let sq = 0; for (const v of g) sq += (v - mean) ** 2; const std = Math.sqrt(sq / n);
  // variancia do Laplaciano por blocos 32x32; usa-se o percentil 90 (o cartao tem blocos com texto, o fundo nao)
  const T = 32, vars = [];
  for (let by = 1; by + T < h - 1; by += T) for (let bx = 1; bx + T < w - 1; bx += T) {
    let s = 0, s2 = 0, k = 0;
    for (let y = by; y < by + T; y++) for (let x = bx; x < bx + T; x++) {
      const i = y * w + x, l = 4 * g[i] - g[i - 1] - g[i + 1] - g[i - w] - g[i + w]; s += l; s2 += l * l; k++;
    }
    vars.push(s2 / k - (s / k) ** 2);
  }
  vars.sort((a, b) => a - b); const p90 = vars[Math.floor(vars.length * 0.9)] || 0, max = vars[vars.length - 1] || 0;
  return { srcW, srcH, mean: +mean.toFixed(1), std: +std.toFixed(1), pDark: +(dark / n).toFixed(3), pBright: +(bright / n).toFixed(3), lapP90: +p90.toFixed(0), lapMax: +max.toFixed(0), ms: +(now() - t0).toFixed(1) };
}

// ---------- orientacao e inclinacao por projecao de pixels escuros ----------
function darkPoints(c, target = 480) {
  const { g, w, h } = resizeGray(c, target); const pts = [];
  // limiar local: pixel mais escuro que a media da vizinhanca (caixa 15x15 via integral)
  const I = new Float64Array((w + 1) * (h + 1));
  for (let y = 0; y < h; y++) { let r = 0; for (let x = 0; x < w; x++) { r += g[y * w + x]; I[(y + 1) * (w + 1) + x + 1] = I[y * (w + 1) + x + 1] + r; } }
  const R = 7;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
    const x0 = Math.max(0, x - R), x1 = Math.min(w, x + R + 1), y0 = Math.max(0, y - R), y1 = Math.min(h, y + R + 1);
    const a = (I[y1 * (w + 1) + x1] - I[y0 * (w + 1) + x1] - I[y1 * (w + 1) + x0] + I[y0 * (w + 1) + x0]) / ((x1 - x0) * (y1 - y0));
    if (g[y * w + x] < a - 25) pts.push(x, y);
  }
  return { pts, w, h };
}
function profileScore(pts, w, h, angDeg, vertical = false) {
  const a = angDeg * Math.PI / 180, ca = Math.cos(a), sa = Math.sin(a), bins = new Float64Array(h + w + 2); const cx = w / 2, cy = h / 2;
  for (let i = 0; i < pts.length; i += 2) {
    const x = pts[i] - cx, y = pts[i + 1] - cy; const v = vertical ? (x * ca + y * sa) : (-x * sa + y * ca);
    bins[Math.max(0, Math.min(bins.length - 1, Math.round(v + (h + w) / 2)))]++;
  }
  let m = 0; for (const b of bins) m += b; m /= bins.length; let s = 0; for (const b of bins) s += (b - m) ** 2; return s / bins.length;
}
export function orientation(canvas) {
  const t0 = now(); const { pts, w, h } = darkPoints(canvas);
  const horiz = Math.max(...[-2, 0, 2].map(a => profileScore(pts, w, h, a, false)));
  const vert = Math.max(...[-2, 0, 2].map(a => profileScore(pts, w, h, a, true)));
  const rot90 = vert > horiz * 1.0;           // texto vertical -> rodar 90
  // angulo de inclinacao (depois de aplicar rot90, as coordenadas trocam)
  let best = 0, bs = -1; const P = pts.slice();
  if (rot90) for (let i = 0; i < P.length; i += 2) { const x = P[i], y = P[i + 1]; P[i] = h - y; P[i + 1] = x; }
  const W = rot90 ? h : w, H = rot90 ? w : h;
  for (let a = -20; a <= 20; a += 1) { const s = profileScore(P, W, H, a, false); if (s > bs) { bs = s; best = a; } }
  for (let a = best - 0.8; a <= best + 0.8; a += 0.2) { const s = profileScore(P, W, H, a, false); if (s > bs) { bs = s; best = a; } }
  return { rot90, skew: +best.toFixed(1), ratio: +(Math.max(horiz, vert) / Math.min(horiz, vert)).toFixed(2), ms: +(now() - t0).toFixed(1), nPts: pts.length / 2 };
}
export function rotateCanvas(c, deg, fill = '#fff') {
  const a = deg * Math.PI / 180, w = c.width, h = c.height, ca = Math.abs(Math.cos(a)), sa = Math.abs(Math.sin(a));
  const W = Math.round(w * ca + h * sa), H = Math.round(w * sa + h * ca); const o = document.createElement('canvas'); o.width = W; o.height = H;
  const x = o.getContext('2d'); x.fillStyle = fill; x.fillRect(0, 0, W, H); x.translate(W / 2, H / 2); x.rotate(a); x.drawImage(c, -w / 2, -h / 2); return o;
}
export function crop(c, fy0, fy1) {
  const y0 = Math.round(c.height * fy0), hh = Math.round(c.height * (fy1 - fy0)); const o = document.createElement('canvas'); o.width = c.width; o.height = hh;
  o.getContext('2d').drawImage(c, 0, y0, c.width, hh, 0, 0, c.width, hh); return o;
}

// ---------- MRZ TD1 ----------
const W731 = [7, 3, 1];
export const cd = s => { let t = 0; for (let i = 0; i < s.length; i++) { const ch = s[i]; const v = ch >= '0' && ch <= '9' ? +ch : ch >= 'A' && ch <= 'Z' ? ch.charCodeAt(0) - 55 : 0; t += v * W731[i % 3]; } return String(t % 10); };
const D = { O: '0', Q: '0', D: '0', I: '1', L: '1', Z: '2', S: '5', B: '8', G: '6', T: '7', A: '4', E: '3', H: '4', U: '0', C: '0' }, A = { 0: 'O', 1: 'I', 2: 'Z', 5: 'S', 8: 'B', 6: 'G' };
const toDigit = ch => (ch in D ? D[ch] : ch), toAlpha = ch => (ch in A ? A[ch] : ch);
const clean = s => s.toUpperCase().replace(/[«‹]/g, '<').replace(/[^A-Z0-9<]/g, '');
export function parseTD1(lines) {
  const cands = lines.map(clean).filter(l => l.length >= 26 && l.length <= 34);
  const fix = (l, n = 30) => l.length === n ? l : l.length > n ? l.slice(0, n) : l.padEnd(n, '<');
  let best = null;
  for (const l1r of cands) for (const l2r of cands) for (const l3r of cands) {
    if (l1r === l2r || l2r === l3r || l1r === l3r) continue;
    if (!/^[I1L][A-Z<]/.test(l1r) || !l3r.includes('<')) continue;
    let l1 = fix(l1r), l2 = fix(l2r), l3 = fix(l3r);
    // correcoes por posicao
    const a1 = l1.split(''); for (const i of [9, 10, 11, 12, 13, 14].filter(i => i > 13)) a1[i] = toDigit(a1[i]); for (let i = 5; i < 14; i++) a1[i] = a1[i]; l1 = a1.join('');
    const a2 = l2.split(''); for (const i of [0, 1, 2, 3, 4, 5, 6, 8, 9, 10, 11, 12, 13, 14, 29]) a2[i] = toDigit(a2[i]); for (const i of [15, 16, 17]) a2[i] = toAlpha(a2[i]); l2 = a2.join('');
    l3 = l3.split('').map(ch => (ch >= '0' && ch <= '9' ? toAlpha(ch) : ch)).join('');
    const doc = l1.slice(5, 14), okDoc = cd(doc) === l1[14], okDob = cd(l2.slice(0, 6)) === l2[6], okExp = cd(l2.slice(8, 14)) === l2[14];
    const okAll = cd(l1.slice(5, 30) + l2.slice(0, 7) + l2.slice(8, 15) + l2.slice(18, 29)) === l2[29];
    const score = 2 * (okDoc + okDob + okExp) + okAll;
    if (!best || score > best.score) best = { score, l1, l2, l3, okDoc, okDob, okExp, okAll };
  }
  if (!best) return null;
  best.strict = best.okDoc && best.okDob && best.okExp && best.okAll; best.valid = best.okDoc && best.okDob && best.okExp;
  if (best.valid) {
    const yy = +best.l2.slice(0, 2), ey = +best.l2.slice(8, 10); const curYY = new Date().getFullYear() % 100;
    const dob = `${yy > curYY ? 1900 + yy : 2000 + yy}-${best.l2.slice(2, 4)}-${best.l2.slice(4, 6)}`;
    const exp = `${2000 + ey}-${best.l2.slice(10, 12)}-${best.l2.slice(12, 14)}`;
    best.fields = { doc: best.l1.slice(5, 14).replace(/</g, ''), dob, expiry: exp, sex: best.l2[7], nat: best.l2.slice(15, 18), name: best.l3.replace(/<<+/, '|').replace(/</g, ' ').trim() };
    best.expired = new Date(exp) < new Date();
  }
  return best;
}
export function nifFromText(t) {
  const ok = n => { if (!/^[1-9]\d{8}$/.test(n)) return false; let s = 0; for (let i = 0; i < 8; i++) s += +n[i] * (9 - i); const c = 11 - s % 11; return +n[8] === (c >= 10 ? 0 : c); };
  const m = [...t.matchAll(/(?<![\d])(\d{3}\s?\d{3}\s?\d{3})(?![\d])/g)].map(x => x[1].replace(/\s/g, ''));
  const labeled = t.match(/Fiscal[\s\S]{0,40}?(\d{3}\s?\d{3}\s?\d{3})/i);
  const cand = labeled ? labeled[1].replace(/\s/g, '') : null;
  if (cand && ok(cand)) return { nif: cand, labeled: true };
  const v = m.find(ok); return v ? { nif: v, labeled: false } : null;
}
export const FRONT_WORDS = /(CART[ÃA]O\s+DE\s+CIDAD|PORTUGUESA|REP[ÚU]BLICA|NACIONALIDADE|APELIDO|DATA\s+DE\s+NASCIMENTO|VALIDADE)/i;

// ---------- carta de conducao e DUA (sem MRZ: ancoras + validacao) ----------
const fixDigits = s => s.replace(/[Oo]/g, '0').replace(/[Il|]/g, '1').replace(/S/g, '5').replace(/B/g, '8');
export function findDate(s) {
  const m = s.match(/(\d[\dOIlSB]?)\s?[.\-/ ]\s?(\d[\dOIlSB]?)\s?[.\-/ ]\s?((?:19|20)[\dOIlSB]{2})/); if (!m) return null;
  const [d, mo, y] = [fixDigits(m[1]), fixDigits(m[2]), fixDigits(m[3])].map(Number); const dt = new Date(Date.UTC(y, mo - 1, d));
  if (!(mo >= 1 && mo <= 12 && d >= 1 && dt.getUTCDate() === d && y >= 1900 && y <= 2100)) return null; return `${y}-${String(mo).padStart(2, '0')}-${String(d).padStart(2, '0')}`;
}
const U = s => s.normalize('NFD').replace(/[̀-ͯ]/g, '').toUpperCase();
export function findDates(s) {
  const out = []; const re = /(\d[\dOIlSB]?)\s?[.\-/ ]\s?(\d[\dOIlSB]?)\s?[.\-/ ]\s?((?:19|20)[\dOIlSB]{2})/g; let m;
  while ((m = re.exec(s))) { const d = findDate(m[0]); if (d) out.push({ d, i: m.index }); } return out;
}
const NAME = /^[A-ZÀ-Ý][A-ZÀ-Ý \-']{1,}$/;
export function parseCartaFront(text) {
  const out = { anchors: 0 }; const lines = text.split('\n').map(s => s.trim()).filter(Boolean).filter(l => !/CARTA|LICENCE|DRIVING/i.test(l));
  // 1) ancoras numeradas (1. 2. 3. 4a. 4b. 5.) em qualquer posicao da linha
  for (const l of lines) {
    let m;
    if ((m = l.match(/^1\s?[.)]\s*(.+)$/)) && NAME.test(U(m[1]).trim())) { out.sur = m[1].trim(); out.anchors++; }
    else if ((m = l.match(/^2\s?[.)]\s*(.+)$/)) && NAME.test(U(m[1]).trim())) { out.giv = m[1].trim(); out.anchors++; }
    else if ((m = l.match(/^3\s?[.)]\s*(.+)$/))) { const d = findDate(m[1]); if (d) { out.dob = d; out.anchors++; } }
    const a = l.match(/4\s?a\s?[.)]?\s*(\d[^a-zA-Z]{6,12}\d)/i); if (a && findDate(a[1])) { out.issue = findDate(a[1]); out.anchors++; }
    const b = l.match(/4\s?b\s?[.)]?\s*(\d[^a-zA-Z]{6,12}\d)/i); if (b && findDate(b[1])) { out.expiry = findDate(b[1]); out.anchors++; }
    const n = l.match(/(?:^|\s|5\s?[.)]\s*)([A-Z]{1,2})\s?-\s?(\d{6,7})\s?(\d)?\s*$/); if (n && !out.num) { out.num = `${n[1]}-${n[2]}${n[3] ? ' ' + n[3] : ''}`; out.anchors++; }
  }
  // 2) sem numeros (o OCR perde-os com frequencia): ordem 1,2,3 antes da 1.a data; marcado como inferido
  if (!out.dob) { const i = lines.findIndex(l => /^\D*\d{2}[.\s/]\d{2}[.\s/](19|20)\d{2}/.test(l.replace(/^3\s?[.)]\s*/, ''))); 
    if (i >= 2 && NAME.test(U(lines[i - 1])) && NAME.test(U(lines[i - 2]))) { const d = findDate(lines[i]); if (d) { out.dob = d; out.sur ||= lines[i - 2]; out.giv ||= lines[i - 1]; out.inferred = true; out.anchors++; }
      const nxt = lines[i + 1]; if (nxt && !out.issue) { const ds = findDates(nxt); if (ds.length === 2 && /4\s?b/i.test(nxt)) { out.issue = ds[0].d; out.expiry = ds[1].d; out.inferred = true; } } } }
  if (out.dob && !(new Date(out.dob) < new Date() && new Date().getFullYear() - +out.dob.slice(0, 4) >= 16 && new Date().getFullYear() - +out.dob.slice(0, 4) <= 110)) { out.dobInvalid = out.dob; delete out.dob; }
  if (out.issue && out.expiry && !(out.issue < out.expiry && +out.expiry.slice(0, 4) - +out.issue.slice(0, 4) <= 15)) { out.expiryInvalid = out.expiry; delete out.expiry; delete out.issue; }
  return out;
}
export function parseCartaBack(text, dob) {
  const out = { anchors: 0 };
  for (const l of text.split('\n').map(s => s.trim())) { const m = l.match(/^[B8]\s?[|:.]?\s+(.+)$/); if (!m) continue; const ds = findDates(m[1]); if (ds.length >= 1) { out.bIssue = ds[0].d; out.anchors++; break; } }
  if (out.bIssue && dob && +out.bIssue.slice(0, 4) - +dob.slice(0, 4) < 17) { out.bInvalid = out.bIssue; delete out.bIssue; }
  if (out.bIssue && out.bIssue > new Date().toISOString().slice(0, 10)) { out.bInvalid = out.bIssue; delete out.bIssue; }
  return out;
}
const MAKES = ['TOYOTA', 'RENAULT', 'VOLKSWAGEN', 'PEUGEOT', 'CITROEN', 'FORD', 'OPEL', 'BMW', 'MERCEDES-BENZ', 'AUDI', 'SEAT', 'FIAT', 'NISSAN', 'HYUNDAI', 'KIA', 'SKODA', 'HONDA', 'MAZDA', 'VOLVO', 'DACIA', 'SUZUKI', 'MITSUBISHI', 'TESLA', 'MINI', 'JEEP', 'LAND ROVER', 'LEXUS', 'PORSCHE', 'SMART', 'ALFA ROMEO', 'CUPRA', 'MG', 'BYD'];
const PT_PLATE = /^(?:\d{2}-\d{2}-[A-Z]{2}|\d{2}-[A-Z]{2}-\d{2}|[A-Z]{2}-\d{2}-\d{2}|[A-Z]{2}-\d{2}-[A-Z]{2})$/;
export const isPtPlate = s => PT_PLATE.test(s);
export function parseDUA(text) {
  const lines = text.split('\n').map(s => s.trim()).filter(Boolean); const out = { anchors: 0 };
  const after = (re, forceNext = false) => { const i = lines.findIndex(l => re.test(U(l))); if (i < 0) return null; const same = U(lines[i]).replace(re, '').replace(/^[\s:.\-)]+/, '').replace(/\(.*$/, ''); return (!forceNext && same.length >= 2 ? same : lines[i + 1]) || null; };
  const plateRaw = after(/^\(?A\)\s*MATRICULA/);
  const scanPlate = s => { if (!s) return null; const c = s.toUpperCase().replace(/[^A-Z0-9]/g, ''); if (c.length !== 6) return null; const t = c.slice(0, 2) + '-' + c.slice(2, 4) + '-' + c.slice(4, 6); return isPtPlate(t) ? t : null; };
  let plate = scanPlate(plateRaw); if (!plate) for (const l of lines) { const m = U(l).match(/\b([A-Z0-9]{2})[-\s]([A-Z0-9]{2})[-\s]([A-Z0-9]{2})\b/); if (m) { const t = m.slice(1, 4).join('-'); if (isPtPlate(t)) { plate = t; break; } } }
  if (plate) { out.plate = plate; out.anchors++; } else if (plateRaw) out.plateInvalid = plateRaw;
  const marca = after(/^\(?D\.?1\)?\s*MARCA/); if (marca) { const mk = U(marca).replace(/[^A-Z\- ]/g, '').trim(); if (MAKES.includes(mk)) { out.make = mk; out.anchors++; } else out.makeUnknown = marca; }
  const modelo = after(/^\(?D\.?3\)?\s*MODELO/); if (modelo && /^[A-Za-z0-9\- ]{1,30}$/.test(modelo)) { out.model = modelo.toUpperCase(); out.anchors++; }
  const dataRaw = after(/^\(?B\)\s*DATA DA 1/, true); const d = dataRaw && findDate(dataRaw); if (d && d <= new Date().toISOString().slice(0, 10)) { out.firstReg = d; out.anchors++; }
  const vinRaw = after(/^\(?E\)\s*N\S*\s*DE IDENTIFICA/, true); if (vinRaw) { const c = U(vinRaw).replace(/[^A-Z0-9]/g, '').replace(/[OQ]/g, '0').replace(/I/g, '1'); if (/^[A-HJ-NPR-Z0-9]{17}$/.test(c)) { out.vin = c; out.anchors++; } else out.vinInvalid = vinRaw; }
  return out;
}
