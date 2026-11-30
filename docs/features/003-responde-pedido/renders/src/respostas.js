// Fixtures e fragmentos da 003 (por cima de catalogo.js da 002). Dados fictícios; emails em exemplo.pt.
Object.assign(window.IC, {
  camara: '&#xf29b;', // photo_camera_outlined
  carregar: '&#xf478;', // upload_file_outlined
  apagar: '&#xe1bb;', // delete_outline
  descarregar: '&#xeff2;', // download_outlined
  abrir: '&#xe45c;', // open_in_new
  tentar: '&#xe514;', // refresh
  imagem: '&#xf120;', // image_outlined
  pdf: '&#xf2a4;', // picture_as_pdf_outlined
  coberto: '&#xe518;', // remove_circle_outline
  enviar: '&#xf355;', // send_outlined
  arquivo: '&#xe314;', // history
  semCamara: '&#xf222;', // no_photography_outlined
  substituir: '&#xe625;', // swap_horiz
  nuvem: '&#xef64;', // cloud_upload_outlined
});

// Os 6 itens do pedido de Automóvel (lista editada na 002: sem Franquias, com Fotografias)
window.ITENS = {
  cc: { k: 'D', x: 'Dados do tomador (Cartão de Cidadão)' },
  carta: { k: 'D', x: 'Carta de condução' },
  dua: { k: 'D', x: 'Documento Único Automóvel (DUA / livrete)' },
  fotos: { k: 'D', x: 'Fotografias do veículo (frente, traseira e lados)', novo: true },
  morada: { k: 'I', x: 'Morada' },
  coberturas: { k: 'I', x: 'Coberturas pretendidas' },
};

