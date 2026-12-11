import '../../../core/format/dates.dart';
import '../../requests/application/public_request_form_layout.dart';
import '../../requests/domain/public_request_models.dart';

/// Espaço que não quebra: um número fica sempre com a sua palavra.
const _nb = ' ';

/// Data sem hora, que não parte ("8 dez 2026").
String pubDate(DateTime d) => AppDates.date(d).replaceAll(' ', _nb);

/// Data e hora, que não partem ("3 dez 2026, 10:40").
String pubDateTime(DateTime d) => AppDates.dateTimeUnbroken(d);

/// "A, B e C".
String pubJoin(List<String> names) {
  if (names.length < 2) return names.join();
  return '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
}

/// Copy do lado do cliente da 006a (03-design.md, ecrãs 2 a 6). Tratamento
/// formal. As frases de confiança repetem-se de propósito.
abstract final class PublicRequestsCopy {
  static const retry = 'Tentar de novo';
  static const backToMyRequests = 'Os meus pedidos';
  static const backToChoice = 'Novo pedido';
  static const viewMyRequests = 'Ver os meus pedidos';

  // ---- Frases de confiança --------------------------------------------------
  static const withoutYourName = 'sem o seu nome';
  static const notVisibleToAccess =
      'Não o veem os escritórios que já têm acesso aos seus dados.';
  static const neverSeeCar =
      'Nunca veem o seu nome, contactos, morada, matrícula nem documentos.';
  static const neverSeeHome =
      'Nunca veem o seu nome, contactos, morada nem documentos.';
  static String neverSee(String typeCode) =>
      typeCode == 'multirriscos_habitacao' ? neverSeeHome : neverSeeCar;
  static const onlyIfChosen =
      'Só os partilha se escolher uma oferta, e só com esse escritório.';

  // ---- Escolher o caminho (ecrã 2) ------------------------------------------
  static const choiceTitle = 'Novo pedido';
  static const choiceIntro =
      'Escolha a quem pede. Pode usar os dois caminhos para o mesmo seguro.';
  static const pathAccessTitle = 'A escritórios com acesso aos seus dados';
  static const pathPublicTitle = 'Pedido público, sem se identificar';
  static const whoSees = 'Quem vê';
  static const whatSees = 'O que vê';
  static const afterwards = 'Depois';
  static const noActiveOffice =
      'Nenhum escritório tem acesso aos seus dados neste momento.';
  static const accessWhat = 'Os seus dados e documentos, como já hoje.';
  static const accessAfter = 'Responde à lista do que cada escritório precisa.';
  static const accessButton = 'Pedir a estes escritórios';
  static const accessButtonNone = 'Ver os escritórios';
  static const publicWho =
      'Escritórios aderentes do distrito que indicar, que ainda não têm '
      'acesso aos seus dados.';
  static const publicWhat =
      'Um resumo do que precisa, sem nome, contactos nem documentos.';
  static const publicAfter =
      'Recebe até 3 ofertas e só partilha os seus dados com o escritório que '
      'escolher.';
  static const publicButton = 'Fazer pedido público';
  static const choiceNote =
      'Pedido público só para Automóvel e Multirriscos Habitação. Os outros '
      'seguros pede-os a um escritório com acesso.';

  // ---- Formulário (ecrã 3) --------------------------------------------------
  static const formTitle = 'Pedido público';
  static const formIntro =
      'Escolha as respostas que descrevem o seguro que quer. Depois vê o '
      'resumo, antes de publicar.';
  static const formIntroNoOffices =
      'Ainda não partilha dados com nenhum escritório. Pode receber ofertas '
      'sem se identificar.';
  static String formNeverLine(String? typeCode) =>
      'Os escritórios veem só estas respostas. '
      '${typeCode == null ? neverSeeCar : neverSee(typeCode)}';

