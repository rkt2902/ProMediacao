import '../../../core/format/dates.dart';
import '../../requests/application/offer_form_controller.dart';
import '../../requests/application/premium_confirm_controller.dart';
import '../../requests/domain/offer_models.dart';

/// Copy do lado do mediador da 006b (03-design.md, ecrãs 13 a 18).
/// Tratamento formal. Nada aqui diz quem é o cliente nem o que os outros
/// escritórios fizeram.
abstract final class MediatorOffersCopy {
  static const retry = 'Tentar de novo';
  static const backToPublicRequests = 'Pedidos públicos';
  static const viewPublicRequests = 'Ver pedidos públicos';
  static const backToRequest = 'Voltar ao pedido';
  static const cancel = 'Cancelar';

  // ---- Resumo: "A sua oferta" (ecrã 13) ---------------------------------------
  static const groupTitle = 'A sua oferta';
  static const groupHint = 'Assim a vê o cliente';
  static String offersLine(int n, int max) => 'Ofertas: $n de $max';
  static String offersLineUntil(int n, int max, DateTime until) =>
      'Ofertas: $n de $max · até ${AppDates.date(until)}';
  static String acceptsUntil(DateTime d) =>
      'Aceita ofertas até ${AppDates.date(d)}';
  static const giveSupport =
      'Cada escritório dá uma oferta e pode alterá-la uma vez. O escritório '
      'não vê as ofertas dos outros.';
  static const give = 'Dar oferta';
  static const giveOffline =
      'Sem ligação. Pode dar a oferta quando a ligação voltar.';
  static String sentOn(DateTime d) =>
      'Oferta enviada a ${AppDates.dateTime(d)}';
  static const canEditNote =
      'Pode alterá-la uma vez enquanto o pedido estiver aberto.';
  static const edit = 'Alterar a oferta';
  static String editedNoMore(DateTime d) =>
      'Alterada a ${AppDates.date(d)} · já não pode alterar';
  static const sentSheetKicker = 'Enviada a';

  // ---- Bloquear este cliente ---------------------------------------------------
  static const blockSupport =
      'Se este pedido lhe parecer falso ou abusivo, pode bloquear quem o '
      'publicou. Não fica a saber quem é.';
  static const blockAction = 'Bloquear este cliente';
  static const blockTitle = 'Bloquear quem publicou este pedido?';
  static const blockMessage =
      'Deixa de ver os pedidos públicos desta pessoa, os de agora e os '
      'futuros, e ela deixa de lhe poder fazer pedidos. Se lhe deu uma '
      'oferta, deixa de poder ser escolhida.';
  static const blockDetail =
      'Não fica a saber quem é, e a pessoa não sabe que foi bloqueada. Pode '
      'desbloquear em Clientes, «Bloqueados por pedido público».';
  static const blockConfirm = 'Bloquear';
  static const blocking = 'A bloquear…';
  static const blockFailed =
      'Não foi possível bloquear. Nada foi alterado. Tente de novo.';
  static const blockedSupport =
      'Bloqueou quem publicou este pedido. Pode desbloquear em Clientes.';
  static const blockOffline =
      'Sem ligação. Pode bloquear quando a ligação voltar.';

  // ---- Dar oferta (ecrã 14) ----------------------------------------------------
  static const formTitleCreate = 'Dar oferta';
  static const formTitleEdit = 'Alterar a oferta';
  static const viewSummary = 'Ver o resumo';
  static const closeDialog = 'Fechar';
  static String formRequestLine(String typeName, String district, String ref) =>
      '$typeName em $district · Ref. $ref';
  static const sectionInsurer = 'Seguradora';
  static const insurerHelp = 'A lista das seguradoras, ou «Outra».';
  static const insurerOtherLabel = 'Nome da seguradora';
  static const sectionPremium = 'Prémio anual';
  static const premiumMin = 'Mínimo';
  static const premiumMax = 'Máximo';
  static const euro = '€';
  static const premiumHelp = 'O máximo pode ir até 1,35 vezes o mínimo.';
  static String clientSees(String premium, int? monthlyMin, int? monthlyMax) {
    final month = monthlyMin == null || monthlyMax == null
        ? ''
        : ', cerca de $monthlyMin a $monthlyMax € por mês';
    return 'O cliente vê: $premium por ano$month.';
  }