window.R = {
  // Linha de ficheiro. e: ok | enviar | reduzir | falhou | leitura | mediador | preparar | expirada | removido | sem-acoes
  f: (o) => {
    const ic = o.removido ? IC.apagar : o.e === 'falhou' ? IC.erro : o.pdf ? IC.pdf : IC.imagem;
    let meta = '';
    let acoes = '';
    const ta = (icn, t, cls = '') => `<span class="acao ${cls}"><span class="ic">${icn}</span><span class="t">${t}</span></span>`;
    if (o.e === 'ok') {
      meta = `<p class="registo tenue msg-f">${o.meta} · <span style="white-space:nowrap"><span class="ic">${IC.feito}</span>Carregado</span></p>`;
      acoes = o.off ? '' : ta(IC.substituir, 'Substituir') + ta(IC.apagar, 'Remover');
    } else if (o.e === 'enviar') {
      meta = `<p class="registo tenue">A enviar · ${o.pct}%</p><div class="barra-up" role="progressbar" aria-valuenow="${o.pct}"><i style="width:${o.pct}%"></i></div>`;
      acoes = ta(IC.tirar, 'Cancelar');
    } else if (o.e === 'reduzir') {
      meta = `<p class="registo tenue">A reduzir o tamanho (${o.orig})…</p><div class="barra-up"><i style="width:0"></i></div>`;
      acoes = ta(IC.tirar, 'Cancelar');
    } else if (o.e === 'falhou') {
      meta = `<p class="corpoPequeno msg-f">${o.msg || 'Não foi carregado: a ligação falhou.'}</p>`;
      acoes = (o.off ? ta(IC.tentar, 'Tentar novamente', 'off') : ta(IC.tentar, 'Tentar novamente')) + ta(IC.apagar, 'Remover');
    } else if (o.e === 'leitura') {
      meta = `<p class="registo tenue">${o.meta}</p>`;
      acoes = o.apagar === false ? '' : ta(IC.apagar, 'Apagar');
    } else if (o.e === 'mediador' || o.e === 'preparar') {
      meta = `<p class="registo tenue">${o.meta}</p>`;
      acoes = o.e === 'preparar' ? `<span class="acao preparar"><span class="t">A preparar…</span></span>` + ta(IC.descarregar, 'Descarregar') : ta(IC.abrir, 'Abrir') + ta(IC.descarregar, 'Descarregar');
    } else if (o.e === 'expirada') {
      meta = `<p class="corpoPequeno media msg-f"><span class="ic">${IC.pendente}</span>A ligação expirou.</p>`;
      acoes = ta(IC.abrir, 'Abrir de novo') + ta(IC.descarregar, 'Descarregar');
    } else if (o.removido) {
      meta = `<p class="registo tenue">${o.meta}</p>`;
    } else {
      meta = `<p class="registo tenue">${o.meta}</p>`;
    }
    return `<div class="f ${o.e || ''}${o.removido ? ' removido' : ''}"><span class="ic">${ic}</span><div class="nm"><p class="corpo nome-f" title="${o.nome}">${o.nome}</p>${meta}</div>${acoes ? `<div class="acoes-f">${acoes}</div>` : ''}</div>`;
  },
  fich: (rows) => `<div class="fich">${rows.join('')}</div>`,
  // Controlos de envio por tamanho: telemóvel e tablet (câmara) = 2 botões; desktop = zona de largar
  up: (o = {}) => {
    const dis = o.off ? 'desativado' : 'contorno';
    const botoes = `<div class="par-up nao-largo"><div class="btn ${dis}"><span class="ic">${IC.camara}</span>${o.mais ? 'Tirar outra foto' : 'Tirar foto'}</div><div class="btn ${dis}"><span class="ic">${IC.carregar}</span>${o.mais ? 'Escolher outro' : 'Escolher ficheiro'}</div></div>`;
    const largar = `<div class="largar so-largo${o.ativa ? ' ativa' : ''}"><span class="ic g">${IC.nuvem}</span><span class="corpo">${o.ativa ? 'Largue para carregar 2 ficheiros' : o.mais ? 'Arraste mais ficheiros para aqui, ou' : 'Arraste o ficheiro para aqui, ou'}</span>${o.ativa ? '' : `<span class="btn ${dis}"><span class="ic">${IC.carregar}</span>Escolher ficheiro</span>`}</div>`;
    const razao = o.off ? `<p class="razao">Sem ligação. Pode carregar quando a ligação voltar.</p>` : '';
    return `<div>${botoes}${largar}${razao}</div>`;
  },
  // Item de resposta. est: por | ok | coberto | a-carregar
  it: (item, est, palavraEstado, zona, extra = '') => {
    const ic = est === 'ok' ? IC.feito : est === 'coberto' ? IC.coberto : IC.porFazer;
    const nat = item.k === 'D' ? 'Documento' : 'Dado';
    return `<div class="it ${est}" id="${extra}"><span class="ic g">${ic}</span><div style="min-width:0">
      <p class="corpoForte nome-it">${item.x}</p>
      <p class="corpoPequeno linha-estado">${nat} · ${est === 'ok' ? `<b>${palavraEstado}</b>` : palavraEstado}</p>
      ${zona ? `<div class="zona">${zona}</div>` : ''}</div></div>`;
  },
  prog: (feitos, total, cls = '') => `<div class="prog ${cls}" aria-hidden="true">${Array.from({ length: total }, (_, i) => `<i class="${i < feitos ? 'f' : ''}"></i>`).join('')}</div>`,
  campo: (txt, estado) => {
    const pe = estado === 'guardado' ? `<p class="registo guardado"><span class="ic">${IC.feito}</span>Guardado às 10:42</p>`
      : estado === 'a-guardar' ? `<p class="registo guardado">A guardar…</p>`
      : estado === 'offline' ? `<p class="registo guardado"><span class="ic">${IC.offline}</span>Sem ligação: guarda-se quando a ligação voltar.</p>` : '';
    return `<div class="resposta-txt corpo${estado === 'a-guardar' || estado === 'vazio-foco' ? ' foco-campo' : ''}">${txt || '&nbsp;'}</div>${pe}`;
  },
  etapas2: (d1, d2) => `<div class="etapas" role="list" aria-label="Etapas do pedido">
    <div class="et feita" role="listitem"><span class="n">1</span><div><p class="nome">Pedido criado</p><p class="quando"><span class="ic">${IC.feito}</span><span class="registo tenue">${d1}</span></p></div></div>
    <div class="et feita" role="listitem"><span class="n">2</span><div><p class="nome">Documentos enviados</p><p class="quando"><span class="ic">${IC.feito}</span><span class="registo tenue">${d2}</span></p></div></div>
    <div class="et" role="listitem"><span class="n">3</span><div><p class="nome">Em análise pelo mediador</p><p class="quando registo tenue">Por fazer</p></div></div>
    <div class="et" role="listitem"><span class="n">4</span><div><p class="nome">Enviado às seguradoras</p><p class="quando registo tenue">Por fazer</p></div></div>
  </div>`,
  aviso: (ic, html, acoes = '', cls = '') => `<div class="aviso ${cls}"><div class="linha"><span class="ic g">${ic}</span><div>${html}</div></div>${acoes ? `<div class="acoes mt12">${acoes}</div>` : ''}</div>`,
};

// Ficheiros das fixtures
window.FX = {
  cc: { nome: 'Cartão de Cidadão - frente e verso.jpg', meta: 'JPG · 820 KB · do seu dossiê', dossie: ' · do seu dossiê' },
  carta: { nome: 'carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf', pdf: true, meta: 'PDF · 1,8 MB' },
  dua1: { nome: 'IMG_2041.jpg', pct: 45 },
  dua2: { nome: 'IMG_2042.HEIC', orig: '5,1 MB' },
  duaOk: { nome: 'IMG_2041.jpg', meta: 'JPG · 690 KB' },
  duaOk2: { nome: 'IMG_2042.jpg', meta: 'JPG · 710 KB' },
  fotos: [
    { nome: 'Frente.jpg', meta: 'JPG · 940 KB' },
    { nome: 'Traseira.jpg', meta: 'JPG · 880 KB' },
    { nome: 'Lado esquerdo.jpg', meta: 'JPG · 910 KB' },
    { nome: 'Lado direito.jpg', meta: 'JPG · 905 KB' },
  ],
  cp: { nome: 'Condições particulares Fidelidade 2025.pdf', pdf: true, meta: 'PDF · 2,4 MB' },
  morada: 'Rua de Santa Catarina, 312, 3.º Esq.\n4000-447 Porto',
  coberturas: 'Danos próprios com franquia de 2%, quebra de vidros e assistência em viagem. Condutor habitual: eu.',
};
