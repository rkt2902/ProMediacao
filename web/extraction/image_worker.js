// Motor de leitura (004a, tarefa 2b): Web Worker de imagem (módulo).
// Descodifica, mede a qualidade, estima a orientação e prepara as vistas para
// o OCR fora da thread da interface. Nada sai daqui para a rede; as imagens
// vivem só em memória e são libertadas em `close` / `closeAll`.

import * as im from './imaging.js';

const images = new Map(); // id -> OffscreenCanvas reduzido
const views = new Map(); // id -> Uint8Array (PGM) à espera do OCR
let next = 1;

function release(c) {
  if (c) { c.width = 0; c.height = 0; }
}

function store(bitmap, maxSide) {
  const c = im.fitted(bitmap, maxSide);
  const info = { srcW: bitmap.width, srcH: bitmap.height };
  bitmap.close();
  const id = next++;
  images.set(id, c);
  return { id, srcW: info.srcW, srcH: info.srcH, w: c.width, h: c.height };
}

function image(id) {
  const c = images.get(id);
  if (!c) throw new Error('image_closed');
  return c;
}

const ops = {
  async open({ bytes, mime, maxSide }) {
    const blob = new Blob([bytes], { type: mime });
    const bmp = await createImageBitmap(blob, { imageOrientation: 'from-image' });
    return [store(bmp, maxSide)];
  },
  async openBitmap({ bitmap, maxSide }) {
    return [store(bitmap, maxSide)];
  },
  quality({ id }) {
    return [im.quality(image(id))];
  },
  orientation({ id }) {
    return [im.orientation(image(id))];
  },
  view({ id, angle, scale, y0, y1 }) {
    const v = im.view(image(id), angle, scale, y0, y1);
    const pgm = im.toPgm(v.canvas);
    release(v.canvas);
    const vid = next++;
    views.set(vid, pgm);
    return [{ viewId: vid, outW: v.outW, outH: v.outH, top: v.top, height: v.height }];
  },
  takeView({ viewId }) {
    const pgm = views.get(viewId);
    views.delete(viewId);
    if (!pgm) throw new Error('view_closed');
    return [pgm, [pgm.buffer]];
  },
  async jpeg({ bytes, mime, quality }) {
    const bmp = await createImageBitmap(new Blob([bytes], { type: mime }), {
      imageOrientation: 'from-image',
    });
    const c = im.newCanvas(bmp.width, bmp.height);
    const x = c.getContext('2d');
    x.fillStyle = '#ffffff';
    x.fillRect(0, 0, c.width, c.height);
    x.drawImage(bmp, 0, 0);
    bmp.close();
    const blob = await c.convertToBlob({ type: 'image/jpeg', quality });
    release(c);
    const out = new Uint8Array(await blob.arrayBuffer());
    return [out, [out.buffer]];
  },
  close({ id }) {
    release(images.get(id));
    images.delete(id);
    return [true];
  },
  closeAll() {
    for (const c of images.values()) release(c);
    images.clear();
    views.clear();
    return [true];
  },
};

self.onmessage = async (e) => {
  const { id, op, a } = e.data;
  try {
    const [result, transfer] = await ops[op](a || {});
    self.postMessage({ id, ok: true, result }, transfer || []);
  } catch (err) {
    self.postMessage({ id, ok: false, error: (err && err.name) || 'Error', message: String((err && err.message) || err) });
  }
};
