import '../../../core/format/dates.dart';
import '../../requests/domain/offer_models.dart';
import '../../requests/domain/public_request_models.dart';
import 'public_requests_copy.dart';

/// Copy do lado do cliente da 006b (03-design.md, ecrãs 9 a 12). Tratamento
/// formal. As frases de confiança repetem-se de propósito.
abstract final class OffersCopy {
  // ---- Linha de estado (ecrã 9) ---------------------------------------------
  static String withOffers(int n) =>
      '$n\u00a0${n == 1 ? 'oferta' : 'ofertas'}. Pode escolher já.';
  static String withOffersDetail(DateTime? until) =>
      '${until == null ? 'Aceita ofertas' : 'Aceita ofertas até ${pubDate(until)}'}'
      '; fecha mais cedo se chegar a 3.';
  static String chooseUntilTitle(DateTime? d) =>
      d == null ? 'Escolha já' : 'Escolha até ${pubDate(d)}';
  static const chooseUntilDetail =
      'Já não recebe ofertas. Se não escolher até lá, o pedido termina sem '
      'escolha.';
  static String awaiting(String office, DateTime? until) =>
      'À espera da confirmação de $office'
      '${until == null ? '' : ', até ${pubDate(until)}'}';
  static const awaitingDetail =
      'O escritório confirma o prémio depois de ver os seus dados. Responda '
      'ao pedido para ele poder confirmar.';
  static const respondRequest = 'Responder ao pedido';
  static String deadlinePassed(String office, DateTime? until) =>
      '$office não confirmou${until == null ? '' : ' até ${pubDate(until)}'}';
  static String deadlinePassedDetail(DateTime? chooseUntil) =>
      'Pode continuar à espera ou escolher outra oferta'
      '${chooseUntil == null ? '' : ' até ${pubDate(chooseUntil)}'}.';
  static String refused(String office) =>
      '$office não pode aceitar este pedido';
  static String refusedDetail(String office, DateTime? chooseUntil) =>
      'Pode escolher outra oferta'
      '${chooseUntil == null ? '' : ' até ${pubDate(chooseUntil)}'}. '
      '$office continua com acesso aos seus dados até o retirar.';
  static String accessWithdrawn(String office) => 'Retirou o acesso a $office';
  static String accessWithdrawnDetail(DateTime? chooseUntil) =>
      'Pode escolher outra oferta'
      '${chooseUntil == null ? '' : ' até ${pubDate(chooseUntil)}'}.';
  static String confirmed(String office, DateTime? at) =>
      'Prémio confirmado por $office${at == null ? '' : ' a ${pubDate(at)}'}';
  static String endedNoChoice(DateTime? d) =>
      'Terminou sem escolha${d == null ? '' : ' a ${pubDate(d)}'}';

  static String subtitleOffers(int n) =>
      '$n\u00a0${n == 1 ? 'oferta' : 'ofertas'}';

  // ---- Comparação Indicativo | Confirmado -----------------------------------
  static const indicative = 'Indicativo';
  static const confirmedLabel = 'Confirmado';
  static const withinRange = 'Dentro do intervalo da oferta.';
  static String aboveMax(int pct) => '$pct% acima do máximo';
  static String reasonOf(String reason) => 'Motivo do escritório: $reason.';
  static String? premiumRange(PublicRequestChoice c) =>
      c.premiumMin == null || c.premiumMax == null
      ? null
      : '${c.premiumMin!.format()} a ${c.premiumMax!.format()} €';

  // ---- Acima de 10% (3.9) ---------------------------------------------------
  static String overThresholdTitle(int pct) =>
      'O prémio confirmado está $pct% acima do máximo da oferta.';
  static const overThresholdDetail =
      'Pode continuar com {office} ou retirar-lhe o acesso e voltar às outras '
      'ofertas válidas. As outras ofertas continuam aqui até ao fim da '
      'validade.';
  static String overThresholdBody(String office) =>
      overThresholdDetail.replaceFirst('{office}', office);
  // Polimento da 006b: "Retirar acesso e voltar às ofertas" ficava cortado a
  // 390; a frase do aviso já diz que volta às outras ofertas.
  static const withdrawAndBack = 'Retirar o acesso';
  static String withdrawTitle(String office) => 'Retirar o acesso a $office?';
  static String withdrawMessage(String typeName) =>
      'O escritório deixa de ver os seus dados e o pedido de $typeName que '
      'lhe fez. Volta às ofertas que ainda são válidas.';
  static const keepAccess = 'Manter o acesso';
  static const withdrawAccess = 'Retirar o acesso';
  static const withdrawing = 'A retirar…';
  static const withdrawFailed =
      'Não foi possível retirar o acesso. Tente de novo.';
  static const withdrawOffline =
      'Sem ligação. Pode retirar o acesso quando a ligação voltar.';