  static const sectionType = 'Tipo de seguro';
  static const typeHint = 'Um seguro por pedido.';
  static const otherTypesWithOffices =
      'Os outros seguros ainda não estão disponíveis em pedido público. Pode '
      'pedi-los a um escritório com acesso aos seus dados.';
  static const otherTypesNoOffices =
      'Por agora, o pedido público é só para estes dois seguros.';
  static const askOffice = 'Pedir a um escritório com acesso';
  static const noTypeBox =
      'Escolha o tipo de seguro para ver as perguntas: são 11, todas de '
      'escolha, sem nada para escrever.';
  static const loadError =
      'Não foi possível carregar as perguntas. As respostas que já deu estão '
      'guardadas. Tente de novo.';
  static const offlineFormBar =
      'Sem ligação à internet. Pode continuar a responder: as respostas '
      'ficam guardadas neste dispositivo. Ver o resumo precisa de ligação.';

  static String sectionTitle(PublicFormSection k) => switch (k) {
    PublicFormSection.whereAndWho => 'Onde e quem',
    PublicFormSection.car => 'O carro',
    PublicFormSection.insurance => 'O seguro',
    PublicFormSection.home => 'A casa',
    PublicFormSection.policyholder => 'Quem faz o seguro',
    PublicFormSection.capitals => 'Capitais',
    PublicFormSection.other => 'Respostas',
  };
  static const capitalsHint =
      'Escolha o valor mais próximo. O escritório confirma-o depois, com os '
      'dados completos.';

  /// Rótulos do formulário (o catálogo dá os do resumo). `tipo.campo`.
  static const fieldLabels = {
    'automovel.district': 'Distrito onde o carro fica',
    'automovel.age': 'A sua idade',
    'automovel.licence_years': 'Há quantos anos tem carta',
    'automovel.vehicle': 'Marca e modelo',
    'automovel.plate_year': 'Ano da matrícula',
    'automovel.fuel': 'Combustível',
    'automovel.use': 'Uso',
    'automovel.garage': 'Dorme numa garagem?',
    'automovel.claims': 'Sinistros nos últimos 3 anos',
    'automovel.cover': 'Cobertura que quer',
    'automovel.renewal_month': 'Mês de renovação',
    'multirriscos_habitacao.district': 'Distrito onde a casa fica',
    'multirriscos_habitacao.age': 'A sua idade',
    'multirriscos_habitacao.tenure': 'É proprietário ou arrendatário?',
  };

  static const fieldHelps = {
    'automovel.age': 'O seguro fica em seu nome.',
    'automovel.vehicle':
        'Escreva para procurar. Se não o encontrar, escolha o tipo de carro.',
    'automovel.claims': 'Acidentes ou danos que participou ao seguro.',
    'automovel.renewal_month': 'Quando acaba o seguro que tem agora.',
    'multirriscos_habitacao.area': 'A área útil, aproximada.',
    'multirriscos_habitacao.building_capital':
        'O custo de reconstruir a casa, não o preço de venda. Só para '
        'proprietários.',
    'multirriscos_habitacao.contents_capital':
        'O valor do que tem em casa: móveis, eletrodomésticos, roupa.',
  };

  /// Explicação de uma opção (só a cobertura).
  static const optionHelps = {
    'automovel.cover.rc': 'O mínimo obrigatório: os danos que causar a outros.',
    'automovel.cover.danos_proprios':
        'Também os danos no seu carro; paga uma parte de cada sinistro.',
    'automovel.cover.todos_riscos': 'A cobertura mais completa.',
  };

  static const fieldErrors = {
    'automovel.plate_year': 'Escolha o ano da matrícula.',
    'automovel.fuel': 'Escolha o combustível.',
    'automovel.district': 'Escolha o distrito.',
  };
  static const fieldErrorDefault = 'Escolha uma resposta.';

  static String formLabel(String typeCode, PublicRequestField f) =>
      fieldLabels['$typeCode.${f.key}'] ?? f.label;
  static String? formHelp(String typeCode, PublicRequestField f) =>
      fieldHelps['$typeCode.${f.key}'];
  static String formError(String typeCode, PublicRequestField f) =>
      fieldErrors['$typeCode.${f.key}'] ?? fieldErrorDefault;

