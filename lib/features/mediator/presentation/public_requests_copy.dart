import '../../../core/format/dates.dart';

/// Copy do lado do mediador da 006a (03-design.md, ecrãs 7 e 8). Tratamento
/// formal. Nada aqui menciona nome, contactos ou datas do cliente.
abstract final class MediatorPublicCopy {
  static const retry = 'Tentar de novo';
  static const backToClients = 'Clientes';
  static const backToList = 'Pedidos públicos';
  static const needsConnection = 'Sem ligação. Tente quando voltar a ligação.';

  static String _n(int n, String one, String many) =>
      '$n ${n == 1 ? one : many}';

  // ---- Linha da conta (Clientes) --------------------------------------------
  static const accountTitle = 'Pedidos públicos';
  static const accountOffSupport =
      'Ainda não recebe pedidos públicos: resumos de clientes sem acesso, '
      'sem nome nem contactos.';
  static const accountOnSupport =
      'Resumos de clientes sem acesso, nos tipos e distritos que escolheu.';
  static const accountOff = 'Desligado';
  static const accountReceive = 'Receber pedidos públicos';
  static const accountChange = 'Alterar';
  static String accountOn(int types, int districts) =>
      'Ligado · ${_n(types, 'tipo', 'tipos')} · '
      '${_n(districts, 'distrito', 'distritos')}';

  // ---- Entrada por baixo da cabeça -------------------------------------------
  static const entryTitle = 'Pedidos públicos';
  static const entryView = 'Ver pedidos públicos';
  static String entryOpen(int? n) => n == null
      ? 'Nos seus tipos e distritos'
      : '${_n(n, 'aberto', 'abertos')} nos seus tipos e distritos';

  // ---- Adesão (ecrã 7) -------------------------------------------------------
  static const adhesionTitle = 'Receber pedidos públicos';
  static const close = 'Fechar';
  static const adhesionSupport =
      'Clientes sem relação com o escritório descrevem o que precisam num '
      'resumo, sem nome, contactos nem documentos. O escritório vê os '
      'resumos dos tipos e distritos que escolher.';
  static const adhesionNote =
      'Os dados de um cliente só chegam ao escritório se ele o escolher. '
      'Vale para todo o escritório: todos os mediadores veem os pedidos e '
      'qualquer um pode alterar isto.';
  static const sectionOffice = 'O escritório';
  static const officeDistrict = 'Distrito do escritório';
  static const officeDistrictError = 'Escolha o distrito do escritório.';
  static const asfLabel = 'N.º de registo na ASF';
  static const asfHelp = 'Os clientes veem-no ao lado do nome do escritório.';
  static const asfError =
      'Escreva o n.º de registo como aparece no registo da ASF.';
  static const sectionTypes = 'Tipos de seguro';
  static const typesHelp = 'Por agora, só estes dois tipos têm pedido público.';
  static const typesError = 'Escolha pelo menos um tipo de seguro.';
  static const sectionDistricts = 'Distritos';
  static const districtsHelp =
      'Por omissão, o distrito do escritório. Os pedidos mostram o distrito '
      'do risco.';
  static const districtsError = 'Escolha pelo menos um distrito.';
  static String districtsCount(int n) =>
      n == 1 ? '1 escolhido' : '$n escolhidos';
  static const sectionTerms = 'Termos dos escritórios';
  static const terms = [
    'Não pôr contactos nas ofertas nem pedir contactos ao cliente antes de '
        'ele escolher.',
    'Não tentar identificar o cliente a partir do resumo.',
    'Não copiar nem recolher resumos de forma automática.',
    'Dar ofertas honestas, que o escritório possa confirmar com os dados '
        'completos.',
  ];
  static const readTerms = 'Ler os termos completos';
  static const termsClose = 'Fechar';
  static String termsVersion(String version, bool draft) =>
      'Versão $version${draft ? ' · rascunho' : ''}';
  static const connect = 'Ligar e aceitar os termos';
  static const connecting = 'A ligar…';
  static const save = 'Guardar alterações';
  static const saving = 'A guardar…';
  static const saveAndAccept = 'Guardar e aceitar os termos';
  static const cancel = 'Cancelar';
  static const offlineSheet =
      'Sem ligação à internet. Precisa de ligação para alterar isto.';
  static const offlineConnect =
      'Sem ligação. Pode ligar quando a ligação voltar.';
  static const offlineSave =
      'Sem ligação. Pode guardar quando a ligação voltar.';
  static const suspendedReason = 'A receção está suspensa.';
  static const loadError =
      'Não foi possível carregar esta página. Nada foi alterado. Tente de novo.';
  static const notAuthorized =
      'Só um mediador de um escritório pode alterar isto.';
  static const failed =
      'Não foi possível ligar. Nada foi alterado. Tente de novo.';
  static const failedSave =
      'Não foi possível guardar. Nada foi alterado. Tente de novo.';
  static const suspended =
      'A receção de pedidos públicos está suspensa. Fale com a equipa do ProDossier.';
  static const termsOutdated =
      'Os termos mudaram. Leia-os e carregue de novo para aceitar os novos.';
  static const disableAction = 'Deixar de receber pedidos públicos';
  static const disableTitle = 'Deixar de receber pedidos públicos?';
  static const disableBody =
      'Os mediadores do escritório deixam de ver os pedidos públicos de '
      'imediato. Pode voltar a ligar quando quiser.';
  static const disableConfirm = 'Deixar de receber';
  static const disableLoading = 'A deixar de receber…';
  static const disableKeep = 'Manter ligado';
  static const disableFailed =
      'Não foi possível deixar de receber. Nada foi alterado. Tente de novo.';