  // ---- Secção Ofertas -------------------------------------------------------
  static const offersTitle = 'Ofertas';
  static String offersCount(int n, int max) => '$n de $max';
  static const offersHelp1 =
      'Por ordem de chegada. São indicativas: o escritório que escolher '
      'confirma o prémio depois de ver os seus dados.';
  static const offersHelp2 =
      'Os escritórios não veem as ofertas uns dos outros.';
  static String offersHelpConfirmed(String office) =>
      'As outras ofertas ficam aqui até ao fim da validade. Para escolher '
      'outra, retire primeiro o acesso a $office.';
  static const endedTitle = 'O pedido terminou sem escolha.';
  static const endedDetail =
      'As ofertas já não podem ser escolhidas e nenhum escritório recebeu os '
      'seus dados. Pode publicar um pedido novo.';
  static const newPublic = 'Fazer novo pedido público';
  static const offersLoadFailed =
      'Não foi possível carregar as ofertas. Tente de novo.';
  static const chooseOffer = 'Escolher esta oferta';
  static const chooseOffline =
      'Sem ligação. Pode escolher quando a ligação voltar.';
  static String choosePending(String office, DateTime? until) =>
      'Já escolheu uma oferta. Pode escolher outra se $office não confirmar '
      '${until == null ? 'a tempo' : 'até ${pubDate(until)}'}.';
  static String chosenLine(DateTime at) =>
      'Escolheu esta oferta a ${pubDateTime(at)}';
  static String expiredNote(DateTime? until) =>
      '${until == null ? 'Expirada' : 'Válida até ${pubDate(until)}'}. Já não '
      'pode ser escolhida.';
  static const unavailableNote = 'Esta oferta já não pode ser escolhida.';
  static String sheetLabel(int position, int total, String office) =>
      'Oferta $position de $total, $office';

  // ---- Decisão 3 ------------------------------------------------------------
  static String previousAccessTitle(String office) => 'E o acesso de $office?';
  static String previousAccessMessage(String office, DateTime? since) =>
      '$office tem acesso aos seus dados'
      '${since == null ? '' : ' desde ${pubDate(since)}'}. Ao escolher outra '
      'oferta, pode retirar-lhe o acesso ou mantê-lo.';

  // ---- O que os escritórios veem --------------------------------------------
  static const notSeenChose =
      'Já não é visto pelos escritórios aderentes: escolheu uma oferta.';
  static String notSeenThree(int n) =>
      'Já não é visto pelos escritórios aderentes: chegou a $n\u00a0ofertas.';
  static List<String> sheetFooter(MyPublicRequest r, DateTime now) {
    final base = PublicRequestsCopy.sheetFooter(r, now);
    final tail = switch (r.phase) {
      PublicRequestPhase.withOffers =>
        'Aceita ofertas até ${pubDate(r.offersUntil ?? r.openUntil)}',
      PublicRequestPhase.toChoose ||
      PublicRequestPhase.chosen ||
      PublicRequestPhase.confirmed => 'Já não aceita ofertas',
      PublicRequestPhase.expired =>
        'Fechado a ${pubDate(r.chooseUntil ?? r.closedAt ?? r.openUntil)}',
      _ => base.last,
    };
    return [...base.take(2), tail];
  }

  static const cancelBlockWithOffers =
      'Se já não precisar deste pedido, pode cancelá-lo. Os escritórios '
      'deixam de o ver e as ofertas que recebeu deixam de poder ser '
      'escolhidas.';
  static const cancelMessageWithOffers =
      'Os escritórios deixam de o ver de imediato e as ofertas que recebeu '
      'deixam de poder ser escolhidas.';

  static String offlinePage(DateTime loadedAt) =>
      'Sem ligação à internet. Está a ver o pedido carregado às '
      '${AppDates.time(loadedAt)}; pode não estar atualizado. Escolher e '
      'cancelar ficam disponíveis quando a ligação voltar.';