  static const sectionCoverages = 'Coberturas';
  static String coveragesCount(int n, int total) => '$n de $total';
  static const sectionDeductible = 'Franquia e validade';
  static const deductibleLabel = 'Franquia';
  static const validityLabel = 'Validade';
  static const validityHelp =
      'De 7 a 30 dias. O cliente pode escolher a oferta até lá.';
  static String validityOption(int days, DateTime until) =>
      '$days dias · até ${AppDates.date(until)}';
  static const sectionNote = 'Nota';
  static const noteOptional = '(opcional)';
  static const noteLabel = 'Nota do escritório';
  static const noteHelp =
      'Sem contactos: o cliente vê os contactos do escritório depois de '
      'escolher a sua oferta.';
  static String noteCounter(int n, int max) => '$n de $max';
  static const previewTitle = 'Assim o cliente vê a sua oferta';
  static const previewEmpty =
      'Preencha o formulário para ver a oferta como o cliente a vê.';
  static const previewSide =
      'O cliente vê as ofertas por ordem de chegada, sem nenhuma em '
      'destaque. O escritório nunca vê as outras.';
  static const barLine =
      'O cliente vê a oferta com o nome do escritório e o '
      'n.º ASF.';
  static const barSub =
      'Pode alterá-la uma vez enquanto o pedido estiver aberto.';
  static const send = 'Enviar oferta';
  static const sending = 'A enviar a oferta…';
  static const saveChanges = 'Guardar alterações';
  static const saving = 'A guardar…';
  static const editNoticeTitle = 'Só pode alterar esta oferta uma vez.';
  static const editNoticeBody =
      'Depois de guardar, fica como está até ao fim da validade. O cliente '
      'vê «Alterada a {data}».';
  static String editNoticeBodyOn(DateTime d) =>
      'Depois de guardar, fica como está até ao fim da validade. O cliente '
      'vê «Alterada a ${AppDates.date(d)}».';
  static const sendOffline =
      'Sem ligação. Pode enviar quando a ligação voltar.';
  static const saveOffline =
      'Sem ligação. Pode guardar quando a ligação voltar.';
  static const noChanges = 'Ainda não alterou nada.';
  static const formOffline =
      'Sem ligação à internet. Pode continuar a preencher; enviar fica '
      'disponível quando a ligação voltar.';
  static const formOfflineEdit =
      'Sem ligação à internet. Pode continuar a preencher; guardar fica '
      'disponível quando a ligação voltar.';
  static const sendNetworkError =
      'Não foi possível enviar a oferta. Pode tentar de novo: não fica '
      'repetida.';
  static const saveNetworkError =
      'Não foi possível guardar as alterações. Pode tentar de novo: não fica '
      'repetido.';
  static const sendUnknownError =
      'Não foi possível enviar a oferta. Nada foi enviado. Tente de novo.';
  static const closedTitle = 'Este pedido já não aceita ofertas.';
  static const closedBody =
      'Pode ter chegado a 3 ofertas ou fechado entretanto. Nada foi enviado.';
  static const alreadyEdited =
      'Esta oferta já foi alterada. Nada foi alterado.';
  static const notAuthorized =
      'Só um mediador de um escritório pode dar ofertas.';
  static const invalidFields = 'Corrija os campos assinalados.';
  static const loadError =
      'Não foi possível abrir a página. Nada foi enviado. Tente de novo.';
  static const readLimited =
      'Atingiu o limite de consultas. Tente daqui a pouco.';
  static const unavailableTitle = 'Este pedido já não está disponível';
  static const unavailableBody =
      'Veja os pedidos públicos abertos nos seus tipos e distritos.';

  static String fieldError(
    OfferFieldError e, {
    String? maxAllowed,
    int? noteMax,
  }) => switch (e) {
    OfferFieldError.insurerMissing => 'Escolha a seguradora.',
    OfferFieldError.insurerOtherMissing => 'Escreva o nome da seguradora.',
    OfferFieldError.insurerOtherInvalid =>
      'Escreva um nome de seguradora sem símbolos e mais curto.',
    OfferFieldError.insurerOtherHasContact =>
      'O nome da seguradora não pode ter contactos.',
    OfferFieldError.minMissing => 'Escreva o prémio mínimo.',
    OfferFieldError.minInvalid =>
      'Escreva o prémio mínimo em euros, por exemplo 410 ou 410,50.',
    OfferFieldError.maxMissing => 'Escreva o prémio máximo.',
    OfferFieldError.maxInvalid =>
      'Escreva o prémio máximo em euros, por exemplo 520 ou 520,50.',
    OfferFieldError.maxBelowMin => 'O máximo tem de ser maior do que o mínimo.',
    OfferFieldError.maxAboveRatio =>
      maxAllowed == null
          ? 'O máximo não pode passar de 1,35 vezes o mínimo.'
          : 'O máximo não pode passar de $maxAllowed €.',
    OfferFieldError.coveragesEmpty => 'Escolha pelo menos uma cobertura.',
    OfferFieldError.deductibleMissing => 'Escolha a franquia.',
    OfferFieldError.validDaysInvalid => 'Escolha uma validade de 7 a 30 dias.',
    OfferFieldError.noteTooLong =>
      'A nota é demasiado longa (no máximo ${noteMax ?? 200} caracteres).',
    OfferFieldError.noteInvalid => 'A nota não pode ter os símbolos < ou >.',
    OfferFieldError.noteHasContact =>
      'A nota não pode ter contactos. O cliente vê os seus contactos depois '
          'de escolher a sua oferta.',
    OfferFieldError.rejected =>
      'Esta escolha já não está na lista. Escolha de novo.',
  };

