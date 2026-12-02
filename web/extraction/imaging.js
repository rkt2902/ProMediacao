// Motor de leitura (004a, tarefa 2b): algoritmos de imagem, sem rede.
// Corre dentro do Web Worker de imagem (image_worker.js), com OffscreenCanvas.
// Tudo em memória. Limiares e decisões ficam no Dart
// (lib/features/extraction/platform/quality.dart).

export function newCanvas(w, h) {
  return new OffscreenCanvas(Math.max(1, Math.round(w)), Math.max(1, Math.round(h)));
}

function ctxOf(c) {
  return c.getContext('2d', { willReadFrequently: true });
}

/** Desenha `src` (ImageBitmap ou canvas) com o lado maior até `maxSide`. */
export function fitted(src, maxSide) {
  const s = Math.min(1, maxSide / Math.max(src.width, src.height));
  const c = newCanvas(src.width * s, src.height * s);
  const x = ctxOf(c);
  x.fillStyle = '#ffffff';
  x.fillRect(0, 0, c.width, c.height);
  x.imageSmoothingQuality = 'high';
  x.drawImage(src, 0, 0, c.width, c.height);
  return c;
}

/** Luminância (0..255) de um canvas, opcionalmente reduzido a `target`. */
export function gray(c, target) {
  const src = target ? fitted(c, target) : c;
  const w = src.width;
  const h = src.height;
  const d = ctxOf(src).getImageData(0, 0, w, h).data;
  const g = new Uint8Array(w * h);
  for (let i = 0, j = 0; j < g.length; i += 4, j++) {
    g[j] = (d[i] * 77 + d[i + 1] * 150 + d[i + 2] * 29) >> 8;
  }
  if (src !== c) { src.width = 0; src.height = 0; }
  return { g, w, h };
}

/**
 * Métricas baratas (spike, secção 3.2): sobre a imagem reduzida a 800 px,
 * média e desvio da luminância, frações escura e clara, e o percentil 90 da
 * variância do Laplaciano por blocos de 32x32.
 */
export function quality(c) {
  const { g, w, h } = gray(c, 800);
  const n = g.length;
  let sum = 0, dark = 0, bright = 0;
  for (let i = 0; i < n; i++) {
    const v = g[i];
    sum += v;
    if (v < 40) dark++;
    if (v > 230) bright++;
  }
  const mean = sum / n;
  let sq = 0;
  for (let i = 0; i < n; i++) sq += (g[i] - mean) * (g[i] - mean);
  const std = Math.sqrt(sq / n);
  const T = 32;
  const vars = [];
  for (let by = 1; by + T < h - 1; by += T) {
    for (let bx = 1; bx + T < w - 1; bx += T) {
      let s = 0, s2 = 0, k = 0;
      for (let y = by; y < by + T; y++) {
        for (let x = bx; x < bx + T; x++) {
          const i = y * w + x;
          const l = 4 * g[i] - g[i - 1] - g[i + 1] - g[i - w] - g[i + w];
          s += l; s2 += l * l; k++;
        }
      }
      vars.push(s2 / k - (s / k) * (s / k));
    }
  }
  vars.sort((a, b) => a - b);
  const p90 = vars.length ? vars[Math.floor(vars.length * 0.9)] : 0;
  return { mean, std, pDark: dark / n, pBright: bright / n, lapP90: p90 };
}

// ---------- orientação e inclinação por projeção de pixels escuros ----------

function darkPoints(c) {
  const { g, w, h } = gray(c, 480);
  const pts = [];
  const W1 = w + 1;
  const I = new Float64Array(W1 * (h + 1));
  for (let y = 0; y < h; y++) {
    let r = 0;
    for (let x = 0; x < w; x++) {
      r += g[y * w + x];
      I[(y + 1) * W1 + x + 1] = I[y * W1 + x + 1] + r;
    }
  }
  const R = 7;
  for (let y = 0; y < h; y++) {
    const y0 = Math.max(0, y - R), y1 = Math.min(h, y + R + 1);
    for (let x = 0; x < w; x++) {
      const x0 = Math.max(0, x - R), x1 = Math.min(w, x + R + 1);
      const a = (I[y1 * W1 + x1] - I[y0 * W1 + x1] - I[y1 * W1 + x0] + I[y0 * W1 + x0]) /
        ((x1 - x0) * (y1 - y0));
      if (g[y * w + x] < a - 25) pts.push(x, y);
    }
  }
  return { pts, w, h };
}

