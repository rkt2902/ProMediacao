// Motor de leitura (004a, tarefa 2b): fachada no navegador, chamada pelo Dart
// (lib/features/extraction/platform/backend_web.dart) por JS interop.
//
// - Carregada a pedido (import() dinâmico), nunca no arranque da app.
// - Tudo vem desta origem (web/extraction/vendor): nenhum CDN, nenhum pedido
//   a terceiros. O tesseract.js recebe workerPath, corePath e langPath locais
//   e cacheMethod 'none' (nada em IndexedDB).
// - Imagens e vistas no Web Worker de imagem; OCR no Web Worker do
//   tesseract.js; PDF no worker do pdf.js. A thread da interface só coordena.
// - O texto do OCR só passa por aqui de volta ao Dart, em memória.

const BASE = new URL('./', import.meta.url);
const url = (p) => new URL(p, BASE).href;

// ---------------------------------------------------------------- suporte

const SIMD_PROBE = new Uint8Array([0, 97, 115, 109, 1, 0, 0, 0, 1, 5, 1, 96, 0, 1, 123, 3, 2, 1, 0, 10, 10, 1, 8, 0, 65, 0, 253, 15, 253, 98, 11]);

export function support() {
  const wasm = typeof WebAssembly === 'object' && typeof WebAssembly.validate === 'function';
  return {
    images: typeof Worker === 'function' && typeof OffscreenCanvas === 'function' && typeof createImageBitmap === 'function',
    ocr: wasm && WebAssembly.validate(SIMD_PROBE),
  };
}

// ---------------------------------------------------------- worker de imagem

let imgWorker = null;
let rpcNext = 1;
const pending = new Map();

function imageWorker() {
  if (imgWorker) return imgWorker;
  imgWorker = new Worker(url('image_worker.js'), { type: 'module', name: 'pm-extraction-image' });
  imgWorker.onmessage = (e) => {
    const p = pending.get(e.data.id);
    if (!p) return;
    pending.delete(e.data.id);
    if (e.data.ok) p.resolve(e.data.result);
    else { const err = new Error(e.data.message); err.name = e.data.error; p.reject(err); }
  };
  imgWorker.onerror = (e) => {
    for (const p of pending.values()) p.reject(new Error('image_worker_failed'));
    pending.clear();
    e.preventDefault?.();
  };
  return imgWorker;
}

function img(op, a, transfer) {
  return new Promise((resolve, reject) => {
    const id = rpcNext++;
    pending.set(id, { resolve, reject });
    imageWorker().postMessage({ id, op, a }, transfer || []);
  });
}

// Copia os bytes (o Dart continua a usar os seus para o upload) e transfere a cópia.
const copyOf = (bytes) => bytes.slice();

export async function imageOpen(bytes, mime, maxSide) {
  const b = copyOf(bytes);
  return img('open', { bytes: b, mime, maxSide }, [b.buffer]);
}
export const imageQuality = (id) => img('quality', { id });
export const imageOrientation = (id) => img('orientation', { id });
export const imageView = (id, angle, scale, y0, y1) => img('view', { id, angle, scale, y0, y1 });
export const imageClose = (id) => img('close', { id });

export async function toJpeg(bytes, mime, quality) {
  const b = copyOf(bytes);
  return img('jpeg', { bytes: b, mime, quality }, [b.buffer]);
}

// --------------------------------------------------------------------- OCR

let tess = null;
let tessLoading = null;

async function ocrWorker() {
  if (tess) return tess;
  if (!tessLoading) {
    tessLoading = (async () => {
      const mod = await import(url('vendor/tesseract/tesseract.esm.min.js'));
      const T = mod.default || mod;
      // .js + .wasm (medido na 2b: 2,53 MB em gzip e 0,25 s a carregar, contra
      // 2,90 MB e 0,37 s do .wasm.js com o wasm em base64). O .wasm é pedido
      // ao lado do worker.min.js.
      const core = 'tesseract-core-simd-lstm.js';
      const w = await T.createWorker('por', 1, {
        workerPath: url('vendor/tesseract/worker.min.js'),
        corePath: url(`vendor/tesseract/${core}`),
        langPath: url('vendor/lang'),
        gzip: true,
        cacheMethod: 'none',
        workerBlobURL: false,
        errorHandler: () => {},
      });
      tess = w;
      return w;
    })().finally(() => { tessLoading = null; });
  }
  return tessLoading;
}

export async function ocrLoad() {
  const t0 = performance.now();
  await ocrWorker();
  return performance.now() - t0;
}

/** OCR de uma vista preparada no worker de imagem. Caixas em px da vista. */
export async function ocrRecognize(viewId, psm, whitelist) {
  const pgm = await img('takeView', { viewId });
  const w = await ocrWorker();
  await w.setParameters({
    tessedit_pageseg_mode: String(psm),
    tessedit_char_whitelist: whitelist || '',
    preserve_interword_spaces: '0',
  });
  const t0 = performance.now();
  const r = await w.recognize(pgm, {}, { text: false, blocks: true, hocr: false, tsv: false });
  const lines = [];
  for (const b of r.data.blocks || []) {
    for (const p of b.paragraphs || []) {
      for (const l of p.lines || []) {
        const words = [];
        for (const wd of l.words || []) {
          const t = (wd.text || '').trim();
          if (t) words.push({ t, x0: wd.bbox.x0, y0: wd.bbox.y0, x1: wd.bbox.x1, y1: wd.bbox.y1 });
        }
        if (words.length) lines.push({ words });
      }
    }
  }
  return { lines, ms: performance.now() - t0 };
}

