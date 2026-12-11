/// Modelos da 006c do admin: "Pedidos públicos". Só contagens e nomes de
/// escritórios: nenhum destes tipos tem campos para resumos, ofertas, nomes
/// de pessoas ou emails, por isso o ecrã não os consegue mostrar.
library;

/// `admin_public_request_overview`: o mercado, os limites, os escritórios, o
/// fusível e a tarefa agendada (1 linha).
class PublicOverview {
  const PublicOverview({
    this.registered = 0,
    this.published = 0,
    this.offers = 0,
    this.chosen = 0,
    this.confirmedWithin = 0,
    this.confirmedAbove = 0,
    this.noOffers = 0,
    this.cancelled = 0,
    this.expired = 0,
    this.limitRead = 0,
    this.limitGlobalPublish = 20,
    this.limitGlobalRegister = 60,
    this.medianOfferSeconds,
    this.officesAdhering = 0,
    this.officesEnabled = 0,
    this.officesSuspended = 0,
    this.officesFlagged = 0,
    this.officesReadLimited = 0,
    this.publishLastHour = 0,
    this.publishFuseLimit = 20,
    this.registerLastHour = 0,
    this.registerFuseLimit = 60,
    this.publishStoppedSince,
    this.registerStoppedSince,
    this.publishRefusedLastHour = 0,
    this.registerRefusedLastHour = 0,
    this.lastTickAt,
    this.lastRetentionAt,
    this.taskFailures24h = 0,
  });

  final int registered;
  final int published;
  final int offers;
  final int chosen;
  final int confirmedWithin;
  final int confirmedAbove;
  final int noOffers;
  final int cancelled;
  final int expired;

  /// `limit_read`: NÚMERO de recusas por limite de consultas no período
  /// (não o limite, que é [AdminPublicCopy.readLimitPerHour] por hora).
  final int limitRead;
  final int limitGlobalPublish;
  final int limitGlobalRegister;
  final int? medianOfferSeconds;
  final int officesAdhering;
  final int officesEnabled;
  final int officesSuspended;
  final int officesFlagged;
  final int officesReadLimited;

  // Fusível (sempre "na última hora").
  final int publishLastHour;
  final int publishFuseLimit;
  final int registerLastHour;
  final int registerFuseLimit;

  /// Hora da 1.ª recusa quando a última hora chegou ao limite; nulo = a
  /// funcionar.
  final DateTime? publishStoppedSince;
  final DateTime? registerStoppedSince;
  final int publishRefusedLastHour;
  final int registerRefusedLastHour;

  // Tarefa agendada (de 15 em 15 min).
  final DateTime? lastTickAt;
  final DateTime? lastRetentionAt;
  final int taskFailures24h;

  int get confirmed => confirmedWithin + confirmedAbove;
  bool get publishStopped => publishStoppedSince != null;
  bool get registerStopped => registerStoppedSince != null;

  factory PublicOverview.fromRow(Map<String, dynamic> r) => PublicOverview(
    registered: _int(r['registered']) ?? 0,
    published: _int(r['published']) ?? 0,
    offers: _int(r['offers']) ?? 0,
    chosen: _int(r['chosen']) ?? 0,
    confirmedWithin: _int(r['confirmed_within']) ?? 0,
    confirmedAbove: _int(r['confirmed_above']) ?? 0,
    noOffers: _int(r['no_offers']) ?? 0,
    cancelled: _int(r['cancelled']) ?? 0,
    expired: _int(r['expired']) ?? 0,
    limitRead: _int(r['limit_read']) ?? 0,
    limitGlobalPublish: _int(r['limit_global_publish']) ?? 20,
    limitGlobalRegister: _int(r['limit_global_register']) ?? 60,
    medianOfferSeconds: _int(r['median_offer_seconds']),
    officesAdhering: _int(r['offices_adhering']) ?? 0,
    officesEnabled: _int(r['offices_enabled']) ?? 0,
    officesSuspended: _int(r['offices_suspended']) ?? 0,
    officesFlagged: _int(r['offices_flagged']) ?? 0,
    officesReadLimited: _int(r['offices_read_limited']) ?? 0,
    publishLastHour: _int(r['publish_last_hour']) ?? 0,
    publishFuseLimit: _int(r['publish_fuse_limit']) ?? 20,
    registerLastHour: _int(r['register_last_hour']) ?? 0,
    registerFuseLimit: _int(r['register_fuse_limit']) ?? 60,
    publishStoppedSince: _date(r['publish_stopped_since']),
    registerStoppedSince: _date(r['register_stopped_since']),
    publishRefusedLastHour: _int(r['publish_refused_last_hour']) ?? 0,
    registerRefusedLastHour: _int(r['register_refused_last_hour']) ?? 0,
    lastTickAt: _date(r['last_tick_at']),
    lastRetentionAt: _date(r['last_retention_at']),
    taskFailures24h: _int(r['task_failures_24h']) ?? 0,
  );
}

