import '../../../core/format/dates.dart';
import '../../requests/application/new_client_request_controller.dart';
import '../../requests/domain/request_models.dart';

/// Espaço que não quebra: um número fica sempre com a sua palavra.
const _nb = '\u00A0';

/// Copy dos ecrãs do cliente "Os meus pedidos" e "Pedido" (03-design.md,
/// ecrãs 4 e 5). Tratamento formal.
abstract final class ClientRequestsCopy {
  static const title = 'Os meus pedidos';
  static const retry = 'Tentar de novo';

  static String openSummary(int n) => switch (n) {
    0 => 'Não tem pedidos em curso.',
    1 => 'Tem 1 pedido em curso.',
    _ => 'Tem $n pedidos em curso.',
  };

  static const groupOpen = 'Em curso';
  static const groupWithdrawn = 'Com o acesso retirado';
  static const withdrawnHelp =
      'Estes escritórios já não veem os pedidos nem os seus dados. Se voltar '
      'a dar acesso, os pedidos continuam onde estavam.';

  static String fromOffice(String office) => 'Do escritório $office';

  // ---- 005a: pedidos feitos pelo cliente -------------------------------------

  static const newRequest = 'Novo pedido';
  static const byYou = 'Pedido por si';
  static String toOffice(String office) => 'Ao escritório $office';

  /// "A 2 escritórios: Ribeira Seguros e Gabinete…" (sem nomes se não se
  /// souberem todos).
  static String groupOffices(int n, List<String> names) =>
      names.length == n && n > 0
      ? 'A $n${_nb}escritórios: ${joinNames(names)}'
      : 'A $n${_nb}escritórios';

  /// "Por responder em 2 escritórios" / "Por responder em 1 de 2
  /// escritórios".
  static String groupAwaiting(int awaiting, int total) => awaiting >= total
      ? 'Por responder em $total${_nb}escritórios'
      : 'Por responder em $awaiting de $total${_nb}escritórios';
  static const groupAllSent = 'Respostas enviadas a todos os escritórios';

  /// "A, B e C".
  static String joinNames(List<String> names) {
    if (names.length < 2) return names.join();
    return '${names.sublist(0, names.length - 1).join(', ')} e ${names.last}';
  }

  /// Aviso depois de pedir vários seguros.
  static String madeTitle(List<String> types, List<String> offices) =>
      'Pedido feito: ${joinNames(types)}, '
      '${offices.length == 1 ? 'ao escritório ${offices.first}' : 'a ${offices.length}${_nb}escritórios'}.';
  static String madeDetail(int offices) => offices == 1
      ? 'O escritório foi avisado. Agora responda à lista de cada seguro; as '
            'respostas só seguem quando carregar em «Enviar ao escritório».'
      : 'Os escritórios foram avisados. Agora responda à lista de cada um, em '
            '«Ver o pedido»; as respostas só seguem quando carregar em '
            '«Enviar ao escritório».';
  static const viewRequest = 'Ver o pedido';
  static String createdOn(DateTime d) => 'Criado a ${AppDates.dateTime(d)}';

  static String stageName(RequestStage s) => switch (s) {
    RequestStage.created => 'Pedido criado',
    RequestStage.documentsSent => 'Documentos enviados',
    RequestStage.inReview => 'Em análise pelo mediador',
    RequestStage.sentToInsurers => 'Enviado às seguradoras',
  };

  static const stageNames = [
    'Pedido criado',
    'Documentos enviados',
    'Em análise pelo mediador',
    'Enviado às seguradoras',
  ];

  /// "Etapa 1 de 4: Pedido criado".
  static String stageLine(RequestStage s) =>
      'Etapa ${s.number} de 4: ${stageName(s)}';

  static String _documents(int n) => n == 1 ? '1 documento' : '$n documentos';
  static String _data(int n) => '$n dado${n == 1 ? '' : 's'}';

  /// "4 documentos e 2 dados pedidos".
  static String requested(int documents, int data) =>
      '${_documents(documents)} e ${_data(data)} pedidos';

  /// "4 documentos · 2 dados".
  static String counts(int documents, int data) =>
      '${_documents(documents)} · ${_data(data)}';

  static const emptyTitle = 'Ainda não tem pedidos.';
  static const emptyHelp =
      'Pode pedir um seguro sem se identificar: descreve o que precisa e os '
      'escritórios da sua zona dão-lhe uma oferta. Só partilha os seus dados '
      'com o escritório que escolher.';

  /// Apoio da cabeça quando ainda não há nada (006a).
  static const emptyIntro =
      'Os seguros que pedir e os pedidos dos escritórios com quem partilhar '
      'os seus dados.';

