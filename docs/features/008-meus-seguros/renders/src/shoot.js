// Gera os PNG de referência da 008 (Os meus seguros).
// Uso (a partir de qualquer pasta): node docs/features/008-meus-seguros/renders/src/shoot.js [nomes separados por vírgula, aceita prefixo*]
// Serve a raiz do repositório por HTTP local (as fontes vêm de assets/fonts).
// Páginas de outras features (005a, 006b, 007a, Os meus pedidos) abrem-se tal como estão e recebem por cima
// a parte nova da 008 através de uma função de inject.js (5.º elemento da linha em shots.js): nada é copiado.
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const SRC = __dirname;
const OUT = path.resolve(SRC, '..');
const ROOT = path.resolve(SRC, '../../../../..');
const BASE = '/docs/features/008-meus-seguros/renders/src/';
const FEATURES = '/docs/features/';

const SIZES = {
  telemovel: { width: 390, height: 844 },
  tablet: { width: 768, height: 1024 },
  desktop: { width: 1280, height: 800 },
  fluxo: { width: 1600, height: 900 },
};

// [nome do ficheiro, página, tamanhos, página inteira?, injeção?]
// Página começada por "@" é relativa a docs/features/ (ex.: "@006-pedido-publico/renders/src/ofertas.html").
const SHOTS = require('./shots.js');

const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.ttf': 'font/ttf', '.otf': 'font/otf', '.png': 'image/png' };

function serve() {
  const server = http.createServer((req, res) => {
    const p = path.join(ROOT, decodeURIComponent(req.url.split('?')[0]));
    if (!p.startsWith(ROOT) || !fs.existsSync(p) || fs.statSync(p).isDirectory()) {
      res.writeHead(404); res.end(); return;
    }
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
  for (const [name, page, sizes, full, inject] of SHOTS) {
    if (filter && !filter.split(',').some((f) => name === f || (f.endsWith('*') && name.startsWith(f.slice(0, -1))))) continue;
    for (const size of sizes) {
      const ctx = await browser.newContext({ viewport: SIZES[size], deviceScaleFactor: 2 });
      const tab = await ctx.newPage();
      const url = page.startsWith('@') ? FEATURES + page.slice(1) : BASE + page;
      await tab.goto(`http://127.0.0.1:${port}${url}`);
      if (inject) {
        await tab.addScriptTag({ url: `${BASE}seguros.js` });
        await tab.addStyleTag({ url: `${BASE}seguros.css` });
        await tab.addScriptTag({ url: `${BASE}inject.js` });
        await tab.evaluate((n) => window.INJ[n](), inject);
      }
      await tab.evaluate(() => document.fonts.ready);
      await tab.waitForLoadState('networkidle');
      const fonts = await tab.evaluate(() => [...document.fonts].filter((f) => f.status === 'error').map((f) => f.family));
      if (fonts.length) console.warn(`  fontes com erro em ${name}: ${fonts.join(', ')}`);
      // Âncora no endereço: mostra essa secção no topo da janela (também dentro da folha lateral).
      await tab.evaluate(() => {
        if (!location.hash) return;
        const els = [...document.querySelectorAll(location.hash)].filter((el) => el.offsetParent !== null);
        if (els[0]) els[0].scrollIntoView(location.hash === '#novo' ? { block: 'center' } : undefined);
      });
      if (full) await tab.addStyleTag({ content: '.barra-fixa { position: static; }' });
      const file = path.join(OUT, size === 'fluxo' ? `${name}.png` : `${name}-${size}.png`);
      await tab.screenshot({ path: file, fullPage: !!full });
      console.log(path.relative(ROOT, file));
      await ctx.close();
    }
  }
  await browser.close();
  server.close();
})();
