// Gera os PNG de referência da fase 006a (pedido público).
// Uso (a partir de qualquer pasta): node docs/features/006-pedido-publico/renders/src/shoot.js [006b] [filtro]
// Serve a raiz do repositório por HTTP local (as fontes vêm de assets/fonts).
const http = require('http');
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const SRC = __dirname;
// `node shoot.js 006b [filtro]` gera a fase 006b (lista em shots-006b.js) para renders/006b/; o mesmo com 006c.
const ARGS = process.argv.slice(2);
const FASE = ['006b', '006c'].includes(ARGS[0]) ? ARGS.shift() : '';
const OUT = FASE ? path.resolve(SRC, '..', FASE) : path.resolve(SRC, '..');
const ROOT = path.resolve(SRC, '../../../../..');
const BASE = '/docs/features/006-pedido-publico/renders/src/';

const SIZES = {
  telemovel: { width: 390, height: 844 },
  tablet: { width: 768, height: 1024 },
  desktop: { width: 1280, height: 800 },
  fluxo: { width: 1600, height: 900 },
  sino: { width: 900, height: 560 },
  comparar: { width: 1400, height: 900 },
};

// [nome do ficheiro, página, tamanhos, página inteira?]
const SHOTS = require(FASE ? `./shots-${FASE}.js` : './shots.js');

const TYPES = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.ttf': 'font/ttf', '.otf': 'font/otf' };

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
  const filter = ARGS[0];
  fs.mkdirSync(OUT, { recursive: true });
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
      const fonts = await tab.evaluate(() => [...document.fonts].filter((f) => f.status === 'error').map((f) => f.family));
      // Âncora no endereço: mostra essa secção no topo da janela.
      await tab.evaluate(() => { if (location.hash) document.querySelector(location.hash).scrollIntoView(); });
      if (fonts.length) console.warn(`  fontes com erro em ${name}: ${fonts.join(', ')}`);
      // Página inteira: a barra fixa aparece no fim, onde fica ao acabar o scroll.
      if (full) await tab.addStyleTag({ content: '.barra-fixa { position: static; }' });
      const file = path.join(OUT, ['fluxo', 'sino', 'comparar'].includes(size) ? `${name}.png` : `${name}-${size}.png`);
      await tab.screenshot({ path: file, fullPage: !!full });
      console.log(path.relative(ROOT, file));
      await ctx.close();
    }
  }
  await browser.close();
  server.close();
})();
