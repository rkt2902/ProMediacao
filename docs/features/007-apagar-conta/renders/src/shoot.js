// Gera os PNG de referência da 007a (apagar a conta).
// Uso (a partir de qualquer pasta): node docs/features/007-apagar-conta/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]
// Serve a raiz do repositório por HTTP local (as fontes vêm de assets/fonts). Mesmo método da 006 (Playwright, 2×).
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const SRC = __dirname;
const OUT = path.resolve(SRC, '..');
const ROOT = path.resolve(SRC, '../../../../..');
const BASE = '/docs/features/007-apagar-conta/renders/src/';

const SIZES = {
  telemovel: { width: 390, height: 844 },
  tablet: { width: 768, height: 1024 },
  desktop: { width: 1280, height: 800 },
  fluxo: { width: 1600, height: 900 },
};

// [nome do ficheiro, página, tamanhos, página inteira?]
const SHOTS = require('./shots.js');
const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png' };

function serve() {
  const server = http.createServer((req, res) => {
    const p = path.join(ROOT, decodeURIComponent(req.url.split('?')[0]));
    if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) { res.writeHead(404); res.end(); return; }
    res.writeHead(200, { 'Content-Type': TYPES[path.extname(p)] || 'application/octet-stream' });
    fs.createReadStream(p).pipe(res);
  });
  return new Promise((r) => server.listen(0, '127.0.0.1', () => r(server)));
}

(async () => {
  const filter = process.argv[2];
  const server = await serve();
  const port = server.address().port;
  const browser = await chromium.launch();
  for (const [name, page, sizes, full] of SHOTS) {
    if (filter && !filter.split(',').some((f) => name === f || (f.endsWith('*') && name.startsWith(f.slice(0, -1))))) continue;
    for (const size of sizes) {
      const ctx = await browser.newContext({ viewport: SIZES[size], deviceScaleFactor: 2 });
      const tab = await ctx.newPage();
      await tab.goto(`http://127.0.0.1:${port}${BASE}${page}`);
      await tab.evaluate(() => document.fonts.ready);
      await tab.waitForLoadState('networkidle');
      const bad = await tab.evaluate(() => [...document.fonts].filter((f) => f.status === 'error').map((f) => f.family));
      if (bad.length) console.warn(`  fontes com erro em ${name}: ${bad.join(', ')}`);
      // Âncora no endereço: mostra essa secção no topo da janela, com s16 de papel por cima.
      await tab.evaluate(() => { if (location.hash) { const el = document.querySelector(location.hash); window.scrollTo(0, el.getBoundingClientRect().top + window.scrollY - 16); } });
      const file = path.join(OUT, size === 'fluxo' ? `${name}.png` : `${name}-${size}.png`);
      await tab.screenshot({ path: file, fullPage: !!full });
      console.log(path.relative(ROOT, file));
      await ctx.close();
    }
  }
  await browser.close();
  server.close();
})();