  // ---- Lista (ecrã 8) ---------------------------------------------------------
  static const listTitle = 'Pedidos públicos';
  static const listIntro =
      'Resumos publicados por clientes sem acesso ao escritório. Não mostram '
      'nome, contactos nem documentos.';
  static const listChange = 'Alterar tipos e distritos';
  static const filterType = 'Tipo';
  static const filterDistrict = 'Distrito';
  static const filterAll = 'Todos';
  static const colRequest = 'Pedido';
  static const colDistrict = 'Distrito';
  static const colOffers = 'Ofertas';
  static const colPublished = 'Publicado';
  static const listError =
      'Não foi possível carregar os pedidos públicos. Tente de novo.';
  static const moreError =
      'Não foi possível mostrar mais pedidos. Tente de novo.';
  static const showMore = 'Mostrar mais';
  static const loadingMore = 'A mostrar mais…';
  static const showMoreOffline =
      'Sem ligação. Pode mostrar mais quando a ligação voltar.';
  static const emptyTitle = 'Sem pedidos públicos nos seus tipos e distritos.';
  static const emptyBody =
      'Os pedidos novos aparecem aqui e no sino. Pode receber de mais '
      'distritos.';
  static const notEnabledTitle = 'Ainda não recebe pedidos públicos.';
  static const notEnabledBody =
      'Quando ligar, vê aqui os resumos de clientes sem acesso, sem nome nem '
      'contactos.';
  static const readLimited =
      'Atingiu o limite de consultas. Tente daqui a pouco.';
  static String shown(int shown, int total) => 'A mostrar $shown de $total';
  static String offersOf(int n, int max) => '$n de $max';
  static String offersLine(int n, int max) => 'Ofertas: $n de $max';
  static String offersUntil(DateTime d) => 'Ofertas até ${AppDates.date(d)}';
  static String published(int daysAgo) => switch (daysAgo) {
    <= 0 => 'Hoje',
    1 => 'Há 1 dia',
    _ => 'Há $daysAgo dias',
  };

  /// Pé da folha pública: o mesmo texto que a cliente lê (006a, P3.2).
  static String sheetPublished(int daysAgo) => switch (daysAgo) {
    <= 0 => 'Publicado\u00a0hoje',
    1 => 'Publicado\u00a0há\u00a01\u00a0dia',
    _ => 'Publicado\u00a0há\u00a0$daysAgo\u00a0dias',
  };
  static String sheetOffersUntil(DateTime d) =>
      'Aceita\u00a0ofertas\u00a0até\u00a0'
      '${AppDates.date(d).replaceAll(' ', '\u00a0')}';
  static String publishedLower(int daysAgo) => switch (daysAgo) {
    <= 0 => 'publicado hoje',
    1 => 'publicado há 1 dia',
    _ => 'publicado há $daysAgo dias',
  };
  static String offlineList(DateTime? at) => at == null
      ? 'Sem ligação à internet. A lista pode não estar atualizada.'
      : 'Sem ligação à internet. Está a ver a lista carregada às '
            '${AppDates.time(at)}; pode não estar atualizada.';
  static String offlineListWithNumbers(DateTime? at) => at == null
      ? 'Sem ligação à internet. A lista e os números podem não estar '
            'atualizados.'
      : 'Sem ligação à internet. Está a ver os números e as ofertas '
            'carregados às ${AppDates.time(at)}; podem não estar atualizados.';
  static String offlineSummary(DateTime? at) => at == null
      ? 'Sem ligação à internet. O resumo pode não estar atualizado.'
      : 'Sem ligação à internet. Está a ver o resumo carregado às '
            '${AppDates.time(at)}; pode não estar atualizado.';

  // ---- Resumo (ecrã 8) --------------------------------------------------------
  static const summaryTitle = 'Pedido público';
  static const summaryIntro =
      'Um resumo publicado por um cliente. Não mostra nome, contactos nem '
      'documentos.';
  static const notSeenTitle = 'O que o escritório não vê';
  static const notSeen = [
    'Quem é o cliente. Os dados dele só chegam ao escritório se ele escolher '
        'o escritório; a partir daí, é um pedido normal.',
    'Os outros pedidos deste cliente, e o que os outros escritórios fizerem '
        'com este.',
  ];
  static const unavailableTitle = 'Este pedido já não está disponível';
  static const unavailableBody =
      'Veja os pedidos públicos abertos nos seus tipos e distritos.';
  static const summaryError =
      'Não foi possível abrir este pedido. Tente de novo.';
}
