// Fixtures e fragmentos da 006b (ofertas, escolha, prémio firme), por cima de publico.js da 006a.
// Dados fictícios. O pedido é o Automóvel da Joana em Braga (ref. 7KQ-4M2, publicado a 3 dez 2026, 10:40).
Object.assign(window.IC, {
  coberto: '&#xe518;', // remove_circle_outline (também em respostas.js da 003)
  retirado: '&#xe68c;', // undo
});

window.COB_AUTO = ['Responsabilidade civil', 'Danos próprios', 'Quebra de vidros', 'Assistência em viagem', 'Veículo de substituição'];

// Por ordem de chegada. cob = incluída (1) ou não (0), pela ordem de COB_AUTO.
window.OFS = [
  { n: 1, esc: 'Ribeira Seguros', dist: 'Porto', asf: '407 285 113', quando: '4 dez 2026, 11:02', seg: 'Fidelidade', min: '410', max: '520', mes: '34 a 43', cob: [1, 1, 1, 1, 0], franq: '2% do valor do veículo', ate: '18 dez 2026', nota: 'Com garagem e sem sinistros, o valor final deve ficar perto do mínimo.' },
  { n: 2, esc: 'Gabinete de Mediação de Seguros Vale do Sousa &amp; Filhos, Lda.', dist: 'Porto', asf: '512 004 871', quando: '4 dez 2026, 18:35', seg: 'Ageas', min: '465', max: '590', mes: '39 a 49', cob: [1, 1, 1, 1, 1], franq: '4% do valor do veículo', ate: '12 dez 2026', nota: 'Valor para condutor único com mais de 10 anos de carta. Inclui proteção de bónus; a franquia pode baixar para 2% com um pequeno acréscimo no prémio, se preferir. Confirmo depois de ver os dados.' },
  { n: 3, esc: 'Minho Seguros Mediação', dist: 'Braga', asf: '389 115 240', quando: '5 dez 2026, 09:20', seg: 'Tranquilidade', min: '380', max: '495', mes: '32 a 41', cob: [1, 1, 0, 1, 0], franq: 'Fixa de 300&nbsp;€', ate: '13 dez 2026', nota: '' },
];