/** Termina o worker do OCR (limite de tempo, fechar a revisão): liberta ~100 MB. */
export async function ocrTerminate() {
  const w = tess;
  tess = null;
  tessLoading = null;
  if (w) { try { await w.terminate(); } catch (_) { /* já terminado */ } }
  return true;
}

// --------------------------------------------------------------------- PDF

let pdfjs = null;
const pdfs = new Map();
let pdfNext = 1;

async function pdfLib() {
  if (pdfjs) return pdfjs;
  const m = await import(url('vendor/pdfjs/pdf.min.mjs'));
  m.GlobalWorkerOptions.workerSrc = url('vendor/pdfjs/pdf.worker.min.mjs');
  pdfjs = m;
  return m;
}

export async function pdfOpen(bytes) {
  const lib = await pdfLib();
  const data = copyOf(bytes);
  // Sem cMapUrl, standardFontDataUrl nem wasmUrl: o pdf.js não vai à rede.
  // Sem onPassword: um PDF protegido rejeita com PasswordException (recusa-se).
  const task = lib.getDocument({ data, isEvalSupported: false, enableXfa: false });
  try {
    const doc = await task.promise;
    const id = pdfNext++;
    pdfs.set(id, doc);
    return { id, pages: doc.numPages };
  } catch (e) {
    const n = (e && e.name) || '';
    const err = new Error(n);
    err.name = n === 'PasswordException' || /password/i.test(String(e && e.message)) ? 'protected'
      : 'invalid';
    throw err;
  }
}

function pdfDoc(id) {
  const d = pdfs.get(id);
  if (!d) throw new Error('pdf_closed');
  return d;
}

/** Itens de texto de uma página, com caixas em fração da página (origem em cima à esquerda). */
export async function pdfPageText(id, n) {
  const page = await pdfDoc(id).getPage(n);
  try {
    const vp = page.getViewport({ scale: 1 });
    const tc = await page.getTextContent();
    const strs = [];
    const boxes = [];
    let chars = 0;
    for (const it of tc.items) {
      const s = it.str;
      if (!s || !s.trim()) continue;
      const tr = it.transform;
      const fh = Math.hypot(tr[2], tr[3]) || it.height || 1;
      const [x, yBase] = vp.convertToViewportPoint(tr[4], tr[5]);
      const w = it.width || fh * s.length * 0.5;
      strs.push(s);
      boxes.push(x / vp.width, (yBase - fh) / vp.height, w / vp.width, fh / vp.height);
      chars += s.trim().length;
    }
    return { strs, boxes: Float64Array.from(boxes), chars };
  } finally {
    page.cleanup();
  }
}

async function renderCanvas(id, n, width) {
  const page = await pdfDoc(id).getPage(n);
  const vp0 = page.getViewport({ scale: 1 });
  const vp = page.getViewport({ scale: width / vp0.width });
  const c = document.createElement('canvas');
  c.width = Math.round(vp.width);
  c.height = Math.round(vp.height);
  const ctx = c.getContext('2d');
  ctx.fillStyle = '#ffffff';
  ctx.fillRect(0, 0, c.width, c.height);
  try {
    await page.render({ canvasContext: ctx, viewport: vp, background: '#ffffff' }).promise;
  } finally {
    page.cleanup();
  }
  return c;
}

/** Renderiza a página e entrega-a ao worker de imagem (qualidade, OCR). */
export async function pdfRenderToImage(id, n, width, maxSide) {
  const c = await renderCanvas(id, n, width);
  try {
    const bitmap = await createImageBitmap(c);
    return await img('openBitmap', { bitmap, maxSide }, [bitmap]);
  } finally {
    c.width = 0; c.height = 0;
  }
}

/** Renderiza a página em JPEG (documento ao lado da ficha). */
export async function pdfRenderJpeg(id, n, width, quality) {
  const c = await renderCanvas(id, n, width);
  try {
    const blob = await new Promise((r) => c.toBlob(r, 'image/jpeg', quality));
    if (!blob) throw new Error('encode');
    return { bytes: new Uint8Array(await blob.arrayBuffer()), w: c.width, h: c.height };
  } finally {
    c.width = 0; c.height = 0;
  }
}

export async function pdfClose(id) {
  const d = pdfs.get(id);
  pdfs.delete(id);
  if (d) { try { await d.destroy(); } catch (_) { /* já fechado */ } }
  return true;
}

// ------------------------------------------------------------------ memória

/** Liberta tudo: OCR, PDFs abertos, imagens e o worker de imagem. */
export async function disposeAll() {
  await ocrTerminate();
  for (const id of [...pdfs.keys()]) await pdfClose(id);
  if (imgWorker) {
    try { await img('closeAll', {}); } catch (_) { /* ignorar */ }
    imgWorker.terminate();
    imgWorker = null;
    for (const p of pending.values()) p.reject(new Error('disposed'));
    pending.clear();
  }
  return true;
}

export function state() {
  return { ocr: !!tess, pdfs: pdfs.size, imageWorker: !!imgWorker };
}
