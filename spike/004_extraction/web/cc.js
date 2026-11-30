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
