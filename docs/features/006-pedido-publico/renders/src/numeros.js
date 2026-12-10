// Fixtures e fragmentos da 006c2 (Os meus números, painel do admin, Bloquear pela ficha, sino).
// Depende de catalogo.js (IC, F), respostas.js (R), cliente.js (ta, btn, C), publico.js (P6) e ofertas.js (OF).
(function () {
  IC.tentar = IC.tentar || '&#xe514;'; // refresh
  const nb = (t) => String(t).replace(/ (€|min|h|dias|dia)\b/g, '&nbsp;$1');

  // Uma célula da faixa: { v, unid, rot, reg, sem }
  const cel = (c) => `<div class="c"><div class="tx-n-wrap val">${c.skel ? '<div class="esq l-numero"></div>' : `<span class="numero ${c.sem ? 'sem' : ''}">${c.v}</span>${c.unid ? `<span class="unid">${c.unid}</span>` : ''}`}</div>
    <div class="tx-n"><span class="rotulo media">${c.rot}</span>${c.reg ? `<span class="registo tenue">${String(c.reg).replace(/(\d) /g, '$1&nbsp;')}</span>` : ''}</div></div>`;

  window.N = {
    nb,
    faixa: (cels, cls = '') => `<div class="faixa-n ${cls}" style="--n:${cels.length}"${cels.some((c) => c.skel) ? ' aria-busy="true"' : ''}>${cels.map(cel).join('')}</div>`,

    // Os números do escritório (Ribeira Seguros), por período
    ESC: {
      '30': [
        { v: 12, rot: 'Ofertas dadas' },
        { v: 3, rot: 'Escolhidas', reg: 'de 12 dadas' },
        { v: 2, rot: 'Confirmadas', reg: 'de 3 escolhidas' },
        { v: 1, rot: 'Acima do máximo', reg: 'de 2 confirmadas' },
        { v: 18, unid: 'min', rot: 'Tempo mediano', reg: 'do resumo aberto à oferta enviada' },
      ],
      '7': [
        { v: 3, rot: 'Ofertas dadas' },
        { v: 1, rot: 'Escolhidas', reg: 'de 3 dadas' },
        { v: 0, rot: 'Confirmadas', reg: 'de 1 escolhida' },
        { v: 0, rot: 'Acima do máximo', reg: 'de 0 confirmadas' },
        { v: 22, unid: 'min', rot: 'Tempo mediano', reg: 'do resumo aberto à oferta enviada' },
      ],
      zero: [
        { v: 0, rot: 'Ofertas dadas' },
        { v: 0, rot: 'Escolhidas' },
        { v: 0, rot: 'Confirmadas' },
        { v: 0, rot: 'Acima do máximo' },
        { v: '—', sem: true, rot: 'Tempo mediano', reg: 'sem ofertas no período' },
      ],
      skel: ['Ofertas dadas', 'Escolhidas', 'Confirmadas', 'Acima do máximo', 'Tempo mediano'].map((rot) => ({ skel: true, rot })),
    },

    // As minhas ofertas (as 5 da 006b)
    MO: (suspenso = false) => [
      ['Automóvel', '7KQ-4M2', 'Braga', '410 a 520&nbsp;€', 'Fidelidade', F.carimbo('ativo', 'Escolhida', IC.check), 'Escolhida a 5 dez 2026', ta(IC.seta, 'Abrir o pedido')],
      ['Multirriscos Habitação', 'R3P-9XA', 'Porto', '180 a 230&nbsp;€', 'Allianz', suspenso ? F.carimbo('inativo', 'Já não disponível', IC.recusado) : F.carimbo('pendente', 'Enviada', IC.pendente), suspenso ? 'Desde a suspensão, a 10 dez 2026' : 'Válida até 21 dez 2026', ''],
      ['Automóvel', 'B6W-7LD', 'Viana do Castelo', '290 a 360&nbsp;€', 'Fidelidade', F.carimbo('inativo', 'Não escolhida', IC.coberto), 'Pedido fechado a 10 dez 2026', ''],
      ['Automóvel', 'H2V-5JR', 'Porto', '520 a 690&nbsp;€', 'Generali', F.carimbo('inativo', 'Expirada', IC.pendente), 'Válida até 11 dez 2026', ''],
      ['Multirriscos Habitação', 'Z4N-8QE', 'Braga', '210 a 270&nbsp;€', 'Ageas', F.carimbo('inativo', 'Cancelado', IC.recusado), 'Pelo cliente, a 6 dez 2026', ''],
    ],
    linhaMO: ([t, ref, dist, v, seg, car, data, ac]) => `<div class="lin"><div style="min-width:0"><div class="nome-tag"><span class="corpoForte">${t}</span><span class="registo tenue ref">Ref. ${ref}</span></div>
        <p class="corpoPequeno media mt4">${dist}</p><p class="corpoPequeno mt4 so-medio">${v} por ano · ${seg}</p></div>
      <div class="c-of"><p class="corpo num">${v}</p><p class="corpoPequeno media">${seg}</p></div>
      <div class="c-est"><div class="pilha">${car}<span class="registo tenue">${data}</span>${ac}</div></div></div>`,

    // Admin: escritórios aderentes (contagens dos últimos 30 dias; a marca conta desde o início)
    ESCS: [
      { nome: 'Ribeira Seguros', meta: 'Porto · N.º&nbsp;ASF 407&nbsp;285&nbsp;113', ades: 'Automóvel e Multirriscos Habitação · 3 distritos', of: 12, esc: 3, acima: '1 de 2', med: '18&nbsp;min', est: 'ligado', desde: 'Ligado a 3 dez 2026' },
      { nome: 'Gabinete de Mediação de Seguros Vale do Sousa &amp; Filhos, Lda.', curto: 'Vale do Sousa &amp; Filhos', meta: 'Porto · N.º&nbsp;ASF 512&nbsp;004&nbsp;871', ades: 'Automóvel · 5 distritos', of: 21, esc: 5, acima: '2 de 4', med: '34&nbsp;min', est: 'ligado', desde: 'Ligado a 3 dez 2026', marca: 'Acima do máximo em 4 de 11 confirmações (36%), desde o início.' },
      { nome: 'Minho Seguros Mediação', meta: 'Braga · N.º&nbsp;ASF 389&nbsp;115&nbsp;240', ades: 'Automóvel e Multirriscos Habitação · 2 distritos', of: 16, esc: 4, acima: '0 de 3', med: '41&nbsp;min', est: 'ligado', desde: 'Ligado a 4 dez 2026' },
      { nome: 'Lisboa Riscos &amp; Proteção, Mediação de Seguros (exemplo)', meta: 'Lisboa · N.º&nbsp;ASF 600&nbsp;123&nbsp;457', ades: 'Automóvel · 1 distrito', of: 12, esc: 2, acima: '1 de 2', med: '2&nbsp;h 05&nbsp;min', est: 'suspenso', desde: 'A 2 dez 2026, 11:30' },
      { nome: 'Mediação Norte Exemplo', meta: 'Viana do Castelo · N.º&nbsp;ASF 455&nbsp;870&nbsp;019', ades: 'Multirriscos Habitação · 1 distrito', of: 0, esc: 0, acima: '0 de 0', med: '—', est: 'desligado', desde: 'Desligado pelo escritório a 28 nov 2026' },
    ],
    DIST: [['Porto', 14, 25, 6], ['Braga', 9, 15, 3], ['Lisboa', 8, 12, 3], ['Viana do Castelo', 3, 5, 1], ['Bragança', 2, 2, 0], ['Coimbra', 2, 2, 1]],
  };
})();
