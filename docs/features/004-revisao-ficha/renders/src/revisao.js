// Fixtures e fragmentos da 004a (por cima de catalogo.js da 002 e respostas.js da 003). Dados fictícios.
Object.assign(window.IC, {
  aConfirmar: '&#xf269;', // pending_outlined
  conflito: '&#xe12d;', // call_split
  deNovo: '&#xe523;', // replay
  ler: '&#xefe1;', // document_scanner_outlined
  ver: '&#xf4a1;', // visibility_outlined
  editar: '&#xf00d;', // edit_outlined
  excel: '&#xf41d;', // table_chart_outlined
  regra: '&#xe547;', // rule
  desfocada: '&#xe0ed;', // blur_on
  escura: '&#xef9f;', // dark_mode_outlined
  pequena: '&#xe4bd;', // photo_size_select_small
  cortado: '&#xe1a9;', // crop_free
  verso: '&#xe29a;', // flip
  validade: '&#xe240;', // event_busy
  naoParece: '&#xf073;', // find_in_page_outlined
  tudo: '&#xe1f7;', // done_all
  seta: '&#xe09b;', // arrow_forward
  abrirLista: '&#xe246;', // expand_more
  saude: '&#xf0f2;', // health_and_safety_outlined
  bloqueado: '&#xe0e1;', // block
  guardar: '&#xf334;', // save_outlined
  duvida: '&#xe30b;', // help_outline
  telefone: '&#xf290;', // phone_outlined
  partido: '&#xeeff;', // broken_image_outlined
  ficheiro: '&#xf12d;', // insert_drive_file_outlined
  imagens: '&#xef6a;', // collections_outlined
  anterior: '&#xe15e;', // chevron_left
  semImagem: '&#xf11f;', // image_not_supported_outlined
});

const ta = (ic, t, cls = '') => `<span class="acao ${cls}">${ic ? `<span class="ic">${ic}</span>` : ''}<span class="t">${t}</span></span>`;
const btn = (t, cls = 'contorno', ic = '') => `<div class="btn ${cls}">${ic ? `<span class="ic">${ic}</span>` : ''}${t}</div>`;
window.ta = ta;
window.btn = btn;

// Moldura comum do mediador
window.M = {
  voltar: (t) => `<div class="voltar">${ta(IC.voltar, t)}</div>`,
  pasta: (n = 0) => `<div class="pasta"><div class="separador rotulo">Ribeira Seguros</div><div class="conta"><span class="rotulo nome">Ana Martins</span>${F.sino(n)}${F.sair()}</div></div>`,
  pastaCliente: (n = 1) => `<div class="pasta"><div class="separador rotulo">Os meus dados</div><div class="conta">${F.sino(n)}${F.sair()}</div></div>`,
  seccao: (titulo, registo, corpo, extra = '', id = '') => `<section class="seccao"${id ? ` id="${id}"` : ''}><div class="seccao-cab"><h2 class="subtitulo">${titulo}</h2>${registo ? `<span class="registo tenue">${registo}</span>` : ''}${extra}</div>${corpo}</section>`,
  grupo: (nome, n, corpo, id = '', extra = '') => `<div class="grupo"${id ? ` id="${id}"` : ''}><div class="grupo-cab"><h3 class="rotulo media">${nome}</h3>${n !== '' ? `<span class="registo tenue">${n}</span>` : ''}${extra}</div>${corpo}</div>`,
  nota: (ic, html) => `<div class="nota"><span class="ic">${ic}</span><p class="corpoPequeno media">${html}</p></div>`,
  dlg: (corpo) => `<div class="veu dlg"></div>
    <div class="superficie dialogo nao-compacto" role="dialog" aria-modal="true">${corpo}</div>
    <div class="superficie folha-inferior so-compacto" role="dialog" aria-modal="true">${corpo}</div>`,
  prog: (f, t, cls = '') => R.prog(f, t, cls),
  esqueleto: (n = 4) => `<div class="mt16 regua-t">${[70, 45, 80, 55, 60, 40].slice(0, n).map((w) => `<div class="it"><div class="esq" style="width:var(--icone);height:var(--icone)"></div><div><div class="esq l-corpo" style="width:${w}%"></div><div class="esq l-peq w30 mt8"></div><div class="esq mt12" style="height:var(--alvoMinimo);width:100%"></div></div></div>`).join('')}</div>`,
};