  /// "Com quem partilho" de quem nunca partilhou (006a).
  static const neverSharedYet =
      'Ainda não partilha os seus dados com nenhum escritório.';
  static const loadFailed =
      'Não foi possível carregar os seus pedidos. Tente de novo.';
  static const showMore = 'Mostrar mais';
  static const loadingMore = 'A mostrar mais…';
  static const moreFailed =
      'Não foi possível mostrar mais pedidos. Tente de novo.';

  // Com quem partilho (passagem)
  static const sharingTitle = 'Com quem partilho';
  static const viewSharing = 'Ver com quem partilho';

  // Pedido (ecrã 5)
  static const backToRequests = 'Os meus pedidos';
  static String fromOfficeTitle(String office) =>
      'Pedido do escritório $office';
  static String sentBy(String author) => 'Enviado por $author';
  static String messageFrom(String? author) =>
      author == null ? 'Mensagem do escritório' : 'Mensagem de $author';
  static const whatIsAsked = 'O que lhe pedem';
  static const policyNote =
      'Pode enviar as condições particulares da apólice atual em vez dos '
      'documentos um a um.';
  static const stages = 'Etapas';
  static const stagePending = 'Por fazer';
  static const footer =
      'Os documentos que enviar ficam no seu dossiê; só os vê quem tem acesso '
      'aos seus dados.';
  static String withdrawnOn(DateTime d) => 'Retirado a ${AppDates.dateTime(d)}';
  static String withdrawnExplain(String office) =>
      'O escritório $office já não vê este pedido nem os seus dados. Se '
      'voltar a dar acesso, o pedido continua onde estava.';
  static const detailFailed = 'Não foi possível abrir este pedido.';
  static const notFoundTitle = 'Pedido não encontrado';
  static const notFoundHelp =
      'Este pedido não existe ou não é seu. Veja os seus pedidos na página '
      'inicial.';
  static const seeMyRequests = 'Ver os meus pedidos';
}

/// Copy do Novo pedido do cliente (005a, 03-design.md ecrã 2). Tratamento
/// formal; "Pedir" é criar o pedido, "Enviar ao escritório" só as respostas.
abstract final class NewClientRequestCopy {
  static const title = 'Novo pedido';
  static const intro =
      'Diga que seguro quer e a que escritório o pede. Depois de pedir, '
      'responde à lista do que o escritório precisa, como nos outros pedidos.';
  static const back = 'Os meus pedidos';

  /// 006a: o regresso quando se chegou pela escolha do caminho.
  static const backToChoice = 'Novo pedido';
  static const retry = 'Tentar de novo';

  // 1 Escritórios
  static String sectionOffices(bool single) =>
      single ? 'Escritório' : 'Escritórios';
  static String officesHint(bool single, int max) => single
      ? 'Só aparece o escritório com acesso aos seus dados.'
      : 'Só aparecem os escritórios com acesso aos seus dados, até $max. '
            'Cada um recebe o seu pedido e não sabe dos outros.';
  static String since(DateTime d) => 'Com acesso desde ${AppDates.date(d)}';
  static String officeLimit(int max) =>
      'Pode pedir a até $max escritórios de cada vez.';
  static const noAccess = 'Sem acesso';
  static String withdrawnOn(DateTime d) => 'Retirado a ${AppDates.dateTime(d)}';
  static String requestedOn(DateTime d) => 'Pedido a ${AppDates.dateTime(d)}';
  static const withdrawnExplain =
      'Retirou o acesso a este escritório. Para lhe pedir um seguro, tem de '
      'lhe dar acesso de novo.';
  static const pendingExplain =
      'Este escritório pediu acesso aos seus dados e está à espera da sua resposta.';
  static const notAcceptingExplain =
      'Este escritório não está a aceitar novos pedidos seus neste momento.';
  static const grantAgain = 'Dar acesso de novo';
  static const answerAccess = 'Responder ao pedido';
  static const officesError =
      'Não foi possível carregar os seus escritórios. Tente de novo.';

  /// "Retirado" / "Pendente" para leitura de ecrã e carimbo.
  static String officeSemantics(String name, DateTime? since, bool selected) =>
      [
        name,
        if (since != null) 'com acesso desde ${AppDates.date(since)}',
        selected ? 'escolhido' : 'não escolhido',
      ].join(', ');

