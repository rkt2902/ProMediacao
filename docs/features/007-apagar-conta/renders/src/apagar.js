// Fixtures e fragmentos da 007a (por cima de catalogo.js da 002, respostas.js da 003, cliente.js da 005a e
// publico.js da 006a). Dados fictícios. Hoje é 6 dez 2026; o pedido de apagamento é feito às 10:14 e a data
// prevista (calculada pelo servidor, nunca pela app) é 13 dez 2026, 10:14.
Object.assign(window.IC, {
  naoVer: '&#xe6be;', // visibility_off
});

window.AP = {
  maria: { nome: 'Maria do Carmo Figueiredo', email: 'maria.figueiredo@exemplo.pt', aberto: '12 nov 2026', esc: 2, fich: 17, ped: 3, pub: 1 },
  joana: { nome: 'Joana Rebelo Antunes', email: 'joana.antunes@exemplo.pt', aberto: '3 dez 2026', esc: 0, fich: 0, ped: 0, pub: 0 },
  pedido: '6 dez 2026, 10:14',
  data: '13 dez 2026',
  dataHora: '13 dez 2026, 10:14',
  confirmou: '10:12',
  ate: '10:22',
  versao: 'v0.1 (rascunho até ao parecer)',
  // número e palavra não se separam (U+00A0)
  n: (k, um, varios) => `${k}&nbsp;${k === 1 ? um : varios}`,
  reg: (t) => `<span class="registo">${t}</span>`,
  // Lista de definição "Quando" (rótulo de categoria curta)
  tempo: (linhas) => `<dl class="tempo">${linhas.map(([r, v]) => `<div><dt class="rotulo">${r}</dt><dd class="corpo">${v}</dd></div>`).join('')}</dl>`,
  // Lista de definição com nome de campo; [rótulo, valor, porquê]
  def: (linhas) => `<dl class="def">${linhas.map(([r, v, p]) => `<div><dt class="corpoPequeno">${r}</dt><dd><p class="corpo">${v}</p>${p ? `<p class="corpoPequeno porque">${p}</p>` : ''}</dd></div>`).join('')}</dl>`,
  // Linhas de uma frase com ícone
  frases: (linhas, cls = '') => `<ul class="frases">${linhas.map(([ic, t, ap]) => `<li class="${cls}"><span class="ic">${ic}</span><div class="tx"><p class="corpo">${t}</p>${ap ? `<p class="corpoPequeno">${ap}</p>` : ''}</div></li>`).join('')}</ul>`,
  // Campo de texto (LabeledField)
  campo: (rot, valor, o = {}) => `<div class="campo ${o.cls || ''}"><label class="rotulo">${rot}</label>
    <div class="caixa"><span class="valor corpo ${valor ? '' : 'vazio'}">${valor || '.'}</span></div>
    ${o.erro ? `<p class="msg-erro"><span class="ic">${IC.erro}</span><span>${o.erro}</span></p>` : ''}</div>`,
  esqDef: (n) => `<div class="def" aria-hidden="true" style="border-top:var(--fino) solid var(--regua)">${Array.from({ length: n }, (_, i) => `<div class="esq-linha"><div class="esq l-corpo" style="width:${[60, 45, 70][i % 3]}%"></div><div class="esq l-corpo" style="width:${[40, 55, 30][i % 3]}%"></div></div>`).join('')}</div>`,
  // Colofão de outra cliente (o colofao.js da 002 tem a Maria do Carmo fixa)
  colofao: (p) => {
    const l = document.querySelector('.colofao .linha-colofao');
    const r = document.querySelector('.colofao .registo');
    if (l) l.textContent = `Dossiê de ${p.nome}`;
    if (r) r.textContent = `Aberto a ${p.aberto}`;
  },
};