// ---------- Ficheiros recebidos (mediador) com o estado da leitura ----------
// leitura: ok:n | a-ler | falhou | ilegivel | zero | saude | nenhuma
window.FX4 = {
  ccFrente: { nome: 'CC frente.jpg', meta: 'JPG · 1,1 MB · 29 nov 2026, 10:51' },
  ccVerso: { nome: 'CC verso.jpg', meta: 'JPG · 1,0 MB · 29 nov 2026, 10:51' },
  carta: { nome: 'carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf', pdf: true, meta: 'PDF · 1,8 MB · 29 nov 2026, 10:51' },
  dua: { nome: 'Certificado de matrícula AA-12-BC.pdf', pdf: true, meta: 'PDF · 310 KB · 29 nov 2026, 10:52' },
  fotos: ['Frente.jpg', 'Traseira.jpg', 'Lado esquerdo.jpg', 'Lado direito.jpg'].map((n, i) => ({ nome: n, meta: `JPG · ${[940, 880, 910, 905][i]} KB · 29 nov 2026, 10:53` })),
  cp: { nome: 'Condicoes_Particulares_MRH_Fidelidade_2025.pdf', pdf: true, meta: 'PDF · 2,4 MB · 28 nov 2026, 09:31' },
};
window.LEITURA = {
  ok: (n) => `<p class="corpoPequeno leitura ok"><span class="ic">${IC.ler}</span><span>Lido · ${n} ${n === 1 ? 'campo' : 'campos'}</span></p>`,
  'a-ler': () => `<p class="corpoPequeno leitura"><span class="ic">${IC.ler}</span><span>A ler…</span></p>`,
  falhou: () => `<p class="corpoPequeno leitura falhou"><span class="ic">${IC.semImagem}</span><span>Não foi possível ler este documento. Preencha a ficha à mão.</span></p>`,
  ilegivel: () => `<p class="corpoPequeno leitura ilegivel"><span class="ic">${IC.erro}</span><span>Foto ilegível: não se leu a faixa de letras e números do verso.</span></p>`,
  zero: () => `<p class="corpoPequeno leitura"><span class="ic">${IC.ler}</span><span>Lido · 0 campos</span></p>`,
  saude: () => `<p class="corpoPequeno leitura"><span class="ic">${IC.saude}</span><span>Documento de saúde: não é lido pela app.</span></p>`,
  espera: () => `<p class="corpoPequeno leitura"><span class="ic">${IC.pendente}</span><span>À espera de ser lido (abre a ficha para ler)</span></p>`,
};
// Linha de ficheiro do mediador: nome, metadados, leitura; ações Abrir, Descarregar e (quando lido ou falhado) Ler de novo
window.fm = (x, leitura, o = {}) => {
  const ic = x.pdf ? IC.pdf : IC.imagem;
  const [k, n] = (leitura || 'nenhuma').split(':');
  const lt = LEITURA[k] ? LEITURA[k](Number(n)) : '';
  const off = o.off ? 'off' : '';
  const acoes = ta(IC.abrir, 'Abrir', off) + ta(IC.descarregar, 'Descarregar', off);
  const deNovo = !o.leituraSo && ['ok', 'falhou', 'ilegivel', 'zero'].includes(k) ? ta(IC.tentar, 'Ler de novo', off) : '';
  const lt2 = deNovo ? lt.replace('</span></p>', `</span>${deNovo}</p>`) : lt;
  return `<div class="f"><span class="ic">${ic}</span><div class="nm"><p class="corpo nome-f" title="${x.nome}">${x.nome}</p><p class="registo tenue">${x.meta}</p>${lt2}</div><div class="acoes-f">${acoes}</div></div>`;
};

// Item em revisão. est: por | aceite | novo | staged
window.RI = (item, est, palavra, zona, id = '') => {
  const ic = est === 'aceite' ? IC.feito : est === 'novo' || est === 'staged' ? IC.deNovo : IC.porFazer;
  const nat = item.k === 'D' ? 'Documento' : 'Dado';
  const cls = est === 'aceite' ? 'ok' : est === 'novo' || est === 'staged' ? 'novo' : 'por';
  return `<div class="it ${cls}"${id ? ` id="${id}"` : ''}><span class="ic g">${ic}</span><div style="min-width:0">
    <p class="corpoForte nome-it">${item.x}</p>
    <p class="corpoPequeno linha-estado">${nat} · ${est === 'por' ? palavra : `<b>${palavra}</b>`}</p>
    ${zona ? `<div class="zona">${zona}</div>` : ''}</div></div>`;
};
window.revBotoes = (off) => `<div class="par-rev">${btn('Aceitar', off ? 'desativado' : 'contorno', IC.check)}${btn('Pedir de novo', off ? 'desativado' : 'contorno', IC.deNovo)}</div>${off ? '<p class="razao mt4">Sem ligação. Pode decidir quando a ligação voltar.</p>' : ''}`;
window.marcaAviso = (t, d) => `<div class="marca-aviso"><span class="ic">${IC.aviso}</span><div><p class="corpoPequeno"><b>Enviado com aviso:</b> ${t}</p><p class="registo tenue mt4">${d}</p></div></div>`;
window.motivo = (quem, quando, txt, acoes = '') => `<div class="motivo"><div class="de"><p class="rotulo media">${quem}</p><span class="registo tenue">${quando}</span></div><p class="corpo txt-msg">${txt}</p>${acoes ? `<div class="acoes-it mt4">${acoes}</div>` : ''}</div>`;