  // 2 Tipos
  static const sectionTypes = 'Tipos de seguro';
  static String typesHint(int max) =>
      'Escolha um ou mais, até $max. Cada escritório recebe um pedido por '
      'seguro.';
  static String typeLimit(int max) =>
      'Já escolheu $max seguros. Para pedir mais, faça outro pedido.';
  static String openWith(List<String> offices) =>
      'Em curso com ${ClientRequestsCopy.joinNames(offices)}';
  static const typesError =
      'Não foi possível carregar os tipos de seguro. Tente de novo.';

  // 3 Nota
  static const sectionNote = 'Nota';
  static String noteLabel(bool single) =>
      single ? 'Para o escritório' : 'Para os escritórios';
  static String noteHelp(bool single) =>
      'Vai com o pedido, para ${single ? 'o escritório' : 'cada escritório escolhido'}. '
      'Não escreva aqui dados de saúde: se forem precisos, a lista pede-os.';
  static const noteSemantics = 'Nota para o escritório (opcional)';
  static String counter(int n, int max) => '$n / $max';

  // O que lhe vão pedir
  static const willAsk = 'O que lhe vão pedir';
  static const willAskHint =
      'A lista habitual de cada seguro. Depois de pedir, responde a cada '
      'escritório em separado.';
  static String forOffices(int n) =>
      n == 1 ? 'Para 1 escritório' : 'Para $n escritórios';
  static const emptyPreview =
      'Escolha pelo menos um seguro para ver aqui o que lhe vão pedir.';

  // Barra
  static String summary(List<String> types, List<String> offices) {
    final t = ClientRequestsCopy.joinNames(types);
    if (offices.length == 1) return '$t, ao escritório ${offices.first}';
    return '$t, a ${offices.length} escritórios';
  }

  static const summaryEmpty = 'Nada escolhido';
  static String lists(int n) => n == 1
      ? 'Responde depois a 1${_nb}lista.'
      : 'Responde depois a $n${_nb}listas: uma por seguro e escritório.';
  static String ask(int offices) => switch (offices) {
    0 => 'Pedir',
    1 => 'Pedir ao escritório',
    _ => 'Pedir a $offices${_nb}escritórios',
  };
  static const asking = 'A pedir…';
  static String blockReason(NewClientRequestBlock b) => switch (b) {
    NewClientRequestBlock.chooseType => 'Escolha pelo menos um seguro.',
    NewClientRequestBlock.chooseOffice ||
    NewClientRequestBlock.chooseOfficeAndType =>
      'Escolha o escritório e pelo menos um seguro.',
    NewClientRequestBlock.offline =>
      'Sem ligação. Pode pedir quando a ligação voltar.',
    NewClientRequestBlock.dailyLimit ||
    NewClientRequestBlock.openLimit => dailyLimit,
    NewClientRequestBlock.noteTooLong => 'A nota é demasiado longa.',
    NewClientRequestBlock.loading || NewClientRequestBlock.noActiveOffice => '',
  };

  // Avisos
  static const offlineBar =
      'Sem ligação à internet. Pode continuar a escolher; pedir fica '
      'disponível quando a ligação voltar.';
  static const dailyLimit = 'Atingiu o limite de pedidos por hoje.';
  static String dailyLimitDetail(int max) =>
      'Pode fazer até $max pedidos por dia. Amanhã volta a poder pedir; os '
      'pedidos que já fez estão em «Os meus pedidos».';
  static const noOfficeTitle =
      'Ainda não pode pedir: nenhum escritório tem acesso aos seus dados.';
  static const noOfficeBody =
      'Só pode pedir um seguro a um escritório com acesso. Pode dar acesso de '
      'novo a um escritório a quem o retirou, ou responder a um pedido de '
      'acesso.';

  // Confirmação
  static String confirmTitle(List<String> types, List<String> offices) {
    final t = ClientRequestsCopy.joinNames(types);
    return offices.length == 1
        ? 'Pedir $t ao escritório ${offices.first}?'
        : 'Pedir $t a ${offices.length}${_nb}escritórios?';
  }

  static String confirmIntro(bool single, bool hasNote) {
    final who = single ? 'O escritório recebe' : 'Cada escritório recebe';
    return '$who um pedido por seguro${hasNote ? ', com a sua nota:' : ':'}';
  }

  static String confirmOutro(bool single, int lists) => single
      ? 'O escritório é avisado. Depois, responde aqui à lista de cada seguro: '
            '$lists$_nb${lists == 1 ? 'lista' : 'listas'}.'
      : 'Os escritórios são avisados e nenhum sabe dos outros. Depois, '
            'responde aqui à lista de cada um: $lists${_nb}listas.';
  static const confirmAsk = 'Pedir';
  static const review = 'Rever antes';
  static const backToRequest = 'Voltar ao pedido';
  static const tryAgain = 'Tentar de novo';