function profileScore(pts, w, h, angDeg, vertical) {
  const a = (angDeg * Math.PI) / 180, ca = Math.cos(a), sa = Math.sin(a);
  const bins = new Float64Array(h + w + 2);
  const cx = w / 2, cy = h / 2, off = (h + w) / 2, last = bins.length - 1;
  for (let i = 0; i < pts.length; i += 2) {
    const x = pts[i] - cx, y = pts[i + 1] - cy;
    const v = vertical ? x * ca + y * sa : -x * sa + y * ca;
    bins[Math.max(0, Math.min(last, Math.round(v + off)))]++;
  }
  let m = 0;
  for (const b of bins) m += b;
  m /= bins.length;
  let s = 0;
  for (const b of bins) s += (b - m) * (b - m);
  return s / bins.length;
}

/** Texto na vertical (rodar 90°) e inclinação em graus (-20..20). */
export function orientation(c) {
  const { pts, w, h } = darkPoints(c);
  if (pts.length < 20) return { rot90: false, skew: 0, points: pts.length / 2 };
  const horiz = Math.max(...[-2, 0, 2].map((a) => profileScore(pts, w, h, a, false)));
  const vert = Math.max(...[-2, 0, 2].map((a) => profileScore(pts, w, h, a, true)));
  const rot90 = vert > horiz;
  const P = pts.slice();
  if (rot90) {
    for (let i = 0; i < P.length; i += 2) {
      const x = P[i], y = P[i + 1];
      P[i] = h - y; P[i + 1] = x;
    }
  }
  const W = rot90 ? h : w, H = rot90 ? w : h;
  let best = 0, bs = -1;
  for (let a = -20; a <= 20; a += 1) {
    const s = profileScore(P, W, H, a, false);
    if (s > bs) { bs = s; best = a; }
  }
  const coarse = best;
  for (let a = coarse - 0.8; a <= coarse + 0.8; a += 0.2) {
    const s = profileScore(P, W, H, a, false);
    if (s > bs) { bs = s; best = a; }
  }
  return { rot90, skew: Math.round(best * 10) / 10, points: pts.length / 2 };
}

/**
 * Vista para o OCR: `c` rodado `angle` graus à volta do centro (como o
 * `rotate` do canvas), à escala `scale`, recortado entre as frações `y0` e
 * `y1` da altura. Devolve a geometria para o Dart repor as caixas no
 * original.
 */
export function view(c, angle, scale, y0, y1) {
  const a = (angle * Math.PI) / 180;
  const ca = Math.abs(Math.cos(a)), sa = Math.abs(Math.sin(a));
  const W = Math.round((c.width * ca + c.height * sa) * scale);
  const H = Math.round((c.width * sa + c.height * ca) * scale);
  const top = Math.round(H * y0);
  const height = Math.max(1, Math.round(H * y1) - top);
  const o = newCanvas(W, height);
  const x = ctxOf(o);
  x.fillStyle = '#808080';
  x.fillRect(0, 0, W, height);
  x.translate(W / 2, H / 2 - top);
  x.rotate(a);
  x.scale(scale, scale);
  x.imageSmoothingQuality = 'high';
  x.drawImage(c, -c.width / 2, -c.height / 2);
  return { canvas: o, outW: W, outH: H, top, height };
}

/** PGM binário (P5) em tons de cinzento: o Leptonica lê-o sem descodificar. */
export function toPgm(c) {
  const { g, w, h } = gray(c);
  const head = new TextEncoder().encode(`P5\n${w} ${h}\n255\n`);
  const out = new Uint8Array(head.length + g.length);
  out.set(head, 0);
  out.set(g, head.length);
  return out;
}