// ---------- Campos da ficha (FieldRow) ----------
// est: falta | vazio | lido | cliente | confirmado | conflito | invalido | leitura
window.CAMPO = (o) => {
  const icons = { falta: IC.porFazer, vazio: IC.porFazer, lido: IC.aConfirmar, cliente: IC.aConfirmar, confirmado: IC.feito, conflito: IC.conflito, invalido: IC.porFazer, leitura: IC.feito };
  const est = o.est;
  let val = '';
  let origem = '';
  const ver = o.ver === false ? '' : ta(IC.ver, 'Ver');
  const guard = o.guardado ? `<span class="registo guardado">${o.guardado}</span>` : '';
  if (est === 'conflito') {
    val = `<div class="conflito-cx"><div class="cab-c"><span class="ic">${IC.conflito}</span><p class="corpoPequeno"><b>Em conflito:</b> os documentos não dizem o mesmo. Escolha o valor certo.</p></div>
      ${o.ops.map((op, i) => `<div class="op-c${op.on ? ' on' : ''}"><span class="ic">${op.on ? IC.radioOn : IC.radioOff}</span><div><p class="corpoForte">${op.v}</p><p class="corpoPequeno media">${op.o}${op.ver === false ? '' : ' · '}${op.ver === false ? '' : '<span class="acao" style="min-height:0;padding:0;display:inline"><span class="t">Ver</span></span>'}</p></div></div>`).join('')}
      <div class="op-c"><span class="ic">${IC.radioOff}</span><div><p class="corpo">Escrever outro valor</p></div></div></div>`;
  } else if (est === 'leitura') {
    val = `<p class="corpo vcaixa leitura-so">${o.v || '—'}</p>`;
    origem = o.o ? `<p class="corpoPequeno origem">${o.o}</p>` : '';
  } else {
    const cls = est === 'lido' ? 'lido' : '';
    val = `<div class="corpo vcaixa ${cls}${o.foco ? ' foco-campo' : ''}${o.erroCampo ? ' erro' : ''}">${o.v || '&nbsp;'}</div>`;
    if (est === 'lido') origem = `<div class="corpoPequeno origem"><span><b>A confirmar</b> · Lido de ${o.doc}${o.semVal ? ' · sem validação automática' : ''}</span>${ver}${guard}</div>`;
    if (est === 'cliente') origem = `<div class="corpoPequeno origem"><span><b>A confirmar</b> · Escrito pelo cliente</span>${o.off ? ta(IC.check, 'Confirmar', 'off') : ta(IC.check, 'Confirmar')}${guard}</div>`;
    if (est === 'confirmado') origem = `<div class="corpoPequeno origem"><span>Confirmado · ${o.de}</span>${o.doc ? ver : ''}${guard}</div>`;
    if (est === 'falta') origem = `<div class="corpoPequeno origem"><span><b>Em falta</b></span>${o.aLer ? `<span class="registo tenue">A ler ${o.aLer}…</span>` : ''}${guard}</div>`;
    if (est === 'vazio' && (guard || o.aLer)) origem = `<div class="corpoPequeno origem">${o.aLer ? `<span class="registo tenue">A ler ${o.aLer}…</span>` : ''}${guard}</div>`;
    if (o.ensinar) origem += o.ensinar;
    if (est === 'invalido') origem = `<div class="candidato"><p class="msg-erro"><span class="ic">${IC.erro}</span><span>Valor lido: ${o.cand} (inválido). ${o.motivo}</span></p>
      <div class="corpoPequeno origem"><span>Lido de ${o.doc}. O campo fica vazio até escrever o valor certo.</span>${ver}</div></div>`;
    if (o.erroGuardar) origem = `<p class="msg-erro mt4"><span class="ic">${IC.erro}</span><span>Não guardado: a ligação falhou. O que escreveu continua no campo.</span></p><div class="acoes-it">${ta(IC.tentar, 'Tentar de novo')}</div>`;
  }
  const extra = o.extra || '';
  return `<div class="cp-l ${est}"${o.id ? ` id="${o.id}"` : ''}><span class="ic g">${icons[est]}</span>
    <div class="rot"><p class="rotulo media">${o.r}</p>${o.ob ? '<span class="registo tenue ob">obrigatório</span>' : ''}</div>
    <div class="val">${val}${origem}${extra}</div></div>`;
};

// ---------- Imagens fictícias de documentos ----------
window.DOC = {
  ccVersoCampos: `<div style="display:grid;grid-template-columns:1fr 1fr;gap:4px 16px;font-size:10px;line-height:13px">
      <div class="alvo-nif"><span style="opacity:.7">NIF</span><br><b style="font-size:13px">213456789</b></div>
      <div><span style="opacity:.7">N.º Seg. Social</span><br><b style="font-size:13px">12010987654</b></div>
      <div><span style="opacity:.7">N.º Utente de Saúde</span><br><b style="font-size:13px">187654321</b></div>
      <div><span style="opacity:.7">Altura</span><br><b style="font-size:13px">1,62</b></div></div>`,
  mrz: ['I&lt;PRT123456789&lt;ZX49&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;', '5803143F3106213PRT&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;&lt;6', 'FIGUEIREDO&lt;&lt;MARIA&lt;DO&lt;CARMO&lt;&lt;&lt;&lt;'],
};
// Página inteira do documento, reduzida à largura da margem, com o resto velado e a caixa do campo
DOC.paginaCcVerso = (caixa) => `<div class="pagina-doc${caixa ? ' com-alvo' : ''}"><div class="cc-img doc-img cc">
    <div style="display:flex;gap:12px"><div style="flex:1">${DOC.ccVersoCampos}</div></div>
    <div class="mrz" style="position:absolute;left:5%;bottom:6%;font-size:12px;line-height:17px;letter-spacing:1.5px">${DOC.mrz.join('<br>')}</div>
    </div></div>`;
DOC.paginaCcFrente = (caixa) => `<div class="pagina-doc"><div class="cc-img doc-img cc">
    <div style="display:flex;gap:12px;font-size:10px;line-height:13px"><div style="width:30%;aspect-ratio:3/4;background:#B9C2C4"></div>
    <div><span style="opacity:.7">Apelido(s)</span><br><b style="font-size:12px">FIGUEIREDO</b><br><span style="opacity:.7">Nome(s)</span><br><b style="font-size:12px">MARIA DO CARMO</b><br>
    <span style="opacity:.7">Sexo · Nacionalidade</span><br><b>F · PRT</b><br><span style="opacity:.7">Data de nascimento</span><br><b style="font-size:12px">14 08 1958</b></div></div>
    ${caixa ? `<div class="caixa-campo velado" style="${caixa}"></div>` : ''}</div></div>`;