  static const sideTitle = 'O que os escritórios veem';
  static const sideSees = 'Veem';
  static const sideSeesLines = [
    'As respostas e o distrito.',
    'Há quantos dias publicou (nunca a data nem a hora).',
  ];
  static const sideNever = 'Nunca veem';
  static const sideNeverLines = [
    'O seu nome, email e telefone.',
    'A morada, a matrícula e o NIF.',
    'Os documentos e os seus outros pedidos.',
  ];

  static String barSummary(String typeName, int answered, int total) =>
      '$typeName · $answered${_nb}de$_nb$total${_nb}respostas';
  static const barNoType = 'Nenhum seguro escolhido';
  static const barPrivacy =
      'Os escritórios veem só estas respostas, sem o seu nome.';
  static String barMissing(List<String> labels) =>
      '${labels.length == 1 ? 'Falta 1 resposta' : 'Faltam ${labels.length} respostas'}: '
      '${pubJoin(labels)}.';
  static const viewSummary = 'Ver o resumo';
  static const blockNoType = 'Escolha o tipo de seguro.';
  static const blockOffline =
      'Sem ligação. Pode ver o resumo quando a ligação voltar.';
  static const blockLimit = 'Atingiu o limite de pedidos públicos.';
  static String limitTitle(DateTime? retryAt) => retryAt == null
      ? 'Atingiu o limite de pedidos públicos.'
      : 'Atingiu o limite de pedidos públicos. Pode voltar a publicar a '
            '${pubDate(retryAt)}.';

  /// 006c: o limite global da plataforma (não é do cliente).
  static const globalLimit =
      'De momento não é possível publicar. Tente mais tarde.';
  static const globalLimitDetail =
      'Nada foi publicado. As suas respostas ficam guardadas neste '
      'dispositivo.';
  static const limitDetail =
      'Pode ter até 2 pedidos públicos em curso por seguro e publicar até 5 '
      'em 30 dias. Os que já fez estão em «Os meus pedidos».';

  // ---- Pré-visualização (ecrã 4) --------------------------------------------
  static const previewTitle = 'Assim o veem os escritórios';
  static const previewIntro =
      'Confira antes de publicar. Depois de publicado, este resumo não muda.';
  static const previewBack = 'Alterar respostas';
  static const refPending = 'Ref. atribuída ao publicar';
  static String publicIn(String district) => 'Pedido público em $district';
  static const whoSeesSummary = 'Quem vê este resumo';
  static String sees1(String typeName, String? district) =>
      'Escritórios aderentes que recebem pedidos de $typeName'
      '${district == null ? '' : ' em $district'}.';
  static const sees2 = notVisibleToAccess;
  static const sees3 = 'Cada escritório pode dar uma oferta; no máximo 3.';
  static const staysWithYou = 'Fica consigo até escolher';
  static const stays1 = 'O seu nome, email e telefone.';
  static const stays2 = 'A morada, a matrícula e os documentos.';
  static const stays3 = onlyIfChosen;
  static const authorization = 'Autorização';
  static String authorizationText(String typeName, String? district) =>
      'Ao publicar, autoriza que este resumo seja mostrado aos escritórios '
      'aderentes que recebem pedidos de $typeName'
      '${district == null ? '' : ' em $district'}, até o pedido fechar. Pode '
      'cancelar quando quiser: os escritórios deixam de o ver.';
  static const readFullText = 'Ler o texto completo';
  static String textVersion(String version, {required bool draft}) =>
      'Versão do texto: $version${draft ? ' · rascunho' : ''}';
  static const barAuth =
      'Ao publicar, autoriza que os escritórios aderentes vejam este resumo.';
  static const barAuthSub = 'Fica registado com data e hora.';
  static const publishOffline =
      'Sem ligação. Nada foi publicado; quando a ligação voltar, carregue em '
      '«Publicar»: não fica repetido.';
  static const publish = 'Publicar';
  static const publishing = 'A publicar…';
  static const generating = 'A gerar o resumo…';
  static const generateError =
      'Não foi possível gerar o resumo. As suas respostas estão guardadas. '
      'Tente de novo.';
  static const publishNetwork =
      'Não foi possível confirmar a publicação. Pode tentar de novo: não fica '
      'repetido.';
  static const publishUnknown =
      'Não foi possível confirmar a publicação. Pode tentar de novo: não fica '
      'repetido.';
  static const publishConsent =
      'O texto da autorização mudou. Leia a versão nova e carregue em '
      'Publicar de novo.';
  static const publishEmail =
      'Confirme o seu email (o link que lhe enviámos) para poder publicar.';
  static const publishNotAuthorized =
      'Esta conta não pode publicar pedidos públicos.';
  static const publishAnswers =
      'Algumas respostas já não servem. Altere-as e veja o resumo de novo.';
  static const limitSaved =
      'Nada foi publicado. As suas respostas ficam guardadas neste '
      'dispositivo.';
  static const blockLoading = 'Pode publicar quando o resumo estiver pronto.';
  static const blockNoSummary = 'Sem resumo, não é possível publicar.';
  static const blockPublishOffline =
      'Sem ligação. Pode publicar quando a ligação voltar.';
  static const offlinePreviewBar =
      'Sem ligação à internet. As suas respostas estão guardadas; publicar '
      'fica disponível quando a ligação voltar.';

