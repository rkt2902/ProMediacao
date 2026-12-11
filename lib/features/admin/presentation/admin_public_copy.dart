import '../../../core/format/dates.dart';

/// Textos de "Pedidos públicos" do admin (03-design-006c.md, ecrã 21). Só
/// contagens: nunca resumos, ofertas, pedidos, nomes de pessoas nem emails.
abstract final class AdminPublicCopy {
  // ---- Entrada na Plataforma --------------------------------------------------
  static const entryTitle = 'Pedidos públicos';
  static String entrySupport(int adhering, int published) =>
      '${adhering == 1 ? '1 escritório aderente' : '$adhering escritórios aderentes'}'
      ' · ${published == 1 ? '1 publicação' : '$published publicações'} '
      'nos últimos 30 dias';
  static const entryStopped = 'Publicações paradas pelo limite global';
  static const entryView = 'Ver pedidos públicos';

  // ---- Página -------------------------------------------------------------------
  static const back = 'Plataforma';
  static const title = 'Pedidos públicos';
  static const identification =
      'Números do mercado e escritórios aderentes. Só contagens: nunca '
      'resumos, ofertas, pedidos, nomes de pessoas nem emails.';

  static const periodLabel = 'Período';
  static const filterType = 'Tipo';
  static const filterDistrict = 'Distrito';
  static const filterAll = 'Todos';

  // Avisos
  static String stoppedTitle(bool publish) => publish
      ? 'As publicações estão paradas pelo limite global.'
      : 'Os registos estão parados pelo limite global.';
  static String stoppedBody({
    required bool publish,
    required DateTime since,
    required int inLastHour,
    required int limit,
  }) => publish
      ? 'Desde as ${AppDates.time(since)}: $inLastHour publicações na última '
            'hora, com o limite em $limit. As seguintes são recusadas com '
            '«De momento não é possível publicar. Tente mais tarde.» e nada '
            'é criado. Volta sozinho quando a última hora baixar das $limit.'
      : 'Desde as ${AppDates.time(since)}: $inLastHour registos na última '
            'hora, com o limite em $limit. Os seguintes são recusados e nada '
            'é criado. Volta sozinho quando a última hora baixar dos $limit.';
  static String refusedSince(DateTime since, int n) =>
      'Recusadas desde as ${AppDates.time(since)}: $n.';
  static const seeLimits = 'Ver limites';
  static String flaggedTitle(int n) => n == 1
      ? '1 escritório assinalado: confirmações acima do máximo.'
      : '$n escritórios assinalados: confirmações acima do máximo.';
  static const flaggedBody =
      'Mais de 30% das confirmações acima do máximo da oferta, depois de '
      'pelo menos 10. Não tem efeito automático: decide se suspende.';
  static const seeOffice = 'Ver o escritório';

  // Mercado
  static const marketTitle = 'Mercado';
  static const labelPublished = 'Publicações';
  static const labelOffers = 'Ofertas';
  static const labelChosen = 'Escolhas';
  static const labelConfirmed = 'Confirmações';
  static String aboveMax(int n) => '$n\u00A0acima do máximo';
  static const defRegistered = 'Registos de clientes';
  static const defRegisteredNote = 'Não se dividem por tipo nem por distrito.';
  static const defWithin = 'Confirmadas dentro do intervalo';
  static const defAbove = 'Confirmadas acima do máximo';
  static const defNoOffers = 'Terminaram sem ofertas';
  static const defCancelled = 'Cancelados pelo cliente';
  static const byDistrictTitle = 'Por distrito';
  static String byDistrictCount(int n, int total) =>
      '$n de $total com publicações';
  static const colDistrict = 'Distrito';
  static String districtLine(int published, int offers, int chosen) =>
      '${_n(published, 'publicação', 'publicações')} · '
      '${_n(offers, 'oferta', 'ofertas')} · '
      '${_n(chosen, 'escolha', 'escolhas')}';
  static String _n(int n, String one, String many) =>
      n == 1 ? '1 $one' : '$n $many';
  static const marketError =
      'Não foi possível carregar os números do mercado. Tente de novo.';