DOC.paginaDua = (caixa) => `<div class="pagina-doc"><div class="folha-a4 doc-img pdf">
    <p style="font-size:12px;font-weight:700">CERTIFICADO DE MATRÍCULA</p><p style="opacity:.7">Instituto dos Registos e do Notariado</p><br>
    <p>(A) Matrícula <b style="font-size:11px">AA-12-BC</b></p><p>(B) Data da 1.ª matrícula <b>15-05-2019</b></p><p>(D.1) Marca <b>RENAULT</b></p><p>(D.3) Modelo <b>CLIO 1.0 TCE</b></p><p>(J) Categoria <b>M1</b></p><p>(P.1) Cilindrada <b>999</b></p><br><p style="opacity:.6">Documento emitido eletronicamente.</p>
    ${caixa ? `<div class="caixa-campo velado" style="${caixa}"></div>` : ''}</div></div>`;
DOC.paginaCp = (caixa) => `<div class="pagina-doc"><div class="folha-a4 doc-img pdf">
    <p style="font-size:12px;font-weight:700">Fidelidade</p><p style="opacity:.7">Fidelidade - Companhia de Seguros, S.A. · NIPC 500 918 880</p><br>
    <p style="font-weight:700">CONDIÇÕES PARTICULARES · MULTIRRISCOS HABITAÇÃO</p><p>Apólice n.º MR 63 004 812 77</p><p>Início 01-03-2025 · Termo 28-02-2026</p><br>
    <p>Capital do Edifício 185.000,00 €</p><p>Valor dos Bens Móveis 25.000,00 €</p><p>Prémio Comercial 312,40 €</p><p>Prémio Total <b>348,20 €</b></p>
    ${caixa ? `<div class="caixa-campo velado" style="${caixa}"></div>` : ''}</div></div>`;
// Recortes (zona ampliada do documento, com a caixa do campo)
DOC.recorte = (tipo, alto = false) => {
  const big = (t) => `<p style="font-size:24px;line-height:32px;font-weight:700"><i class="alvo">${t}</i></p>`;
  const leg = (t) => `<p style="font-size:11px;line-height:16px;opacity:.7">${t}</p>`;
  const mrz = (pre, alvo, pos) => `<p class="mrz">${pre}<i class="alvo">${alvo}</i>${pos}</p>`;
  const R2 = {
    nome: ['cc', leg('Verso · faixa de baixo, linha 3') + mrz('', 'FIGUEIREDO&lt;&lt;MARIA&lt;DO&lt;CARMO', '&lt;&lt;')],
    sexo: ['cc', leg('Verso · faixa de baixo, linha 2') + mrz('5803143', 'F', '3106213PRT')],
    nac: ['cc', leg('Verso · faixa de baixo, linha 2') + mrz('5803143F3106213', 'PRT', '&lt;&lt;')],
    doc: ['cc', leg('Verso · faixa de baixo, linha 1') + mrz('I&lt;PRT', '123456789&lt;ZX4', '9&lt;&lt;')],
    validade: ['cc', leg('Verso · faixa de baixo, linha 2') + mrz('5803143F', '310621', '3PRT')],
    nascMrz: ['cc', leg('Verso · faixa de baixo, linha 2') + mrz('', '580314', '3F3106213PRT')],
    nascFrente: ['cc', leg('Frente · Data de nascimento') + big('14 08 1958')],
    ss: ['cc', leg('Verso · N.º Seg. Social') + big('12010987654')],
    utente: ['cc', leg('Verso · N.º Utente de Saúde') + big('187654321')],
    nif: ['cc', leg('Verso · NIF') + `<p style="font-size:24px;line-height:32px;font-weight:700"><i class="alvo" style="filter:blur(.5px)">213456789</i></p>`],
    matricula: ['pdf', leg('Página 1 · (A) Matrícula') + big('AA-12-BC')],
    marca: ['pdf', leg('Página 1 · (D.1) Marca, (D.3) Modelo') + `<p style="font-size:18px;line-height:26px"><i class="alvo"><b>RENAULT</b> · <b>CLIO 1.0 TCE</b></i></p>`],
    dataMat: ['pdf', leg('Página 1 · (B) Data da 1.ª matrícula') + big('15-05-2019')],
    premio: ['pdf', leg('Página 1') + `<p style="font-size:15px;line-height:22px">Prémio Comercial 312,40 €</p><p style="font-size:15px;line-height:22px"><i class="alvo">Prémio Total <b>348,20 €</b></i></p>`],
  }[tipo];
  return `<div class="recorte doc-img ${R2[0]}${alto ? ' alto' : ''}"><div class="conteudo">${R2[1]}</div></div>`;
};