  // ---- Escolher a oferta (ecrã 10) ------------------------------------------
  static const backToOffers = 'Ofertas';
  static const chooseTab = 'Dar acesso';
  static String chooseTitle(String office) => 'Escolher a oferta de $office';
  static const chooseIntro =
      'Ao escolher, dá acesso aos seus dados a este escritório, e só a este.';
  static const whoWillSee = 'Quem passa a ver';
  static const staysWithYou = 'Fica consigo';
  static String sees1(String office) =>
      '$office: o seu nome, email e telefone.';
  static const sees2 =
      'Os dados e documentos que guardar aqui, e os que o escritório lhe '
      'pedir. Podem incluir dados de saúde.';
  static const sees3 =
      'Todas as pessoas que trabalham neste escritório e usam o ProDossier.';
  static String stopsSeeing(String office) =>
      '$office deixa de ver os seus dados ao mesmo tempo.';
  static const stays1 =
      'Os outros escritórios que lhe deram oferta não sabem que escolheu, '
      'nem quem.';
  static const stays2 = 'A administração da plataforma não vê os seus dados.';
  static const stays3 =
      'Pode retirar o acesso quando quiser, em Com quem partilho.';
  static String reaccess(DateTime at) =>
      'Retirou o acesso a este escritório a ${pubDate(at)}. Ao escolher, '
      'volta a ter acesso.';
  static const nextTitle = 'O que acontece a seguir';
  static String next1(String office, String typeName) =>
      '$office recebe um pedido de $typeName com o seu resumo e esta oferta.';
  static const next2 =
      'Responde à lista do que o escritório precisa, como num pedido normal.';
  static String next3(DateTime? until) =>
      'O escritório confirma o prémio${until == null ? '' : ' até ${pubDate(until)}'}'
      ' (3 dias úteis). Se não confirmar, pode escolher outra oferta.';
  static const fullTextTitle = 'Texto completo';
  static String textVersion(String version) => 'Versão do texto: $version';
  static String barLine(String office) =>
      'Ao escolher, $office passa a ver os seus dados.';
  static const barSub = 'A sua resposta fica registada com data e hora.';
  static const cancel = 'Cancelar';
  static const giveAccessAndChoose = 'Dar acesso e escolher';
  static const sharing = 'A partilhar…';
  static const blockLoading =
      'Pode escolher quando a oferta estiver carregada.';
  static const blockOffline =
      'Sem ligação. Pode escolher quando a ligação voltar.';
  static const blockPrevious =
      'Responda primeiro ao que fazer ao acesso anterior.';
  static const chooseOfflineBar =
      'Sem ligação à internet. Escolher fica disponível quando a ligação '
      'voltar.';
  static const errNetwork =
      'Não foi possível confirmar a escolha. Pode tentar de novo: não fica '
      'repetida.';
  static const errUnavailable = 'Esta oferta já não pode ser escolhida.';
  static const errUnavailableDetail =
      'Nada foi partilhado. Pode ter expirado ou deixado de estar '
      'disponível.';
  static const errConsent =
      'O texto da autorização mudou. Leia a versão nova e carregue em Dar '
      'acesso e escolher de novo.';
  static const errEmail =
      'Confirme o seu email (o link que lhe enviámos) para poder escolher.';
  static const errNotAuthorized = 'Esta conta não pode escolher ofertas.';
  static const errUnknown =
      'Não foi possível confirmar a escolha. Pode tentar de novo: não fica '
      'repetida.';
  static const backToOffersButton = 'Voltar às ofertas';
  static const retry = 'Tentar de novo';
  static const loadFailed =
      'Não foi possível abrir esta oferta. Tente de novo.';

  // ---- Pedido feito (ecrã 11) -----------------------------------------------
  static String madeTitle(String office) =>
      'Acesso dado a $office. Pedido feito.';
  static String madeDetail(DateTime? until) =>
      'Responda à lista do que o escritório precisa. Depois de ver os seus '
      'dados, confirma o prémio${until == null ? '' : ' até ${pubDate(until)}'}.';
  static const publicRequestTitle = 'Pedido público';
  static const chosenOfferIntro =
      'A oferta que escolheu. É indicativa: o prémio só fica firme quando o '
      'escritório o confirmar.';
  static const viewPublicRequest = 'Ver o pedido público';
  static const contextFailed =
      'Não foi possível carregar o pedido público. Tente de novo.';

  // ---- Os meus pedidos (ecrã 12) --------------------------------------------
  static const viewOffers = 'Ver as ofertas';
  static String statusLine(MyPublicRequest r) {
    final c = r.choice;
    final office = c?.officeName ?? '';
    if (c?.state == ChoiceState.accessWithdrawn) return accessWithdrawn(office);
    return switch (r.phase) {
      PublicRequestPhase.withOffers => withOffers(r.offersCount),
      PublicRequestPhase.toChoose => chooseUntilTitle(r.chooseUntil),
      PublicRequestPhase.chosen => switch (c?.state) {
        ChoiceState.deadlinePassed => deadlinePassed(office, c?.confirmUntil),
        ChoiceState.refused => refused(office),
        ChoiceState.accessWithdrawn => accessWithdrawn(office),
        _ => awaiting(office, c?.confirmUntil),
      },
      PublicRequestPhase.confirmed => confirmed(
        office,
        c?.confirmedAt ?? r.closedAt,
      ),
      PublicRequestPhase.expired => endedNoChoice(r.chooseUntil ?? r.closedAt),
      _ => PublicRequestsCopy.statusLine(r),
    };
  }
}
