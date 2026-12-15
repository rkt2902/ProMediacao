import '../../../core/format/dates.dart';

/// Textos da 006c do lado do mediador: números do escritório, escritório
/// suspenso e "Bloquear cliente" pela ficha (03-design-006c.md, ecrãs 19 e
/// 20). Frases fixas; nunca nomes de clientes.
abstract final class MediatorStatsCopy {
  // ---- Números do escritório (ecrã 19) ---------------------------------------
  static const groupTitle = 'Números do escritório';
  static const offersGroupTitle = 'Ofertas';
  static const offersGroupSupport =
      'Das mais recentes. Não mostram quem foi escolhido nem porquê.';
  static String myOffersShortcut(int n) =>
      'As minhas ofertas e os números · $n';

  static const periodLabel = 'Período';
  static const periodOffline =
      'Sem ligação. Pode mudar o período quando a ligação voltar.';
  static String range(DateTime? since, DateTime? until) {
    if (since == null || until == null) return 'Desde o início';
    return AppDates.range(since, until);
  }

  static const labelOffers = 'Ofertas dadas';
  static const labelChosen = 'Escolhidas';
  static const labelConfirmed = 'Confirmadas';
  static const labelAbove = 'Acima do máximo';
  static const labelMedian = 'Tempo mediano';
  static String ofGiven(int n) =>
      n == 1 ? 'de\u00A01\u00A0dada' : 'de\u00A0$n\u00A0dadas';
  static String ofChosen(int n) =>
      n == 1 ? 'de\u00A01\u00A0escolhida' : 'de\u00A0$n\u00A0escolhidas';
  static String ofConfirmed(int n) =>
      n == 1 ? 'de\u00A01\u00A0confirmada' : 'de\u00A0$n\u00A0confirmadas';
  static const medianSupport = 'do resumo aberto à oferta enviada';
  static const medianNoOffers = 'sem ofertas no período';
  static const medianNoData = 'sem dados suficientes';

  static String fewData(int n) => n == 1
      ? 'É só 1 oferta: cada oferta muda muito estes números.'
      : 'São só $n ofertas: cada oferta muda muito estes números.';
  static const noOffersInPeriod = 'O escritório não deu ofertas neste período.';
  static const countsNote =
      'Contam todas as ofertas do período, também as de pedidos que já foram '
      'apagados. A lista por baixo mostra só as que ainda existem.';
  static const rule30 =
      'Confirmar acima do máximo em mais de 30% das vezes, depois de 10 '
      'confirmações, fica assinalado à administração da plataforma.';

  static const neverTitle = 'Ainda não deu ofertas.';
  static const neverBody =
      'Abra um pedido público e carregue em «Dar oferta». As ofertas que der '
      'ficam aqui, com os números do escritório: escolhidas, confirmadas e o '
      'tempo até à oferta.';

  static const statsError =
      'Não foi possível carregar os números. Tente de novo.';
  static const retry = 'Tentar de novo';
  static String statsAsOf(DateTime d) => 'Números de ${AppDates.dateTime(d)}';

  // ---- Escritório suspenso -----------------------------------------------------
  static const suspendedTitle = 'A receção de pedidos públicos está suspensa.';
  static String suspendedBody(DateTime? since) =>
      '${since == null ? '' : 'Desde ${AppDates.dateTime(since)}. '}'
      'O escritório não vê pedidos novos nem pode dar ofertas, e não pode '
      'voltar a ligar. As ofertas que ainda não tinham sido escolhidas '
      'deixaram de estar disponíveis; se a receção for reativada, voltam nos '
      'pedidos que ainda aceitam escolhas. As escolhidas seguem: pode '
      'confirmar o prémio. Fale com a equipa do ProDossier.';
  static const stampUnavailableSince = 'Desde a suspensão';
  static String unavailableSince(DateTime? d) => d == null
      ? stampUnavailableSince
      : 'Desde a suspensão, a ${AppDates.date(d)}';

  // ---- Ficha: Bloquear cliente (ecrã 20) ---------------------------------------
  static const blockSupport =
      'Se este cliente usar os pedidos de forma abusiva, pode bloqueá-lo. Os '
      'pedidos em curso e o acesso aos dados mantêm-se.';
  static const blockAction = 'Bloquear cliente';
  static const blockOffline =
      'Sem ligação. Pode bloquear quando a ligação voltar.';
  static String blockTitle(String name) =>
      name.trim().isEmpty ? 'Bloquear este cliente?' : 'Bloquear $name?';
  static const blockMessage =
      'Deixa de lhe poder fazer pedidos a este escritório. Se tentar, vê '
      '«Este escritório não está a aceitar novos pedidos seus neste momento.»';
  static const blockPublic =
      'Os pedidos públicos que publicar a partir de agora deixam de lhe '
      'aparecer. Os que já lhe aparecem, e as ofertas já dadas, continuam '
      'como estão.';
  static const blockKeeps =
      'Os pedidos em curso e o acesso aos dados mantêm-se. Não fica escrito o '
      'motivo, e o cliente não sabe que foi bloqueado. Só vale para este '
      'escritório.';
  static const blockConfirm = 'Bloquear';
  static const blocking = 'A bloquear…';
  static const cancel = 'Cancelar';
  static const blockFailed =
      'Não foi possível bloquear. Nada foi alterado. Tente de novo.';
  static const blockRetry = 'Tentar de novo';
  static String blockedOn(DateTime d) =>
      'Bloqueou este cliente a ${AppDates.dateTime(d)}.';
  static const blockedSupport =
      'Ao desbloquear, volta a poder fazer-lhe pedidos, e os pedidos públicos '
      'que publicar voltam a aparecer-lhe.';
  static const unblock = 'Desbloquear';
  static const unblocking = 'A desbloquear…';
  static const unblockFailed =
      'Não foi possível desbloquear. Nada foi alterado. Tente de novo.';
  static String headBlocked(DateTime d) =>
      'Bloqueado por este escritório a ${AppDates.dateTime(d)}';
  static const headBlockedSupport =
      'Não lhe pode fazer novos pedidos. Os pedidos em curso e o acesso aos '
      'dados continuam.';
}