// Fichas: os campos de cada estado (F1 = Maria do Carmo Figueiredo, Automóvel)
window.FICHA1 = (s = {}) => {
  const fin = !!s.final; // revisão final feita: lidos confirmados
  const lido = (r, v, doc, extra = {}) => fin ? { r, v, est: 'confirmado', de: `Lido de ${doc}`, doc, ...extra } : { r, v, est: 'lido', doc, ...extra };
  const tom = [
    lido('Nome completo', 'Maria do Carmo Figueiredo', 'Cartão de Cidadão (frente e verso)', { ob: true }),
    lido('Sexo', 'Feminino', 'Cartão de Cidadão (verso)'),
    lido('Nacionalidade', 'Portuguesa', 'Cartão de Cidadão (verso)'),
    s.nif === 'corrigido' || fin ? { r: 'NIF', ob: true, v: '213 456 789', est: 'confirmado', de: 'Editado pelo mediador', guardado: s.nif === 'corrigido' ? `<span class="ic">${IC.feito}</span>Guardado às 15:31` : '' }
      : { r: 'NIF', ob: true, est: 'invalido', cand: '213 456 780', motivo: 'O NIF não é válido.', doc: 'Cartão de Cidadão (verso)', id: 'nif', foco: s.nif === 'foco' },
    fin && s.conflito !== 'aberto' ? { r: 'Data de nascimento', ob: true, v: '14/03/1958', est: 'confirmado', de: 'Escolhido pelo mediador · Lido de Cartão de Cidadão (verso)', doc: 'x' }
      : { r: 'Data de nascimento', ob: true, est: 'conflito', id: 'nasc', ops: [{ v: '14/03/1958', o: 'Lido de Cartão de Cidadão (verso, faixa de baixo)' }, { v: '14/08/1958', o: 'Lido de Cartão de Cidadão (frente)' }] },
    s.morada === 'confirmado' || fin ? { r: 'Morada', ob: true, v: 'Rua de Santa Catarina, 312, 3.º Esq.\n4000-447 Porto', est: 'confirmado', de: 'Escrito pelo cliente' }
      : { r: 'Morada', ob: true, v: 'Rua de Santa Catarina, 312, 3.º Esq.\n4000-447 Porto', est: 'cliente', off: s.off },
    lido('N.º do documento', '12345678 9 ZX4', 'Cartão de Cidadão (verso)'),
    lido('Validade', '21/06/2031', 'Cartão de Cidadão (verso)'),
    lido('N.º de Segurança Social', '12010987654', 'Cartão de Cidadão (verso)', { semVal: true }),
    lido('N.º de utente de saúde', '187654321', 'Cartão de Cidadão (verso)', { semVal: true }),
    s.off ? { r: 'Email', id: 'email', v: 'maria.figueiredo@exemplo.pt', est: 'confirmado', de: 'Editado pelo mediador', foco: true, guardado: `<span class="ic">${IC.offline}</span>Por guardar` }
      : s.erroGuardar ? { r: 'Email', id: 'email', v: 'maria.figueiredo@exemplo.pt', est: 'confirmado', de: 'Editado pelo mediador', erroCampo: true, erroGuardar: true }
      : { r: 'Email', id: 'email', v: 'maria.figueiredo@exemplo.pt', est: 'confirmado', de: 'Editado pelo mediador', guardado: s.guardado ? `<span class="ic">${IC.feito}</span>Guardado às 15:24` : '' },
    { r: 'Telefone', est: 'vazio' },
  ];
  if (s.aLer) { [0, 1, 2, 6, 7, 8, 9].forEach((i) => { tom[i] = { r: tom[i].r, ob: tom[i].ob, est: tom[i].ob ? 'falta' : 'vazio', aLer: i === 0 ? '' : 'o verso do Cartão de Cidadão' }; }); tom[0] = { r: 'Nome completo', ob: true, v: 'Maria do Carmo Figueiredo', est: 'lido', doc: 'Cartão de Cidadão (frente)' }; tom[3] = { r: 'NIF', ob: true, est: 'falta', aLer: 'o verso do Cartão de Cidadão' }; tom[4] = { r: 'Data de nascimento', ob: true, v: '14/08/1958', est: 'lido', doc: 'Cartão de Cidadão (frente)' }; }
  const seg = [
    { r: 'Tipo', ob: true, v: 'Automóvel', est: 'confirmado', de: 'Do pedido' },
    s.inicio ? { r: 'Data de início pretendida', ob: true, v: '01/01/2027', est: 'confirmado', de: 'Editado pelo mediador' } : { r: 'Data de início pretendida', ob: true, est: 'falta', id: 'inicio' },
  ];
  const apol = [{ r: 'Seguradora', est: 'vazio' }, { r: 'N.º da apólice', est: 'vazio' }, { r: 'Início', est: 'vazio' }, { r: 'Fim', est: 'vazio' }, { r: 'Prémio', est: 'vazio' }];
  const auto = [
    lido('Matrícula', 'AA-12-BC', 'Certificado de matrícula, p. 1', { ob: true }),
    lido('Marca e modelo', 'Renault Clio 1.0 TCe', 'Certificado de matrícula, p. 1', { ob: true }),
    lido('Data da matrícula', '15/05/2019', 'Certificado de matrícula, p. 1', { ob: true }),
    { r: 'N.º da carta de condução', ob: true, v: 'P-1234567 8', est: 'confirmado', de: 'Editado pelo mediador' },
    { r: 'Data da carta de condução', ob: true, v: '02/07/1979', est: 'confirmado', de: 'Editado pelo mediador' },
    s.cob === 'confirmado' || fin ? { r: 'Coberturas pretendidas', ob: true, v: 'Danos próprios com franquia de 2%, quebra de vidros e assistência em viagem. Condutor habitual: eu.', est: 'confirmado', de: 'Escrito pelo cliente' }
      : { r: 'Coberturas pretendidas', ob: true, v: 'Danos próprios com franquia de 2%, quebra de vidros e assistência em viagem. Condutor habitual: eu.', est: 'cliente', off: s.off },
    { r: 'Franquias (danos próprios)', est: 'vazio' },
    { r: 'Condutor diferente do tomador', v: 'Não', est: 'confirmado', de: 'Editado pelo mediador' },
  ];
  if (s.aLer) [0, 1, 2].forEach((i) => { auto[i] = { r: auto[i].r, ob: true, est: 'falta', aLer: 'o certificado de matrícula' }; });
  if (s.leitura) [tom, seg, apol, auto].forEach((b) => b.forEach((c, i) => { b[i] = { r: c.r, ob: c.ob, est: 'leitura', v: c.v || (c.est === 'conflito' ? '14/03/1958' : c.r === 'NIF' ? '213 456 789' : c.r === 'Data de início pretendida' ? '01/01/2027' : ''), o: c.de || (c.doc ? `Lido de ${c.doc}` : c.est === 'cliente' ? 'Escrito pelo cliente' : c.est === 'conflito' ? 'Escolhido pelo mediador' : c.r === 'NIF' || c.r === 'Data de início pretendida' ? 'Editado pelo mediador' : '') }; }));
  return { tom, seg, apol, auto };
};