  static const includesYours = 'inclui a sua';

  // ---- As minhas ofertas (ecrã 15) ---------------------------------------------
  static const myOffersTitle = 'As minhas ofertas';
  static String myOffersShortcut(int n) => 'As minhas ofertas · $n';
  static const myOffersSupport =
      'As ofertas do escritório, das mais recentes. Não mostram quem foi '
      'escolhido nem porquê.';
  static const colOffer = 'Oferta';
  static const colState = 'Estado';
  static const colRequest = 'Pedido';
  static const myOffersEmptyTitle = 'Ainda não deu ofertas.';
  static const myOffersEmptyBody =
      'Abra um pedido público e carregue em «Dar oferta». As ofertas que der '
      'ficam aqui.';
  static const myOffersError =
      'Não foi possível carregar as suas ofertas. Tente de novo.';
  static const myOffersMoreError =
      'Não foi possível mostrar mais ofertas. Tente de novo.';
  static const openRequest = 'Abrir o pedido';
  static const stampSent = 'Enviada';
  static const stampChosen = 'Escolhida';
  static const stampNotChosen = 'Não escolhida';
  static const stampExpired = 'Expirada';
  static const stampCancelled = 'Cancelado';
  static String byClient(DateTime d) => 'Pelo cliente, a ${AppDates.date(d)}';
  static String sentOnDay(DateTime d) => 'Enviada a ${AppDates.date(d)}';
  static String validUntilOn(DateTime d) => 'Válida até ${AppDates.date(d)}';
  static String chosenOn(DateTime d) => 'Escolhida a ${AppDates.date(d)}';
  static String requestClosedOn(DateTime d) =>
      'Pedido fechado a ${AppDates.date(d)}';
  static String myOffersShown(int shown, int total) =>
      'A mostrar $shown de $total';
  static String offerPremium(OfficeOffer o) {
    final min = o.content.premiumMin;
    final max = o.content.premiumMax;
    if (min == null || max == null) return '—';
    return '${min.format()} a ${max.format()} €';
  }

  // ---- Pedido nascido da escolha (ecrã 16) -------------------------------------
  static const premiumTitle = 'Confirmar o prémio';
  static String chosenIntro(DateTime? at) => at == null
      ? 'O cliente escolheu a sua oferta. Confirme o prémio depois de ver os '
            'dados completos.'
      : 'O cliente escolheu a sua oferta a ${AppDates.dateTime(at)}. '
            'Confirme o prémio depois de ver os dados completos.';
  static String deadlineLine(DateTime d) =>
      'Tem até ${AppDates.date(d)} (3 dias úteis). Depois disso, o cliente '
      'pode escolher outra oferta.';
  static String yourOffer(String premium, String? insurer) =>
      'A sua oferta: $premium por ano${insurer == null ? '' : ' · $insurer'}';
  static const premiumLabel = 'Prémio anual confirmado';
  static const premiumError = 'Escreva o prémio anual confirmado.';
  static const premiumInvalid =
      'Escreva o prémio em euros, por exemplo 498 ou 498,50.';
  static const within = 'Dentro do intervalo da oferta.';
  static const belowMin = 'Abaixo do mínimo da oferta.';
  static String above(int pct, String max) =>
      '$pct% acima do máximo da oferta ($max €). Indique o motivo.';
  static const reasonLabel = 'Motivo';
  static const reasonMissing = 'Escolha o motivo.';
  static const reasonInvalid =
      'Este motivo já não está na lista. Escolha de novo.';
  static const premiumSupport =
      'O cliente vê o valor ao lado da oferta. Acima do máximo, vê a '
      'percentagem e o motivo. Mais de 10% acima, pode retirar o acesso e '
      'voltar às outras ofertas.';
  static const confirmAction = 'Confirmar prémio';
  static const confirming = 'A confirmar…';
  static const confirmOffline =
      'Sem ligação. Pode confirmar quando a ligação voltar.';
  static String confirmTitle(String premium) =>
      'Confirmar o prémio de $premium €?';
  static String confirmMessage({
    required String indicative,
    required String premium,
    int? pct,
    String? reason,
  }) =>
      'O cliente vê: indicativo $indicative, confirmado $premium €'
      '${pct == null ? '' : ', $pct% acima do máximo'}'
      '${reason == null ? '' : ', com o motivo «$reason»'}. '
      'Só pode confirmar uma vez.';
  static const review = 'Rever';
  static const confirmFailed =
      'Não foi possível confirmar o prémio. Nada foi alterado. Tente de novo.';
  static const superseded =
      'O cliente escolheu outra oferta. Este prémio já não pode ser '
      'confirmado.';
  static const refusedMeanwhile =
      'Este pedido foi recusado. O prémio já não pode ser confirmado.';
  static const requestGone = 'Este pedido já não está disponível.';
  static String confirmedLine(String premium, DateTime? at) =>
      'Prémio confirmado: $premium €${at == null ? '' : ' a ${AppDates.dateTime(at)}'}';
  static String confirmedWithin(String indicative) =>
      'Dentro do intervalo da oferta ($indicative).';
  static String confirmedAbove(int pct, String? reason) =>
      '$pct% acima do máximo da oferta${reason == null ? '' : ' · $reason'}.';
  static String deadlinePassed(DateTime d) =>
      'Prazo de confirmação passado a ${AppDates.date(d)}.';
  static const deadlinePassedNote =
      'Ainda pode confirmar enquanto o cliente não escolher outra oferta.';
  static const contextError =
      'Não foi possível abrir esta secção. Tente de novo.';

