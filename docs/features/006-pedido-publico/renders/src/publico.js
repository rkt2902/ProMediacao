// Fixtures e fragmentos da 006a (por cima de catalogo.js da 002, respostas.js da 003 e cliente.js da 005a).
// Dados fictícios. Hoje é 3 dez 2026; um pedido publicado hoje aceita ofertas até 8 dez 2026 (5 dias).
Object.assign(window.IC, {
  seta: '&#xe09b;', // arrow_forward
  ver: '&#xe6bd;', // visibility
  naoVer: '&#xe6be;', // visibility_off
});

window.JOANA = { nome: 'Joana Rebelo Antunes', email: 'joana.antunes@exemplo.pt', aberto: '3 dez 2026' };
window.PUB = { data: '3 dez 2026, 10:40', ate: '8 dez 2026', ref: '7KQ-4M2' };

// Resumo publicado (lista fechada da spec, por esta ordem). [rótulo, valor, nota de simplificação (só o cliente vê)]
window.RESUMO = {
  auto: {
    tipo: 'Automóvel', distrito: 'Braga',
    campos: [
      ['Distrito', 'Braga'],
      ['Idade de quem faz o seguro', '30 a 39 anos'],
      ['Anos de carta', '10 ou mais'],
      ['Veículo', 'SUV', 'Simplificámos isto para não ser reconhecido. Escolheu Mitsubishi Eclipse Cross.'],
      ['Ano da matrícula', '2019 a 2020'],
      ['Combustível', 'Híbrido'],
      ['Uso', 'Particular'],
      ['Garagem', 'Sim'],
      ['Sinistros nos últimos 3 anos', 'Nenhum'],
      ['Cobertura pretendida', 'Com danos próprios (com franquia)'],
      ['Mês de renovação', 'Março'],
    ],
  },
  casa: {
    tipo: 'Multirriscos Habitação', distrito: 'Bragança',
    campos: [
      ['Distrito', 'Bragança'],
      ['Zona', 'Rural'],
      ['Tipo de imóvel', 'Moradia', 'Simplificámos isto para não ser reconhecido. Escolheu moradia isolada.'],
      ['Área', '150 a 175 m²'],
      ['Ano de construção', '1990 a 1999'],
      ['Regime', 'Proprietário'],
      ['Capital do edifício', '175.000 a 200.000 €'],
      ['Capital do recheio', '25.000 a 30.000 €'],
      ['Obras de canalização ou eletricidade', 'Há mais de 30 anos'],
      ['Alarme ou segurança', 'Não'],
      ['Idade de quem faz o seguro', '50 a 59 anos'],
    ],
  },
};

window.DISTRITOS = ['Aveiro', 'Beja', 'Braga', 'Bragança', 'Castelo Branco', 'Coimbra', 'Évora', 'Faro', 'Guarda', 'Leiria', 'Lisboa', 'Portalegre', 'Porto', 'Santarém', 'Setúbal', 'Viana do Castelo', 'Vila Real', 'Viseu', 'R.A. Açores', 'R.A. Madeira'];

window.P6 = {
  // Rádio (caixa própria de 24, como a CheckRow da 002)
  rd: (on) => `<span class="rd ${on ? 'on' : ''}"><span class="ic">${on ? IC.radioOn : IC.radioOff}</span></span>`,
  // Opções em linhas com régua (3 ou mais opções, ou com explicação)
  linhas: (ops, sel, erro = false) => `<div class="opcoes-r${erro ? ' erro' : ''}" role="radiogroup">${ops.map((o) => {
    const [t, aj] = Array.isArray(o) ? o : [o, ''];
    const on = t === sel;
    return `<div class="tipo ${on ? 'on' : ''}">${P6.rd(on)}<div class="tx"><p class="corpo">${t}</p>${aj ? `<p class="corpoPequeno media">${aj}</p>` : ''}</div></div>`;
  }).join('')}</div>`,
  // 2 ou 3 opções curtas na mesma linha
  linha: (ops, sel) => `<div class="linha-r" role="radiogroup">${ops.map((t) => `<span class="${t === sel ? 'on' : ''}">${P6.rd(t === sel)}${t}</span>`).join('')}</div>`,
  // Campo de escolha (lista longa)
  esc: (valor, cls = '') => `<div class="caixa-esc ${cls}"><span class="valor corpo ${valor ? '' : 'vazio'}">${valor || ''}</span>${ta('', valor ? 'Alterar' : 'Escolher')}</div>`,
  // Pergunta: rótulo, ajuda, escolhas, erro
  perg: (rot, corpo, o = {}) => `<div class="perg"><span class="rotulo">${rot}${o.opcional ? ' <span class="opc">(opcional)</span>' : ''}</span>${o.ajuda ? `<p class="corpoPequeno media ajuda">${o.ajuda}</p>` : ''}${o.erro ? `<p class="msg-erro"><span class="ic">${IC.erro}</span><span>${o.erro}</span></p>` : ''}${corpo}</div>`,
  // Ficha pública: o mesmo objeto para o cliente (pré-visualização, ecrã do pedido) e para o mediador
  ficha: (k, o = {}) => {
    const r = RESUMO[k];
    const linhas = r.campos.map(([l, v, s]) => `<div class="fp-l"><dt class="corpoPequeno">${l}</dt><dd><p class="corpo">${v}</p>${s && o.cliente ? `<p class="corpoPequeno simpl"><span class="ic">${IC.naoVer}</span><span>${s}</span></p>` : ''}</dd></div>`).join('');
    return `<div class="ficha-pub ${o.cliente ? '' : 'sem-selecao'}">
      <div class="fp-cab"><div><h3 class="subtitulo">${r.tipo}</h3><p class="corpo media">Pedido público em ${r.distrito}</p></div><span class="registo tenue">${o.ref || 'Ref. ' + PUB.ref}</span></div>
      <dl>${linhas}</dl>
      <div class="fp-pe registo tenue">${o.pe || `<span>${o.quando || 'Publicado hoje'}</span><span>Ofertas: ${o.ofertas || '0 de 3'}</span><span>Aceita ofertas até ${o.ate || PUB.ate}</span>`}</div></div>`;
  },
  fichaSkel: () => `<div class="ficha-pub" aria-busy="true"><div class="esq l-titulo w40"></div><div class="esq l-corpo w30 mt8"></div>
    <dl>${[55, 40, 30, 50, 35, 45, 30, 60].map((w) => `<div class="fp-l"><div class="esq l-corpo" style="width:70%"></div><div class="esq l-corpo" style="width:${w}%"></div></div>`).join('')}</dl></div>`,
  grupoIc: (ic, t, linhas) => `<div><div class="grupo-ic"><span class="ic">${ic}</span><h3 class="rotulo media">${t}</h3></div><div class="linhas-g">${linhas.map((l) => `<p class="corpo">${l}</p>`).join('')}</div></div>`,
  // Colofão de um cliente acabado de registar (o colofao.js da 002 tem a Maria do Carmo fixa)
  colofaoJoana: () => {
    const l = document.querySelector('.colofao .linha-colofao');
    const r = document.querySelector('.colofao .registo');
    if (l) l.textContent = `Dossiê de ${JOANA.nome}`;
    if (r) r.textContent = `Aberto a ${JOANA.aberto}`;
  },
};