  // ---- Pedido público (ecrã 5) ----------------------------------------------
  static String requestSubtitle(String district) =>
      'Pedido público em $district, $withoutYourName';
  static String publishedAt(DateTime d) => 'Publicado a ${pubDateTime(d)}';
  static String publishedOn(DateTime d) => 'Publicado a ${pubDate(d)}';
  static String waitingUntil(DateTime d) =>
      'À espera de ofertas, até ${pubDate(d)}';
  static const closesEarly = 'Fecha mais cedo se chegarem 3 ofertas.';
  static String endedNoOffers(DateTime d) =>
      'Terminou sem ofertas a ${pubDate(d)}';
  static String cancelledBy(DateTime d) =>
      'Cancelado por si a ${pubDateTime(d)}';
  static const publishedTitle = 'Pedido publicado.';
  static const publishedDetail =
      'Os escritórios aderentes da zona foram avisados. Quando chegar uma '
      'oferta, avisamos por email e aqui.';
  static const offersTitle = 'Ofertas';
  static const noOffers = 'Ainda sem ofertas.';
  static String noOffersDetail(DateTime until, {required bool justPublished}) =>
      '${justPublished ? '' : 'Os escritórios aderentes da zona foram avisados. '}'
      'Pode receber até 3, até ${pubDate(until)}. Quando escolher uma, decide '
      'se dá acesso aos seus dados a esse escritório, e só a esse.';
  static const endedTitle = 'Nenhum escritório deu uma oferta.';
  static const endedDetail =
      'Acontece quando há poucos escritórios aderentes na zona. Pode '
      'publicar um novo pedido público ou pedir a um escritório que já tem '
      'acesso aos seus dados.';
  static const newPublic = 'Fazer novo pedido público';
  static const askAccessOffice = 'Pedir a um escritório';
  static const newCountsLimit =
      'Um pedido novo conta para o limite de 5 publicações em 30 dias.';
  static const cancelledTitle = 'Cancelado';
  static const whatOfficesSee = 'O que os escritórios veem';
  static const notSeenAnymore =
      'Já não é visto por nenhum escritório: o pedido terminou.';
  static const notSeenCancelled =
      'Já não é visto por nenhum escritório: cancelou o pedido.';
  static String whoSeesRequest(String typeName, String district) =>
      'Veem-no os escritórios aderentes que recebem pedidos de $typeName em '
      '$district. $notVisibleToAccess';

  /// "Publicado hoje" / "Publicado há 1 dia" / "Publicado há n dias" (dias de
  /// calendário, como o mediador vê).
  static String publishedAgo(DateTime publishedAt, DateTime now) {
    final p = publishedAt.toLocal();
    final n = now.toLocal();
    final days = DateTime(
      n.year,
      n.month,
      n.day,
    ).difference(DateTime(p.year, p.month, p.day)).inDays;
    return switch (days) {
      <= 0 => 'Publicado${_nb}hoje',
      1 => 'Publicado${_nb}há${_nb}1${_nb}dia',
      _ => 'Publicado${_nb}há$_nb$days${_nb}dias',
    };
  }

