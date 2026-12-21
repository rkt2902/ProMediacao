// Fixtures e fragmentos da 008 (por cima de catalogo.js da 002, respostas.js da 003, cliente.js da 005a e
// publico.js da 006a). Dados fictícios. Hoje é 16 dez 2026; cliente Maria do Carmo Figueiredo.
// As contagens de dias ("Renova em 24 dias") são da app, a partir da data indicada pela cliente; o servidor nunca
// calcula a data seguinte.

window.SEG = {
  hoje: '16 dez 2026',
  // [id, tipo, seguradora, data, dias (negativo = passada), prémio, nota, registado, alterado]
  lista: [
    { id: 'auto', tipo: 'Automóvel', seg: 'Fidelidade', data: '9 jan 2027', dias: 24, premio: '412,30', nota: 'Carro da família. O pagamento é anual, por débito direto.', reg: '12 nov 2026', alt: '2 dez 2026' },
    { id: 'casa', tipo: 'Multirriscos Habitação', seg: 'Ageas', data: '3 fev 2027', dias: 49, premio: '286,00', nota: '', reg: '12 nov 2026' },
    { id: 'saude', tipo: 'Saúde', seg: 'Médis', data: '1 abr 2027', dias: 106, premio: '', nota: '', reg: '20 nov 2026' },
    { id: 'at', tipo: 'Acidentes de Trabalho (prémio variável)', seg: 'Caravela, Companhia de Seguros, S.A., sucursal do Porto', outra: true, data: '30 jun 2027', dias: 196, premio: '1 140,00', nota: 'Seguro da empregada doméstica, com o recibo de vencimento enviado todos os meses ao mediador antigo.', reg: '20 nov 2026' },
    { id: 'pets', tipo: 'Pets', seg: 'Allianz', data: '4 dez 2026', dias: -12, premio: '96,00', nota: 'Cão: Tejo.', reg: '25 nov 2026' },
  ],
  por: (id) => SEG.lista.find((s) => s.id === id),
  nb: (k, um, varios) => `${k}&nbsp;${k === 1 ? um : varios}`,
  // Texto da renovação (2.1): N ≥ 2 dias, amanhã, hoje, ou data passada
  quando: (d) => d < 0 ? `Data passada há ${SEG.nb(-d, 'dia', 'dias')}` : d === 0 ? 'Renova hoje' : d === 1 ? 'Renova amanhã' : `Renova em ${SEG.nb(d, 'dia', 'dias')}`,
  janela: (d) => d < 0 ? 'passada' : d <= 60 ? 'perto' : 'longe',
  icone: (d) => d < 0 ? IC.aviso : d <= 60 ? IC.pendente : '',

  // Linha da lista (2.1): tipo, seguradora (1 linha com reticências), renovação, seguir
  linha: (s, o = {}) => {
    const j = SEG.janela(s.dias);
    const ic = SEG.icone(s.dias);
    return `<div class="seg-l ${o.realce ? 'realce-linha' : ''} ${o.foco ? 'foco' : ''}"${o.realce ? ' id="novo"' : ''} role="link" aria-label="${s.tipo}, ${s.seg}. ${SEG.quando(s.dias)}, ${s.data}.">
      <div class="tx"><p class="corpoForte um">${s.tipo}</p><p class="corpo media um">${s.seg}</p></div>
      <div class="renov ${j}"><span class="corpoPequeno quando">${ic ? `<span class="ic">${ic}</span>` : ''}<span>${SEG.quando(s.dias)}</span></span><span class="registo tenue data">${s.data}</span></div>
      <span class="ic seguir">${IC.seguir}</span></div>`;
  },
  // Grupos (2.2): nos próximos 60 dias, mais tarde, data a atualizar. Grupo sem seguros não aparece.
  grupos: (lista, o = {}) => {
    const g = [
      ['Renovam nos próximos 60 dias', lista.filter((s) => s.dias >= 0 && s.dias <= 60), ''],
      ['Renovam mais tarde', lista.filter((s) => s.dias > 60), ''],
      ['Data a atualizar', lista.filter((s) => s.dias < 0), 'A data de renovação já passou. Abra o seguro e indique a data nova para voltar a receber avisos.'],
    ];
    return `<div class="grupos-s">${g.filter(([, l]) => l.length).map(([t, l, apoio]) => `<section class="grupo-s">
      <div class="grupo-cab"><h2 class="rotulo media">${t}</h2><span class="registo tenue">${l.length}</span></div>
      ${apoio ? `<p class="corpoPequeno media apoio-g">${apoio}</p>` : ''}
      <div>${l.map((s) => SEG.linha(s, { realce: o.realce === s.id, foco: o.foco === s.id })).join('')}</div></section>`).join('')}</div>`;
  },
  skelLinhas: (n = 3) => `<div class="grupos-s" aria-busy="true" aria-label="A carregar os seus seguros"><div class="grupo-cab" style="padding-top:0"><div class="esq l-peq" style="width:40%"></div></div>
    ${Array.from({ length: n }, (_, i) => `<div class="seg-l"><div class="tx"><div class="esq l-corpo" style="width:${[55, 70, 40][i % 3]}%"></div><div class="esq l-corpo mt8" style="width:${[35, 45, 30][i % 3]}%"></div></div>
      <div class="renov"><div class="esq l-peq" style="width:70%"></div><div class="esq l-peq" style="width:45%"></div></div><span></span></div>`).join('')}</div>`,

  // Linha de estado da renovação (cabeça do detalhe)
  estado: (s) => {
    const ic = SEG.icone(s.dias) || IC.pendente;
    return `<p class="estado-r ${SEG.janela(s.dias)} mt16"><span class="corpo quando"><span class="ic">${ic}</span><span>${SEG.quando(s.dias)}</span></span></p>`;
  },
  // Dados (lista de definição com rótulo de categoria curta)
  dados: (s) => `<dl class="dados">
      <div><dt class="rotulo">Renovação</dt><dd><p class="corpo">${s.data}</p><p class="corpoPequeno nota-v">Data indicada por si. A app não a confirma com a seguradora.</p></dd></div>
      <div><dt class="rotulo">Prémio anual</dt><dd>${s.premio ? `<p class="corpo">${s.premio}&nbsp;€</p>` : '<p class="corpo sem">Não indicado</p>'}</dd></div>
      <div><dt class="rotulo">Nota</dt><dd>${s.nota ? `<p class="corpo">${s.nota}</p>` : '<p class="corpo sem">Sem nota</p>'}</dd></div>
    </dl>
    <p class="registo tenue mt12"><span class="nw">Registado a ${s.reg}</span>${s.alt ? ` · <span class="nw">Alterado a ${s.alt}</span>` : ''}</p>`,
  // Pedidos do mesmo tipo (3.1): ligações aos ecrãs que já existem
  PEDIDOS: {
    auto: [
      ['Pedido público em Braga', 'Prémio confirmado por Ribeira Seguros', 'Publicado a 3 dez 2026', ''],
      ['Pedido do escritório Ribeira Seguros', '3 de 6 itens respondidos', 'Pedido a 27 nov 2026', ''],
    ],
    saude: [['Pedido do escritório Gabinete de Mediação de Seguros Vale do Sousa &amp; Filhos, Lda.', 'Ainda não respondeu · 4 itens', 'Pedido a 22 nov 2026', '']],
    casa: [], at: [], pets: [],
  },
  // Frase neutra (5.2): só diz os caminhos que existem para este tipo (pedido público só Automóvel e Multirriscos).
  neutra: (s) => (s.id === 'auto' || s.id === 'casa')
    ? 'Pode fazer um pedido a um escritório à sua escolha ou publicar um pedido público. A decisão é sua. Não é aconselhamento.'
    : 'Pode fazer um pedido a um escritório à sua escolha. A decisão é sua. Não é aconselhamento.',
  pedidos: (s, off = false) => {
    const l = SEG.PEDIDOS[s.id] || [];
    const rows = l.map(([t, est, data, tag]) => `<div class="ped-t" role="link"><div class="tx"><div class="nome-tag"><p class="corpoForte destino">${t}</p>${tag ? C.tag(tag) : ''}</div>
      <div class="meta mt4"><span class="corpoPequeno media">${est}</span><span class="registo tenue">${data}</span></div></div><span class="ic seguir">${IC.seguir}</span></div>`).join('');
    const vazio = `<p class="corpo">Ainda não fez pedidos de ${s.tipo} pela app.</p>`;
    return C.seccao('Pedidos do mesmo tipo', l.length ? String(l.length) : '', `<div class="${l.length ? 'mt16' : 'mt24'}">${l.length ? `<div class="regua-t">${rows}</div>` : vazio}</div>
      <div class="neutro"><p class="corpoPequeno media">${SEG.neutra(s)}</p>
      ${btn('Novo pedido', 'contorno', IC.seta)}</div>`, 'pedidos');
  },
  // Corpo do detalhe (igual na folha lateral e na página do telemóvel)
  detalhe: (s, o = {}) => {
    const passada = s.dias < 0;
    const aviso = passada ? R.aviso(IC.aviso, '<p class="corpoForte">A data de renovação já passou.</p><p class="corpoPequeno mt4">Se o seguro renovou, indique a data nova para voltar a receber avisos.</p>', btn('Atualizar a data', o.off ? 'desativado' : 'contorno'), 'mt24') : '';
    const acoes = o.acoesNoFluxo ? `<div class="par-s mt24">${btn('Editar', o.off ? 'desativado' : 'contorno')}${btn('Apagar', o.off ? 'desativado' : 'contorno perigo')}</div>${o.off ? '<p class="razao mt8">Sem ligação. Pode editar ou apagar quando a ligação voltar.</p>' : ''}` : '';
    return `<p class="corpo media" style="overflow-wrap:anywhere">${s.seg}</p>${SEG.estado(s)}${aviso}
      <div class="mt24">${SEG.dados(s)}</div>${acoes}${SEG.pedidos(s, o.off)}`;
  },
  detalheSkel: () => `<div aria-busy="true"><div class="esq l-corpo w40"></div><div class="esq l-peq w50 mt16"></div>
    <div class="dados mt24">${[60, 30, 70].map((w) => `<div><div class="esq l-peq" style="width:70%"></div><div class="esq l-corpo" style="width:${w}%"></div></div>`).join('')}</div>
    <div class="seccao"><div class="esq l-titulo w50"></div><div class="esq l-corpo w80 mt24"></div><div class="esq l-corpo w60 mt12"></div></div></div>`,

  // ---------- Formulário ----------
  esc: (rot, valor, o = {}) => `<div class="campo ${o.erro ? 'erro' : ''}"><label class="rotulo">${rot}</label>
    ${o.ajuda ? `<p class="corpoPequeno media ajuda">${o.ajuda}</p>` : ''}
    <div class="caixa-esc ${o.erro ? 'erro' : ''} ${o.pre ? 'preenchido' : ''} ${o.ativa ? 'ativa' : ''}"><span class="valor corpo ${valor ? '' : 'vazio'}">${valor || ''}</span>${ta('', valor ? 'Alterar' : 'Escolher')}</div>
    ${o.erro ? `<p class="msg-erro"><span class="ic">${IC.erro}</span><span>${o.erro}</span></p>` : ''}${o.pos || ''}</div>`,
  texto: (rot, valor, o = {}) => `<div class="campo ${o.erro ? 'erro' : ''} ${o.cls || ''}"><div class="linha-c2"><label class="rotulo">${rot}${o.opcional ? ' <span class="opc">(opcional)</span>' : ''}</label>${o.conta ? `<span class="registo contagem">${o.conta}</span>` : ''}</div>
    ${o.ajuda ? `<p class="corpoPequeno media ajuda">${o.ajuda}</p>` : ''}
    <div class="caixa ${o.caixa || ''} ${o.pre ? 'preenchido' : ''}"><span class="valor corpo ${valor ? '' : 'vazio'}">${valor || '.'}</span>${o.sufixo ? `<span class="corpo sufixo">${o.sufixo}</span>` : ''}</div>
    ${o.erro ? `<p class="msg-erro"><span class="ic">${IC.erro}</span><span>${o.erro}</span></p>` : ''}</div>`,
  data: (d, m, a, o = {}) => `<fieldset class="data-f ${o.erro ? 'erro' : ''}" id="data"><legend class="rotulo">Data de renovação</legend>
    <p class="corpoPequeno media mt4">Está nas condições particulares ou no aviso de pagamento.</p>
    <div class="data-3"><div class="campo dia"><label class="rotulo">Dia</label><div class="caixa"><span class="valor corpo ${d ? '' : 'vazio'}">${d || '.'}</span></div></div>
      <div class="campo mes"><label class="rotulo">Mês</label><div class="caixa"><span class="valor corpo ${m ? '' : 'vazio'}">${m || '.'}</span></div></div>
      <div class="campo ano"><label class="rotulo">Ano</label><div class="caixa"><span class="valor corpo ${a ? '' : 'vazio'}">${a || '.'}</span></div></div></div>
    ${o.erro ? `<p class="msg-erro"><span class="ic">${IC.erro}</span><span>${o.erro}</span></p>` : ''}
    ${o.aviso ? `<p class="msg-aviso"><span class="ic">${IC.aviso}</span><span>${o.aviso}</span></p>` : ''}
    <p class="corpoPequeno media indicada">Data indicada por si. A app não a confirma com a seguradora.</p></fieldset>`,
};
