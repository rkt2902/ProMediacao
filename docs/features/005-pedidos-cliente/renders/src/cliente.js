// Fixtures e fragmentos da 005a (por cima de catalogo.js da 002 e respostas.js da 003). Dados fictícios.
Object.assign(window.IC, {
  seta: '&#xe09b;', // arrow_forward
  ver: '&#xe6bd;', // visibility
  naoVer: '&#xe6be;', // visibility_off
  arquivo: '&#xe314;', // history
  enviar: '&#xf355;', // send_outlined
});

const ta = (ic, t, cls = '') => `<span class="acao ${cls}">${ic ? `<span class="ic">${ic}</span>` : ''}<span class="t">${t}</span></span>`;
const btn = (t, cls = 'contorno', ic = '') => `<div class="btn ${cls}">${ic ? `<span class="ic">${ic}</span>` : ''}${t}</div>`;
window.ta = ta;
window.btn = btn;

// Escritórios da cliente (Maria do Carmo Figueiredo)
window.ESC = {
  R: 'Ribeira Seguros',
  V: 'Gabinete de Mediação de Seguros Vale do Sousa &amp; Filhos, Lda.',
  L: 'Seguros Lima &amp; Viana (exemplo)',
  D: 'Douro Atlântico Mediação (exemplo)',
};
window.NOTA = 'Comprei uma bicicleta elétrica para ir para o trabalho e adotei um cão. Gostava de propostas para os dois seguros.';
window.ENVIO = '3 dez 2026, 10:14';

// "1 documento e 3 dados"
window.qtd = (t) => {
  const d = t.itens.filter((i) => i[0] === 'D').length;
  const n = t.itens.length - d;
  return `${d} documento${d === 1 ? '' : 's'} e ${n} dado${n === 1 ? '' : 's'}`;
};

window.C = {
  voltar: (t) => `<div class="voltar">${ta(IC.voltar, t)}</div>`,
  pasta: (n = 1, sep = 'Os meus dados', sino = true) => `<div class="pasta"><div class="separador rotulo">${sep}</div><div class="conta">${sino ? F.sino(n) : ''}${F.sair()}</div></div>`,
  pastaMed: (aberto = false) => `<div class="pasta"><div class="separador rotulo">Ribeira Seguros</div><div class="conta"><span class="rotulo nome">Ana Martins</span>${F.sino(2).replace('class="sino"', `class="sino${aberto ? ' aberto' : ''}"`)}${F.sair()}</div></div>`,
  // Secção numerada do formulário
  sn: (num, titulo, corpo, id = '') => `<section class="sn"${id ? ` id="${id}"` : ''}><div class="sn-cab"><span class="num">${num}</span><h2 class="subtitulo">${titulo}</h2></div><div class="sn-corpo">${corpo}</div></section>`,
  // Secção da regra "Hierarquia e separação"
  seccao: (titulo, registo, corpo, id = '') => `<section class="seccao"${id ? ` id="${id}"` : ''}><div class="seccao-cab"><h2 class="subtitulo">${titulo}</h2>${registo ? `<span class="registo tenue">${registo}</span>` : ''}</div>${corpo}</section>`,
  nota: (ic, html) => `<div class="nota"><span class="ic">${ic}</span><p class="corpoPequeno media">${html}</p></div>`,
  tag: (t) => `<span class="etiqueta">${t}</span>`,
  ck: (on, dis = false) => `<span class="ck ${on ? 'on' : ''} ${dis ? 'off-dis' : ''}">${on ? `<span class="ic">${IC.check}</span>` : ''}</span>`,
  // Folha inferior (compacto) ou diálogo de 480 (médio/largo)
  dlg: (corpo) => `<div class="veu dlg" style="display:block"></div>
    <div class="superficie dialogo nao-compacto" role="dialog" aria-modal="true">${corpo}</div>
    <div class="superficie folha-inferior so-compacto" role="dialog" aria-modal="true">${corpo}</div>`,
  skel: (ws) => ws.map((w) => `<div class="tipo esq-l"><div class="esq" style="width:var(--icone);height:var(--icone)"></div><div class="esq l-corpo" style="width:${w}%"></div></div>`).join(''),
};