  // Escritórios aderentes
  static const officesTitle = 'Escritórios aderentes';
  static const officesSupport =
      'Contagens do período escolhido. A marca «Assinalado» conta desde o '
      'início: mais de 30% das confirmações acima do máximo, depois de pelo '
      'menos 10.';
  static const officesSupport2 =
      'Suspender pára a receção de imediato e fica registado quem e quando, '
      'sem motivo escrito.';
  static const colOffice = 'Escritório';
  static const colOffers = 'Ofertas';
  static const colChosen = 'Escolhidas';
  static const colAbove = 'Acima do máx.';
  static const colMedian = 'Mediana';

  /// Rótulos completos da lista empilhada (as abreviaturas só no cabeçalho).
  static const colAboveFull = 'Acima do máximo';
  static const colMedianFull = 'Tempo mediano';
  static const colState = 'Pedidos públicos';
  static String officeMeta(String? district, String? asf) => [
    if (district != null && district.isNotEmpty) district,
    if (asf != null && asf.isNotEmpty) 'N.º\u00A0ASF\u00A0${_groupDigits(asf)}',
  ].join(' · ');

  /// "407285113" -> "407 285 113", com espaços que não quebram.
  static String _groupDigits(String s) {
    if (!RegExp(r'^\d{9}$').hasMatch(s)) return s;
    return '${s.substring(0, 3)}\u00A0${s.substring(3, 6)}\u00A0${s.substring(6)}';
  }

  static const _typeNames = {
    'automovel': 'Automóvel',
    'multirriscos_habitacao': 'Multirriscos Habitação',
  };

  /// "Automóvel e Multirriscos Habitação · 3 distritos". Um código fora do
  /// catálogo da v1 cai na contagem.
  static String officeScope(List<String> typeCodes, int districts) {
    final names = [for (final c in typeCodes) _typeNames[c]];
    final types = names.isNotEmpty && !names.contains(null)
        ? names.join(' e ')
        : _n(typeCodes.length, 'tipo', 'tipos');
    return '$types · ${_n(districts, 'distrito', 'distritos')}';
  }

  static String aboveOf(int above, int confirmed) => '$above de $confirmed';
  static String aboveOfSpoken(int above, int confirmed) =>
      '$above de $confirmed confirmações';
  static const noValue = '—';
  static const flagged = 'Assinalado.';
  static String flaggedLine(int above, int total, int pct) =>
      'Acima do máximo em $above de $total confirmações ($pct%), desde o início.';
  static const stateOn = 'Ligado';
  static const stateOff = 'Desligado';
  static const stateSuspended = 'Suspenso';
  static String since(DateTime d) => 'Desde ${AppDates.date(d)}';
  static String on(DateTime d) => 'A ${AppDates.dateTime(d)}';
  static const suspend = 'Suspender';
  static const reactivate = 'Reativar';
  static String suspendFor(String name) => 'Suspender o escritório $name';
  static String reactivateFor(String name) => 'Reativar o escritório $name';
  static const showMore = 'Mostrar mais';
  static const loadingMore = 'A mostrar mais…';
  static String shown(int n, int total) => 'A mostrar $n de $total';
  static const moreError =
      'Não foi possível mostrar mais escritórios. Tente de novo.';
  static const officesError =
      'Não foi possível carregar os escritórios. Tente de novo.';
  static const offlineReason =
      'Sem ligação. Suspender e reativar ficam disponíveis quando a ligação '
      'voltar.';
  static const emptyTitle = 'Ainda sem escritórios aderentes.';
  static const emptyBody =
      'Os escritórios ligam-se em Clientes, «Receber pedidos públicos». '
      'Aparecem aqui a partir daí, com as suas contagens.';

  // Suspender (ConfirmSheet)
  static String suspendTitle(String name) => 'Suspender o escritório $name?';
  static const suspendBody1 =
      'Os mediadores deixam de ver pedidos públicos e de dar ofertas, de '
      'imediato, e não podem voltar a ligar.';
  static String suspendBody2(int? pending) {
    final subject = pending == null
        ? 'As ofertas do escritório que ainda não foram escolhidas passam'
        : (pending == 1
              ? 'A 1 oferta do escritório que ainda não foi escolhida passa'
              : 'As $pending ofertas do escritório que ainda não foram '
                    'escolhidas passam');
    return '$subject a «Já não disponível» para os clientes. As escolhas em '
        'curso seguem: o escritório ainda pode confirmar o prémio.';
  }

  static const suspendBody3 =
      'Fica registado quem suspendeu e quando. Pode reativar a qualquer '
      'momento.';
  static const suspendConfirm = 'Suspender';
  static const suspending = 'A suspender…';
  static const suspendFailed =
      'Não foi possível suspender. Nada foi alterado. Tente de novo.';