const nb = (t) => t.replace(/ (€)/g, '&nbsp;$1');
window.OF = {
  eur: (o) => `${o.min} a ${o.max}&nbsp;€`,
  // Folha da oferta (OfferSheet). 8 linhas fixas, para alinharem entre folhas em largo (subgrid):
  // cabeça, prémio, seguradora, coberturas, franquia, validade, nota, pé.
  // f: { acao: 'escolher' | 'desativado' | '', razao, estado: 'expirada' | 'indisp' | 'escolhida' | 'recusada',
  //      compacto, conf: { valor, linha, motivo }, alterada, total, semNum }
  folha: (o, f = {}) => {
    const total = f.total || 3;
    const inativa = f.estado === 'expirada' || f.estado === 'indisp';
    const carimbo = f.estado === 'expirada' ? F.carimbo('inativo', 'Expirada', IC.pendente)
      : f.estado === 'indisp' ? F.carimbo('inativo', 'Já não disponível', IC.recusado) : '';
    const linhaEsc = f.estado === 'escolhida' ? `<p class="corpoForte of-esc"><span class="ic">${IC.ok}</span><span>Escolheu esta oferta a 5 dez 2026, 18:20</span></p>`
      : f.estado === 'recusada' ? `<p class="corpoForte of-esc"><span class="ic">${IC.recusado}</span><span>Ribeira Seguros recusou o pedido a 8 dez 2026</span></p>` : '';
    const cab = `<div class="of-r of-cab">${f.meta ? `<p class="registo tenue of-meta"><span>${f.meta}</span></p>` : `<p class="registo tenue of-meta"><span>Oferta ${o.n} de ${total}</span><span>Recebida a ${o.quando}</span>${f.alterada ? '<span>Alterada a 4 dez 2026, 15:10</span>' : ''}</p>`}
      ${carimbo ? `<div class="mt8">${carimbo}</div>` : ''}
      <h3 class="subtitulo of-nome">${o.esc}</h3><p class="registo tenue mt4">${o.dist} · N.º ASF ${o.asf}</p>${linhaEsc ? `<div class="mt12">${linhaEsc}</div>` : ''}</div>`;
    if (f.estado === 'indisp') {
      const vazio = '<div class="of-r vazio"></div>';
      return `<section class="of-folha inativa" aria-label="Oferta ${o.n} de ${total}, ${o.esc}">${cab}<div class="of-r of-pre"><p class="corpo media">Esta oferta já não pode ser escolhida.</p></div>${vazio.repeat(6)}</section>`;
    }
    const conf = f.conf ? `<div class="comp"><div><p class="rotulo media">Indicativo</p><p class="subtitulo num">${OF.eur(o)}</p></div>
        <div><p class="rotulo media">Confirmado</p><p class="subtitulo num">${f.conf.valor}&nbsp;€</p></div></div>
      <p class="${f.conf.motivo ? 'corpoForte' : 'corpoPequeno media'} mt8">${f.conf.linha}</p>${f.conf.motivo ? `<p class="corpoPequeno media mt4">Motivo do escritório: ${f.conf.motivo}</p>` : ''}` : '';
    const pre = `<div class="of-r of-pre"><p class="subtitulo num">${OF.eur(o)}</p><p class="corpoPequeno media">por ano · cerca de ${o.mes}&nbsp;€ por mês</p>
      <div class="indic mt8">${C.tag('Indicativo')}<span class="corpoPequeno media">Sujeito a confirmação com os dados completos.</span></div>${conf}</div>`;
    const seg = `<div class="of-r"><p class="rotulo media">Seguradora</p><p class="corpo">${o.seg}</p></div>`;
    if (f.compacto) return `<section class="of-folha compacta${inativa ? ' inativa' : ''}">${cab}${pre}${seg}</section>`;
    const cob = `<div class="of-r"><p class="rotulo media">Coberturas</p><ul class="of-cob">${COB_AUTO.map((c, i) => o.cob[i]
      ? `<li><span class="ic">${IC.check}</span><span>${c}</span></li>`
      : `<li class="sem"><span class="ic">${IC.coberto}</span><span>Sem ${c[0].toLowerCase() + c.slice(1)}</span></li>`).join('')}</ul></div>`;
    const franq = `<div class="of-r"><p class="rotulo media">Franquia</p><p class="corpo">${o.franq}</p></div>`;
    const val = `<div class="of-r"><p class="rotulo media">Válida até</p><p class="corpo">${o.ate}</p>${f.estado === 'expirada' ? '<p class="corpoPequeno media">Já não pode ser escolhida.</p>' : ''}</div>`;
    const nota = `<div class="of-r">${o.nota ? `<div class="of-nota"><p class="rotulo media">Nota do escritório</p><p class="corpo mt4">${o.nota}</p></div>` : '<p class="rotulo media">Nota do escritório</p><p class="corpoPequeno media">Sem nota.</p>'}</div>`;
    let pe = '<div class="of-r of-pe vazio"></div>';
    if (f.acao === 'escolher') pe = `<div class="of-r of-pe">${btn('Escolher esta oferta', 'contorno principal largo')}</div>`;
    if (f.acao === 'desativado') pe = `<div class="of-r of-pe">${btn('Escolher esta oferta', 'desativado principal largo')}${f.razao ? `<p class="razao mt8">${f.razao}</p>` : ''}</div>`;
    return `<section class="of-folha${inativa ? ' inativa' : ''}${f.realce ? ' realce-of' : ''}" aria-label="Oferta ${o.n} de ${total}, ${o.esc}">${cab}${pre}${seg}${cob}${franq}${val}${nota}${pe}</section>`;
  },
  skel: () => `<section class="of-folha" aria-busy="true"><div class="esq l-peq w50"></div><div class="esq l-titulo w70 mt12"></div><div class="esq l-peq w40 mt8"></div>
    <div class="esq l-titulo w50 mt24"></div><div class="esq l-peq w70 mt8"></div>${[60, 40, 80, 50].map((w) => `<div class="esq l-peq w30 mt24"></div><div class="esq l-corpo mt8" style="width:${w}%"></div>`).join('')}</section>`,
  // Linha de estado do pedido público (ícone + frase + apoio)
  estado: (ic, t, apoio, fechado = false, extra = '') => `<div class="estado-pp mt16 ${fechado ? 'fechado' : ''}"><span class="ic">${ic}</span><div><p class="corpoForte">${t}</p>${apoio ? `<p class="corpoPequeno media">${apoio}</p>` : ''}${extra}</div></div>`,
  // Indicativo | Confirmado, na cabeça do pedido (3.8)
  comp: (valor, linha, motivo) => `<div class="comp comp-cab"><div><p class="rotulo media">Indicativo</p><p class="subtitulo num">410 a 520&nbsp;€</p></div>
      <div><p class="rotulo media">Confirmado</p><p class="subtitulo num">${valor}&nbsp;€</p></div></div>
    <p class="${motivo ? 'corpoForte' : 'corpoPequeno media'} mt8">${linha}</p>${motivo ? `<p class="corpoPequeno media">Motivo do escritório: ${motivo}</p>` : ''}`,
  // Par de botões da folha de confirmação: a opção segura primeiro (04/12)
  par: (seguro, acao, clsAcao = 'cheio') => `<div class="par-dlg">${btn(seguro, 'contorno principal')}${btn(acao, `${clsAcao} principal`)}</div>`,
};
window.nb = nb;