  static String? sendError(
    ClientRequestSendError e, {
    String? officeName,
    bool online = true,
  }) => switch (e) {
    ClientRequestSendError.network when !online =>
      'Sem ligação. Não foi possível confirmar o pedido; quando a ligação '
          'voltar, carregue em «Tentar de novo»: não fica repetido.',
    ClientRequestSendError.network =>
      'Não foi possível confirmar o pedido. Pode tentar de novo: não fica '
          'repetido.',
    ClientRequestSendError.dailyLimit ||
    ClientRequestSendError.openLimit => dailyLimit,
    ClientRequestSendError.officeUnavailable =>
      officeName == null
          ? 'Um dos escritórios já não tem acesso aos seus dados.'
          : 'O escritório $officeName já não tem acesso aos seus dados.',
    ClientRequestSendError.officeNotAccepting => notAcceptingExplain,
    ClientRequestSendError.catalogChanged =>
      'A lista de seguros mudou. Reveja a sua escolha e tente de novo.',
    ClientRequestSendError.emailNotConfirmed =>
      'Confirme primeiro o email da sua conta para poder pedir.',
    ClientRequestSendError.notAuthorized =>
      'Não foi possível fazer o pedido. Nada foi enviado. Tente de novo.',
    // BUG-7: não se sabe se o servidor gravou; repetir é seguro.
    ClientRequestSendError.unknown =>
      'Não foi possível confirmar o pedido. Pode tentar de novo: não fica '
          'repetido.',
  };

  static const limitDetail = 'Nada foi enviado. Amanhã volta a poder pedir.';

  /// Só "Voltar ao pedido": nada a repetir.
  static bool canRetry(ClientRequestSendError e) =>
      e == ClientRequestSendError.network ||
      e == ClientRequestSendError.unknown;

  // Ao voltar de "Dar acesso de novo"
  static String accessAgainAnnounce(String office) =>
      'O escritório $office voltou a ter acesso e está escolhido.';

  /// Já havia [max] escritórios escolhidos: o escritório volta realçado, mas
  /// por escolher.
  static String accessAgainNotChosen(String office, int max) =>
      'O escritório $office voltou a ter acesso, mas não está escolhido: já '
      'escolheu $max escritórios. Para o escolher, tire um dos outros.';
}

/// Copy do ecrã por pedido (005a, 03-design.md ecrã 4).
abstract final class ClientRequestGroupCopy {
  static const back = 'Os meus pedidos';
  static String head(int offices, String? office) => offices == 1
      ? 'Pedido por si ao escritório ${office ?? ''}'.trim()
      : 'Pedido por si a $offices escritórios';
  static String sectionOffices(int n) => n == 1 ? 'Escritório' : 'Escritórios';
  static const officesHint =
      'Cada escritório recebeu o seu pedido e não sabe dos outros. Responda à '
      'lista de cada um, em separado: as respostas só seguem quando carregar '
      'em «Enviar ao escritório». Depois de analisar o pedido, cada '
      'escritório contacta-o com as propostas.';
  static const officeNotified = 'O escritório foi avisado.';
  static const dossierNote =
      'O que enviar a um escritório fica no seu dossiê e é sugerido na lista '
      'do outro.';
  static String toAnswer(int items) =>
      'Por responder · $items$_nb${items == 1 ? 'item' : 'itens'}';
  static const respond = 'Responder';
  static const keepGoing = 'Continuar';
  static const view = 'Ver';
  static const refused = 'Este escritório não pode aceitar este pedido';
  static const withdrawnExplain =
      'Este escritório já não vê o pedido nem os seus dados. Se lhe voltar a '
      'dar acesso, o pedido continua onde estava.';
  static String madeTitle(String type, int offices) =>
      'Pedido feito: $type, a $offices escritórios.';
  static const madeDetail =
      'Os escritórios foram avisados. Agora responda à lista de cada um, '
      'abaixo; as respostas só seguem quando carregar em «Enviar ao '
      'escritório».';
  static const yourNote = 'A sua nota';
  static const loadFailed =
      'Não foi possível abrir este pedido. Tente de novo.';
  static String offline(DateTime? at) => at == null
      ? 'Sem ligação à internet. Pode não estar a ver o estado atual de cada '
            'escritório.'
      : 'Sem ligação à internet. Está a ver o estado de cada escritório '
            'carregado às ${AppDates.time(at)}; pode não estar atualizado.';
}