// ---------- Cliente: ficheiro do upload à verificação (tarefa 9, regra "Feedback e estados") ----------
// Um ficheiro diz sempre em que passo está, numa só linha de metadado (registo), com ícone + palavra:
//   preparar → enviar (barra de bytes) → fila → verificar → verificado | carregado (verificação não correu)
//   | duv (dúvida, carregado, à espera da escolha) → mantido (com aviso) | bloq (retirado) | recusado (nunca subiu) | info
const contacto = `<div class="contacto"><p class="corpoPequeno">Acha que está correto? Fale com a sua mediadora, Ana Martins.</p><div class="acoes-it">${ta(IC.telefone, '912 345 678')}${ta(IC.email, 'ana.martins@ribeira.exemplo.pt')}</div></div>`;
window.VF_CONTACTO = contacto;
const passo = (ic, t, cls = '') => `<span class="passo ${cls}"><span class="ic">${ic}</span>${t}</span>`;
window.VF = (o) => {
  const v = o.v === 'ok' ? 'verificado' : o.v;
  const ic = o.pdf ? IC.pdf : o.docx ? IC.ficheiro : IC.imagem;
  const m = o.meta ? `${o.meta} · ` : '';
  const subst = ta(IC.substituir, 'Substituir') + ta(IC.apagar, 'Remover');
  let meta = '';
  let acoes = '';
  let bloco = '';
  if (v === 'preparar') { meta = `<p class="registo tenue">${m}A preparar…</p>`; acoes = ta(IC.tirar, 'Cancelar'); }
  if (v === 'enviar') { meta = `<p class="registo tenue">${m}A enviar · ${o.pct} %</p><div class="barra-up" role="progressbar" aria-valuenow="${o.pct}"><i style="width:${o.pct}%"></i></div>`; acoes = ta(IC.tirar, 'Cancelar'); }
  if (v === 'fila') { meta = `<p class="registo tenue msg-f">${m}${passo(IC.pendente, 'Na fila para verificar')}</p>`; acoes = ta(IC.apagar, 'Remover'); }
  if (v === 'verificar') { meta = `<p class="registo tenue msg-f">${m}${passo(IC.ler, 'A verificar…', 'ativo')}</p>`; acoes = ta(IC.apagar, 'Remover'); }
  if (v === 'verificado') { meta = `<p class="registo tenue msg-f">${m}${passo(IC.feito, 'Verificado', 'feito')}</p>`; acoes = o.semAcoes ? '' : subst; }
  if (v === 'carregado') { meta = `<p class="registo tenue msg-f">${m}${passo(IC.ok, 'Carregado')}</p>`; acoes = subst; }
  if (v === 'info') {
    meta = `<p class="registo tenue msg-f">${m}${passo(IC.feito, 'Verificado', 'feito')}</p>`; acoes = subst;
    bloco = `<div class="verif info"><p class="corpoPequeno msg-v"><span class="ic">${o.icv}</span><span>${o.t}</span></p></div>`;
  }
  if (v === 'mantido') {
    meta = `<p class="registo tenue msg-f">${m}${passo(IC.aviso, 'Com aviso', 'av')}</p>`; acoes = subst;
    bloco = `<div class="verif mantido"><p class="corpoPequeno msg-v"><span>${o.t} Manteve ${o.foto === false ? 'este ficheiro' : 'esta foto'}.</span></p></div>`;
  }
  if (v === 'bloq') {
    meta = `<p class="registo tenue msg-f">${m}${passo(IC.bloqueado, 'Retirado', 'retirado')}</p>`;
    bloco = `<div class="verif bloq" role="alert"><p class="corpoPequeno msg-v"><span class="ic">${o.icv}</span><span>${o.t}</span></p><p class="corpoPequeno exp">${o.exp}</p>
      <div class="acoes-v">${btn(o.acao || 'Carregar outro', 'contorno', IC.carregar)}</div>${o.semContacto ? '' : contacto}</div>`;
  }
  if (v === 'recusado') {
    meta = `<p class="registo tenue msg-f">${m}${passo(IC.bloqueado, 'Não carregado', 'retirado')}</p>`;
    bloco = `<div class="verif bloq" role="alert"><p class="corpoPequeno msg-v"><span class="ic">${o.icv}</span><span>${o.t}</span></p><p class="corpoPequeno exp">${o.exp}</p>
      <div class="acoes-v">${btn(o.acao || 'Carregar outro', 'contorno', IC.carregar)}</div></div>`;
  }
  if (v === 'duv') {
    const foto = o.foto !== false;
    meta = `<p class="registo tenue msg-f">${m}${passo(IC.ok, 'Carregado')} · à espera da sua escolha</p>`;
    bloco = `<div class="verif duv" role="status"><p class="corpoPequeno msg-v"><span class="ic">${o.icv}</span><span>${o.t}</span></p><p class="corpoPequeno exp">${o.exp}</p>
      <div class="acoes-v">${btn(foto ? 'Carregar outra' : 'Carregar outro', 'contorno', IC.carregar)}${ta(IC.check, foto ? 'Manter esta' : 'Manter este')}</div></div>`;
  }
  return `<div class="f ${v}"><span class="ic">${ic}</span><div class="nm"><p class="corpo nome-f" title="${o.nome}">${o.nome}</p>${meta}</div>${acoes ? `<div class="acoes-f">${acoes}</div>` : ''}</div>${bloco}`;
};