/// Uma linha de `admin_public_request_breakdown`: por tipo e distrito.
class PublicBreakdownRow {
  const PublicBreakdownRow({
    required this.typeCode,
    required this.typeName,
    required this.district,
    required this.districtLabel,
    this.published = 0,
    this.offers = 0,
    this.chosen = 0,
    this.confirmedWithin = 0,
    this.confirmedAbove = 0,
    this.noOffers = 0,
    this.cancelled = 0,
    this.expired = 0,
  });

  final String typeCode;
  final String typeName;
  final String district;
  final String districtLabel;
  final int published;
  final int offers;
  final int chosen;
  final int confirmedWithin;
  final int confirmedAbove;
  final int noOffers;
  final int cancelled;
  final int expired;

  factory PublicBreakdownRow.fromRow(Map<String, dynamic> r) =>
      PublicBreakdownRow(
        typeCode: '${r['type_code'] ?? ''}',
        typeName: '${r['type_name'] ?? r['type_code'] ?? ''}',
        district: '${r['district'] ?? ''}',
        districtLabel: '${r['district_label'] ?? r['district'] ?? ''}',
        published: _int(r['published']) ?? 0,
        offers: _int(r['offers']) ?? 0,
        chosen: _int(r['chosen']) ?? 0,
        confirmedWithin: _int(r['confirmed_within']) ?? 0,
        confirmedAbove: _int(r['confirmed_above']) ?? 0,
        noOffers: _int(r['no_offers']) ?? 0,
        cancelled: _int(r['cancelled']) ?? 0,
        expired: _int(r['expired']) ?? 0,
      );
}

/// Totais do mercado (do `overview`, ou somados das linhas do `breakdown`
/// quando há filtro de tipo ou distrito).
class MarketTotals {
  const MarketTotals({
    this.published = 0,
    this.offers = 0,
    this.chosen = 0,
    this.confirmedWithin = 0,
    this.confirmedAbove = 0,
    this.noOffers = 0,
    this.cancelled = 0,
  });

  final int published;
  final int offers;
  final int chosen;
  final int confirmedWithin;
  final int confirmedAbove;
  final int noOffers;
  final int cancelled;

  int get confirmed => confirmedWithin + confirmedAbove;

  factory MarketTotals.ofOverview(PublicOverview o) => MarketTotals(
    published: o.published,
    offers: o.offers,
    chosen: o.chosen,
    confirmedWithin: o.confirmedWithin,
    confirmedAbove: o.confirmedAbove,
    noOffers: o.noOffers,
    cancelled: o.cancelled,
  );

  factory MarketTotals.ofRows(Iterable<PublicBreakdownRow> rows) {
    var t = const MarketTotals();
    for (final r in rows) {
      t = MarketTotals(
        published: t.published + r.published,
        offers: t.offers + r.offers,
        chosen: t.chosen + r.chosen,
        confirmedWithin: t.confirmedWithin + r.confirmedWithin,
        confirmedAbove: t.confirmedAbove + r.confirmedAbove,
        noOffers: t.noOffers + r.noOffers,
        cancelled: t.cancelled + r.cancelled,
      );
    }
    return t;
  }
}

/// Uma linha de `admin_public_request_offices`: um escritório aderente
/// (ligado, desligado ou suspenso). Só contagens; nunca resumos nem ofertas.
class PublicOfficeRow {
  const PublicOfficeRow({
    required this.officeId,
    required this.name,
    this.district,
    this.districtLabel,
    this.asfNumber,
    this.typeCodes = const [],
    this.districts = const [],
    this.enabled = false,
    this.suspended = false,
    this.suspendedAt,
    this.stateSince,
    this.offers = 0,
    this.chosen = 0,
    this.confirmedWithin = 0,
    this.confirmedAbove = 0,
    this.medianOfferSeconds,
    this.readLimited = 0,
    this.readLimitedLastAt,
    this.pendingOffers = 0,
    this.confirmedAll = 0,
    this.confirmedAboveAll = 0,
    this.aboveMaxPctAll = 0,
    this.flagged = false,
    this.totalCount = 0,
  });