  // Reativar (ConfirmSheet)
  static String reactivateTitle(String name) => 'Reativar o escritório $name?';
  static const reactivateBody1 =
      'Os mediadores voltam a ver os pedidos públicos dos tipos e distritos '
      'que tinham escolhido e a poder dar ofertas.';
  static const reactivateBody2 =
      'As ofertas que ainda não tinham sido escolhidas voltam a estar '
      'disponíveis nos pedidos que ainda aceitam escolhas.';
  static const reactivateBody3 = 'Fica registado quem reativou e quando.';
  static const reactivateConfirm = 'Reativar';
  static const reactivating = 'A reativar…';
  static const reactivateFailed =
      'Não foi possível reativar. Nada foi alterado. Tente de novo.';
  static const cancel = 'Cancelar';

  // Limites e tarefa agendada
  static const limitsTitle = 'Limites e tarefa agendada';
  static const limitsSupport =
      'Os limites mudam na configuração da plataforma, sem ecrã nesta fase.';
  static const limitPublish = 'Publicações';
  static const limitRegister = 'Registos de clientes';

  /// Limite de consultas de resumos por hora e por escritório (spec 7.4).
  static const readLimitPerHour = 300;
  static const limitReads = 'Consultas de resumos';
  static const limitTask = 'Tarefa agendada';
  static const working = 'A funcionar';
  static String lastHour(int n, int limit) =>
      '$n na última hora · limite $limit';
  static String stoppedSinceLabel(DateTime since) =>
      'Paradas desde as ${AppDates.time(since)}';
  static String stoppedSinceRegisters(DateTime since) =>
      'Parados desde as ${AppDates.time(since)}';
  static String stoppedLine(int n, int limit, int refused) =>
      '$n na última hora · limite $limit · '
      '${refused == 1 ? '1 recusada' : '$refused recusadas'}';
  static String stoppedLineRegisters(int n, int limit, int refused) =>
      '$n na última hora · limite $limit · '
      '${refused == 1 ? '1 recusado' : '$refused recusados'}';
  static String readLimitedTitle(int n) => n == 1
      ? '1 escritório limitado no período'
      : '$n escritórios limitados no período';
  static String readLimitedWho(String name, int times) =>
      '$name, ${times == 1 ? '1 vez' : '$times vezes'}';
  static String readLimitedDetail(DateTime? last, int limit) =>
      '${last == null ? '' : 'a ${AppDates.dateTime(last)} · '}'
      'limite $limit por hora, por escritório';
  static const readLimitedNone = 'Nenhum escritório limitado no período';
  static const taskOk = 'Sem falhas nas últimas 24 h';
  static String taskLast(DateTime? at) => at == null
      ? 'Ainda sem corridas · de 15 em 15 min'
      : 'Última corrida a ${AppDates.dateTime(at)} · de 15 em 15 min';
  static String taskFailures(int n) =>
      n == 1 ? '1 falha nas últimas 24 h' : '$n falhas nas últimas 24 h';
  static const taskFailuresDetail =
      'Repete na corrida seguinte; nada fica a meio.';

  // Offline, carregar, erro, permissão
  static String offlineBar(DateTime? at) => at == null
      ? 'Sem ligação à internet. Está a ver os números carregados; podem não '
            'estar atualizados. Suspender e reativar ficam disponíveis quando '
            'a ligação voltar.'
      : 'Sem ligação à internet. Está a ver os números carregados às '
            '${AppDates.time(at)}; podem não estar atualizados. Suspender e '
            'reativar ficam disponíveis quando a ligação voltar.';
  static String numbersOf(DateTime at) => 'números de ${AppDates.dateTime(at)}';
  static const retry = 'Tentar de novo';
  static const filtersOffline =
      'Sem ligação. Pode mudar os filtros quando a ligação voltar.';
  static const forbiddenTitle = 'Esta página não está disponível';
  static const forbiddenBody =
      'Pode ter seguido uma ligação antiga ou que não é para a sua conta.';
  static const forbiddenMediator = 'Ver os seus clientes';
  static const forbiddenClient = 'Ver os seus pedidos';
  static String range(DateTime? since, DateTime? until) {
    if (since == null || until == null) return 'Desde o início';
    return AppDates.range(since, until);
  }
}
