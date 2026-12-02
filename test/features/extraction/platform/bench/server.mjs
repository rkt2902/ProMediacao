// Servidor estático da medição do motor (tarefa 2b): raiz = build web,
// /data = dados sintéticos do spike. Regista todos os pedidos e os bytes
// enviados; gzip opcional (como um servidor real), .wasm com o tipo certo.
import fs from 'fs';
import http from 'http';
import path from 'path';
import zlib from 'zlib';

const types = {
  '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm',
  '.json': 'application/json', '.jpg': 'image/jpeg', '.png': 'image/png', '.pdf': 'application/pdf',
  '.gz': 'application/octet-stream', '.docx': 'application/octet-stream', '.otf': 'font/otf', '.ttf': 'font/ttf',
};
const noGzip = new Set(['.gz', '.jpg', '.png', '.pdf', '.docx']);

export function serve({ root, data, port = 8765, gzip = true, log = [] }) {
  return new Promise((res) => {
    const s = http.createServer((req, rsp) => {
      let p = decodeURIComponent(req.url.split('?')[0]);
      if (p === '/') p = '/index.html';
      const isData = p.startsWith('/data/');
      const base = isData ? data : root;
      const f = path.join(base, isData ? p.slice(5) : p);
      if (!f.startsWith(base) || !fs.existsSync(f) || fs.statSync(f).isDirectory()) {
        log.push({ p, status: 404, bytes: 0, t: Date.now() });
        rsp.writeHead(404);
        return rsp.end();
      }
      let body = fs.readFileSync(f);
      const ext = path.extname(f);
      const h = { 'content-type': types[ext] || 'application/octet-stream', 'cache-control': 'no-store' };
      if (gzip && !noGzip.has(ext) && /gzip/.test(req.headers['accept-encoding'] || '')) {
        body = zlib.gzipSync(body, { level: 6 });
        h['content-encoding'] = 'gzip';
      }
      log.push({ p, status: 200, bytes: body.length, t: Date.now() });
      rsp.writeHead(200, h);
      rsp.end(body);
    }).listen(port, () => res(s));
  });
}