  final String officeId;
  final String name;
  final String? district;
  final String? districtLabel;
  final String? asfNumber;
  final List<String> typeCodes;
  final List<String> districts;
  final bool enabled;
  final bool suspended;
  final DateTime? suspendedAt;

  /// Desde quando está neste estado (ligado, desligado ou suspenso).
  final DateTime? stateSince;
  final int offers;
  final int chosen;
  final int confirmedWithin;
  final int confirmedAbove;
  final int? medianOfferSeconds;

  /// Vezes limitado nas consultas no período.
  final int readLimited;
  final DateTime? readLimitedLastAt;

  /// Ofertas por escolher que passam a "Já não disponível" ao suspender.
  final int pendingOffers;
  final int confirmedAll;
  final int confirmedAboveAll;
  final int aboveMaxPctAll;
  final bool flagged;
  final int totalCount;

  int get confirmed => confirmedWithin + confirmedAbove;

  PublicOfficeRow withSuspension({required bool suspended, DateTime? at}) =>
      PublicOfficeRow(
        officeId: officeId,
        name: name,
        district: district,
        districtLabel: districtLabel,
        asfNumber: asfNumber,
        typeCodes: typeCodes,
        districts: districts,
        enabled: enabled,
        suspended: suspended,
        suspendedAt: suspended ? at : null,
        stateSince: at ?? stateSince,
        offers: offers,
        chosen: chosen,
        confirmedWithin: confirmedWithin,
        confirmedAbove: confirmedAbove,
        medianOfferSeconds: medianOfferSeconds,
        readLimited: readLimited,
        readLimitedLastAt: readLimitedLastAt,
        pendingOffers: pendingOffers,
        confirmedAll: confirmedAll,
        confirmedAboveAll: confirmedAboveAll,
        aboveMaxPctAll: aboveMaxPctAll,
        // Suspenso, a marca "Assinalado" sai (a decisão já foi tomada).
        flagged: suspended ? false : flagged,
        totalCount: totalCount,
      );

  factory PublicOfficeRow.fromRow(Map<String, dynamic> r) => PublicOfficeRow(
    officeId: '${r['office_id']}',
    name: '${r['office_name'] ?? ''}',
    district: r['office_district'] as String?,
    districtLabel: r['office_district_label'] as String?,
    asfNumber: r['asf_number']?.toString(),
    typeCodes: _strings(r['type_codes']),
    districts: _strings(r['districts']),
    enabled: r['enabled'] == true,
    suspended: r['suspended'] == true,
    suspendedAt: _date(r['suspended_at']),
    stateSince: _date(r['state_since']),
    offers: _int(r['offers']) ?? 0,
    chosen: _int(r['chosen']) ?? 0,
    confirmedWithin: _int(r['confirmed_within']) ?? 0,
    confirmedAbove: _int(r['confirmed_above']) ?? 0,
    medianOfferSeconds: _int(r['median_offer_seconds']),
    readLimited: _int(r['read_limited']) ?? 0,
    readLimitedLastAt: _date(r['read_limited_last_at']),
    pendingOffers: _int(r['pending_offers']) ?? 0,
    confirmedAll: _int(r['confirmed_all']) ?? 0,
    confirmedAboveAll: _int(r['confirmed_above_all']) ?? 0,
    aboveMaxPctAll: _int(r['above_max_pct_all']) ?? 0,
    flagged: r['flagged'] == true,
    totalCount: _int(r['total_count']) ?? 0,
  );
}

/// Uma página de escritórios com o total do servidor.
class PublicOfficesPage {
  const PublicOfficesPage({this.items = const [], this.totalCount = 0});

  final List<PublicOfficeRow> items;
  final int totalCount;
}

/// Resposta de suspender e reativar.
class OfficeSuspensionResult {
  const OfficeSuspensionResult({
    required this.officeId,
    required this.suspended,
    this.suspendedAt,
    this.pendingOffers = 0,
    this.replayed = false,
  });

  final String officeId;
  final bool suspended;
  final DateTime? suspendedAt;

  /// Ofertas por escolher afetadas.
  final int pendingOffers;
  final bool replayed;

  factory OfficeSuspensionResult.fromRow(Map<String, dynamic> r) =>
      OfficeSuspensionResult(
        officeId: '${r['office_id']}',
        suspended: r['suspended'] == true,
        suspendedAt: _date(r['suspended_at']),
        pendingOffers: _int(r['pending_offers']) ?? 0,
        replayed: r['replayed'] == true,
      );
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

List<String> _strings(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e != null) '$e',
];