  /// O pé da folha: "Publicado hoje", "Ofertas: 0 de 3" e o prazo ou o fecho.
  static List<String> sheetFooter(MyPublicRequest r, DateTime now) => [
    publishedAgo(r.publishedAt, now),
    'Ofertas:$_nb${r.offersCount}${_nb}de$_nb${r.offersMax}',
    switch (r.status) {
      PublicRequestStatus.waiting =>
        'Aceita${_nb}ofertas${_nb}até$_nb${pubDate(r.openUntil)}',
      PublicRequestStatus.cancelled =>
        'Cancelado${_nb}a$_nb${pubDate(r.cancelledAt ?? r.closedAt ?? r.openUntil)}',
      _ => 'Fechado${_nb}a$_nb${pubDate(r.closedAt ?? r.openUntil)}',
    },
  ];

  static const cancelBlock =
      'Se já não precisar deste pedido, pode cancelá-lo. Os escritórios '
      'deixam de o ver.';
  static const cancelRequest = 'Cancelar o pedido';
  static const keepRequest = 'Manter o pedido';
  static const cancelling = 'A cancelar…';
  static String cancelTitle(String typeName) =>
      'Cancelar o pedido público de $typeName?';
  static const cancelMessage =
      'Os escritórios deixam de o ver de imediato e deixa de poder receber '
      'ou escolher ofertas deste pedido.';
  static const cancelWarn =
      'Não se desfaz. Para pedir de novo, publica um pedido novo.';
  static const cancelFailed =
      'Não foi possível cancelar. O pedido continua publicado. Tente de novo.';
  static const cancelClosed =
      'Este pedido já não estava à espera de ofertas. Veja o estado atual.';
  static const cancelOfflineReason =
      'Sem ligação. Pode cancelar quando a ligação voltar.';
  static const loadFailed =
      'Não foi possível abrir este pedido. Tente de novo.';
  static const notFoundTitle = 'Pedido não encontrado';
  static const notFoundBody =
      'Este pedido não existe ou não é seu. Veja os seus pedidos na página '
      'inicial.';
  static String offlinePage(DateTime loadedAt) =>
      'Sem ligação à internet. Está a ver o pedido carregado às '
      '${AppDates.time(loadedAt)}; pode não estar atualizado. Cancelar fica '
      'disponível quando a ligação voltar.';

  // ---- Os meus pedidos (ecrã 6) ----------------------------------------------
  static const sectionTitle6 = 'Pedidos públicos';
  static const sectionHelp =
      'Veem-nos só os escritórios aderentes da zona, sem o seu nome. Não os '
      'veem os escritórios que já têm acesso aos seus dados.';
  static const tag = 'Pedido público';
  static String inDistrict(String district) => 'Em $district, $withoutYourName';
  static const viewRequest = 'Ver o pedido';
  static String statusLine(MyPublicRequest r) => switch (r.status) {
    PublicRequestStatus.waiting => waitingUntil(r.openUntil),
    PublicRequestStatus.noOffers => endedNoOffers(r.closedAt ?? r.openUntil),
    PublicRequestStatus.cancelled =>
      'Cancelado a ${pubDate(r.cancelledAt ?? r.closedAt ?? r.openUntil)}',
    PublicRequestStatus.closed =>
      'Fechado a ${pubDate(r.closedAt ?? r.openUntil)}',
  };
  static const showMore = 'Mostrar mais';
  static const loadingMore = 'A mostrar mais…';
  static const moreFailed =
      'Não foi possível carregar mais pedidos públicos. Tente de novo.';
  static const emptyIntro =
      'Os seguros que pedir e os pedidos dos escritórios com quem partilhar '
      'os seus dados.';
  static const emptyTitle = 'Ainda não tem pedidos.';
  static const emptyHelp =
      'Pode pedir um seguro sem se identificar: descreve o que precisa e os '
      'escritórios da sua zona dão-lhe uma oferta. Só partilha os seus dados '
      'com o escritório que escolher.';
  static const emptySharing =
      'Ainda não partilha os seus dados com nenhum escritório.';
}