  static String premiumFieldError(PremiumFieldError e) => switch (e) {
    PremiumFieldError.premiumMissing => premiumError,
    PremiumFieldError.premiumInvalid => premiumInvalid,
    PremiumFieldError.reasonMissing => reasonMissing,
    PremiumFieldError.reasonInvalid => reasonInvalid,
  };

  // ---- Secção "Pedido público" no pedido (só leitura) --------------------------
  static const publicTitle = 'Pedido público';
  static const publicSupport =
      'O resumo que o cliente publicou e a oferta que escolheu.';
  static const originTag = 'Pedido pelo cliente';

  // ---- Recusar (ecrã 16) ---------------------------------------------------------
  static const refuseSupport =
      'Se o escritório não puder aceitar este pedido, recuse-o. O cliente '
      'pode escolher outra oferta.';
  static const refuseAction = 'Recusar o pedido';
  static const refuseTitle = 'Recusar este pedido?';
  static const refuseMessage =
      'O cliente vê «Este escritório não pode aceitar este pedido» e pode '
      'escolher outra oferta. Não se desfaz.';
  static const refuseDetail =
      'O acesso aos dados do cliente mantém-se até ele o retirar.';
  static const refusing = 'A recusar…';
  static const refuseFailed =
      'Não foi possível recusar o pedido. Nada foi alterado. Tente de novo.';
  static const refuseNotAllowed = 'Este pedido já não pode ser recusado.';
  static String refusedLine(DateTime? d) =>
      d == null ? 'Pedido recusado.' : 'Pedido recusado a ${AppDates.date(d)}.';
  static const refusedNote =
      'O cliente vê que o escritório não pode aceitar o pedido. O acesso '
      'aos dados dele mantém-se até ele o retirar.';
  static const refuseOffline =
      'Sem ligação. Pode recusar quando a ligação voltar.';

  // ---- Bloqueados (ecrã 17) ------------------------------------------------------
  static const blockedTitle = 'Bloqueados por pedido público';
  static const blockedRowSupport =
      'Pessoas que bloqueou a partir de um resumo, sem saber quem são.';
  static const blockedView = 'Ver';
  static const blockedClose = 'Fechar';
  static const unblock = 'Desbloquear';
  static const unblocking = 'A desbloquear…';
  static const unblocked = 'Desbloqueado';
  static const unblockFailed =
      'Não foi possível desbloquear. Nada foi alterado. Tente de novo.';
  static const unblockOffline =
      'Sem ligação. Pode desbloquear quando a ligação voltar.';
  static const blocksError = 'Não foi possível carregar. Tente de novo.';
  static const blocksOffline =
      'Sem ligação à internet. Pode ver a lista, mas só desbloqueia quando a '
      'ligação voltar.';
  static String blockedRow(String typeName, String ref) =>
      '$typeName · Ref. $ref';
  static String blockedOn(DateTime? d) =>
      d == null ? 'Bloqueado' : 'Bloqueado a ${AppDates.date(d)}';
  static const backToClients = 'Clientes';
}

/// Texto do envio com erro na barra.
String? offerSendErrorText(OfferSendError? e, OfferFormMode mode) =>
    switch (e) {
      OfferSendError.network =>
        mode == OfferFormMode.edit
            ? MediatorOffersCopy.saveNetworkError
            : MediatorOffersCopy.sendNetworkError,
      OfferSendError.notAuthorized => MediatorOffersCopy.notAuthorized,
      OfferSendError.invalid => MediatorOffersCopy.invalidFields,
      OfferSendError.unknown => MediatorOffersCopy.sendUnknownError,
      _ => null,
    };