// Aviso destacado do item (flag importante, não bloqueia): falta um lado do CC, detetado pelos campos esperados (2.10)
window.VF_FLAG = (icv, t, exp, acao, manter = 'Manter assim') => `<div class="flag-item" role="status"><p class="corpoPequeno msg-v"><span class="ic">${icv}</span><span>${t}</span></p>
  <p class="corpoPequeno exp">${exp}</p><div class="acoes-v">${btn(acao, 'contorno', IC.carregar)}${ta(IC.check, manter)}</div></div>`;

// Toast: só para o que terminou fora do ecrã visível; um de cada vez; nunca o único sítio de um erro
window.TOAST = (ic, t, acao = '') => `<div class="toast" role="status" aria-live="polite"><span class="ic">${ic}</span><p class="corpo">${t}</p>${acao ? `<span class="acao"><span class="t">${acao}</span></span>` : ''}</div>`;

// ---------- Tarefa 9b: coberturas pretendidas com opções e ideias (item Dado do cliente) ----------
// A resposta continua a ser texto. Formato guardado (o mesmo que PRET.texto compõe):
//   «Escolhas da lista: A; B; C.» na 1.ª linha (só se houver escolhas, pela ordem da lista)
//   + texto livre a partir da 2.ª linha (como foi escrito).
// k = chave canónica de coverages.dart (null = o tipo não tem lista canónica; ver 03-design.md, 9b).
const NAO_SEI = { id: 'nao_sei', l: 'Não sei, quero que me aconselhem', d: 'O escritório propõe as coberturas e explica-lhe as diferenças antes de avançar.' };
window.PRET = {
  NAO_SEI,
  PREFIXO: 'Escolhas da lista: ',
  tipos: {
    automovel: {
      item: 'Coberturas pretendidas',
      ideias: [
        'Se só quer o obrigatório, escolha «Danos a outros» e mais nada.',
        'Carro recente ou ainda a pagar? Pense em «Danos no seu carro». Num carro antigo, pode não compensar.',
        'Usa o carro todos os dias? «Assistência em viagem» e «Carro de substituição» evitam ficar sem transporte.',
      ],
      apoio: 'Por exemplo: quem conduz o carro, ou se prefere pagar menos por mês e mais se tiver um acidente.',
      ops: [
        { id: 'responsabilidade_civil', k: 'responsabilidade_civil', l: 'Danos a outros (obrigatório)', d: 'Os danos que causar a outras pessoas e carros. Vem sempre incluído.' },
        { id: 'danos_proprios', k: 'danos_proprios', l: 'Danos no seu carro (danos próprios)', d: 'O arranjo do seu carro depois de um acidente, mesmo que a culpa seja sua.' },
        { id: 'vidros', k: 'vidros', l: 'Vidros partidos', d: 'Para-brisas e os outros vidros do carro.' },
        { id: 'assistencia_viagem', k: 'assistencia_viagem', l: 'Assistência em viagem', d: 'Reboque e ajuda na estrada, em caso de avaria ou acidente.' },
        { id: 'veiculo_substituicao', k: 'veiculo_substituicao', l: 'Carro de substituição', d: 'Um carro para usar enquanto o seu está na oficina.' },
        { id: 'furto_roubo', k: 'furto_roubo', l: 'Furto ou roubo', d: '' },
        { id: 'incendio', k: 'incendio', l: 'Incêndio', d: 'Se o carro arder, também por raio ou explosão.' },
        { id: 'fenomenos_naturais', k: 'fenomenos_naturais', l: 'Tempestades e inundações', d: 'Árvores que caem, granizo, cheias.' },
        { id: 'ocupantes', k: 'ocupantes', l: 'Ferimentos de quem vai no carro', d: 'Inclui o condutor.' },
        { id: 'protecao_juridica', k: 'protecao_juridica', l: 'Apoio jurídico', d: 'Advogado e custos de tribunal depois de um acidente.' },
      ],
    },
    acidentes_pessoais: {
      item: 'Coberturas pretendidas',
      ideias: [
        'Este seguro paga quando tem um acidente. Não cobre doenças.',
        'Se alguém depende do que ganha, pense em «Morte por acidente» e «Invalidez permanente».',
        'Trabalha por conta própria? «Dias sem poder trabalhar» compensa o que deixa de ganhar.',
      ],
      apoio: 'Por exemplo: o desporto que pratica, ou o valor que gostaria de receber.',
      ops: [
        { id: 'morte_acidente', k: 'morte_acidente', l: 'Morte por acidente', d: 'Um valor para a sua família.' },
        { id: 'invalidez_permanente', k: null, l: 'Invalidez permanente', d: 'Um valor se o acidente lhe deixar uma limitação para a vida.' },
        { id: 'despesas_tratamento', k: null, l: 'Despesas de tratamento', d: 'Hospital, médico e medicamentos depois de um acidente.' },
        { id: 'incapacidade_temporaria', k: 'incapacidade_temporaria', l: 'Dias sem poder trabalhar', d: 'Um valor por cada dia de baixa por acidente.' },
        { id: 'subsidio_internamento', k: null, l: 'Dias no hospital', d: 'Um valor por cada dia internado por acidente.' },
        { id: 'despesas_funeral', k: null, l: 'Despesas de funeral', d: '' },
        { id: 'transporte_repatriamento', k: null, l: 'Transporte e regresso a casa', d: 'Ambulância e regresso a casa, também do estrangeiro.' },
        { id: 'desporto', k: null, l: 'Acidentes no desporto', d: 'Para quem pratica desporto como amador. Diga qual no texto.' },
      ],
    },
    saude: {
      item: 'Coberturas e capitais pretendidos',
      ideias: [
        'O capital é o máximo que o seguro paga por ano em cada cobertura. Se não sabe que valor pedir, o escritório propõe.',
        'As despesas maiores costumam ser as de internamento e cirurgia.',
        'Já tem seguro de saúde há mais de 2 anos? Diga no texto: pode não ter de esperar de novo para usar algumas coberturas.',
        'Não precisa de dizer que doenças tem nem que tratamentos faz.',
      ],
      apoio: 'Por exemplo: o valor que gostaria para internamento, ou se já tem seguro de saúde. Não escreva nada sobre a sua saúde.',
      ops: [
        { id: 'internamento', k: null, l: 'Internamento e cirurgia', d: 'Ficar no hospital, incluindo operações.' },
        { id: 'consultas', k: null, l: 'Consultas', d: 'Médico de família e especialidades.' },
        { id: 'exames', k: null, l: 'Exames e análises', d: 'Análises, radiografias, ecografias.' },
        { id: 'urgencias', k: null, l: 'Urgências', d: 'Atendimento urgente num hospital ou clínica privada.' },
        { id: 'dentista', k: null, l: 'Dentista', d: 'Consultas e tratamentos dentários.' },
        { id: 'oculos', k: null, l: 'Óculos e lentes de contacto', d: '' },
        { id: 'medicamentos', k: null, l: 'Medicamentos', d: 'Com receita médica.' },
        { id: 'medico_casa', k: null, l: 'Médico em casa ou à distância', d: 'Consulta em casa, por telefone ou por vídeo.' },
      ],
    },
  },
  // Texto guardado a partir das escolhas (ordem da lista) e do texto livre
  texto(tipo, sel = [], naoSei = false, livre = '') {
    const T = PRET.tipos[tipo];
    const nomes = naoSei ? [NAO_SEI.l] : T.ops.filter((o) => sel.includes(o.id)).map((o) => o.l);
    const linha = nomes.length ? `${PRET.PREFIXO}${nomes.join('; ')}.` : '';
    return [linha, livre].filter(Boolean).join('\n');
  },
  // Zona de resposta do item. o: { sel, naoSei, txt, estado: vazio|a-guardar|guardado|offline|erro, foco, limpas }
  zona(tipo, o = {}) {
    const T = PRET.tipos[tipo];
    const sel = o.sel || [];
    const ck = (on) => `<span class="ck${on ? ' on' : ''}">${on ? `<span class="ic">${IC.check}</span>` : ''}</span>`;
    const op = (x, on, cls = '') => `<div class="pret-op${on ? ' on' : ''} ${cls}" id="op-${x.id}" role="checkbox" aria-checked="${on}">${ck(on)}<div class="tx"><p class="corpo l">${x.l}</p>${x.d ? `<p class="corpoPequeno d">${x.d}</p>` : ''}</div></div>`;
    const ideias = `<div class="pret-ideias"><p class="rotulo">Ideias para decidir</p>${T.ideias.map((t) => `<p class="corpoPequeno">${t}</p>`).join('')}</div>`;
    const lista = `<div class="pret-ops" id="pret-lista" role="group" aria-label="${T.item}"><p class="rotulo media">Escolha uma ou várias</p>
      <div class="pret-lista">${T.ops.map((x) => op(x, !o.naoSei && sel.includes(x.id), o.foco === x.id ? 'foco-op' : '')).join('')}</div>
      <p class="corpoPequeno pret-ou">ou</p>
      <div class="pret-lista nao-sei-l">${op(NAO_SEI, !!o.naoSei, 'nao-sei')}</div>
      ${o.limpas ? `<p class="registo tenue pret-limpas">Leitura de ecrã: «Desmarcadas ${o.limpas} opções.»</p>` : ''}</div>`;
    if (o.so === 'lista') return lista;
    const st = {
      'a-guardar': '<p class="registo guardado">A guardar…</p>',
      guardado: `<p class="registo guardado"><span class="ic">${IC.feito}</span>Guardado às 15:24</p>`,
      offline: `<p class="registo guardado"><span class="ic">${IC.offline}</span>Por guardar: guarda-se quando a ligação voltar.</p>`,
      erro: `<p class="corpoPequeno msg-erro-l"><span class="ic">${IC.erro}</span><span>Não guardado: a ligação falhou. As suas escolhas e o texto continuam aqui.</span></p><div class="pret-tentar">${ta(IC.tentar, 'Tentar de novo')}</div>`,
    }[o.estado] || '';
    const campo = `<div class="pret-txt"><div class="rot"><span class="rotulo media">Quer acrescentar alguma coisa?</span><span class="registo tenue">opcional</span></div>
      <p class="corpoPequeno apoio-t">${T.apoio}</p>
      <div class="resposta-txt corpo${o.focoTxt ? ' foco-campo' : ''}">${o.txt || '&nbsp;'}</div>
      ${st ? `<div class="pret-estado">${st}</div>` : ''}</div>`;
    return `<div class="pret">${ideias}${lista}${campo}</div>`;
  },
};
