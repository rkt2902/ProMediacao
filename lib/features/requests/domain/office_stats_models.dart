/// Modelos da 006c do lado do mediador: números do escritório, suspensão e
/// "Bloquear cliente" pela ficha. Só contagens; nunca nada de clientes.
library;

/// Período dos números (`p_period`). Dias de Lisboa; o servidor devolve o
/// intervalo.
enum StatsPeriod {
  days7('7d', 'Últimos 7 dias'),
  days30('30d', 'Últimos 30 dias'),
  all('all', 'Desde o início');

  const StatsPeriod(this.code, this.label);

  final String code;
  final String label;
}

/// `get_office_public_stats`: a linha do escritório de quem chama.
class OfficeStats {
  const OfficeStats({
    required this.period,
    required this.offers,
    required this.chosen,
    required this.confirmed,
    required this.confirmedAbove,
    required this.offersAll,
    this.since,
    this.until,
    this.medianOfferSeconds,
    this.timedOffers = 0,
  });

  final StatsPeriod period;

  /// Início do período (nulo em "Desde o início").
  final DateTime? since;
  final DateTime? until;
  final int offers;
  final int chosen;
  final int confirmed;
  final int confirmedAbove;

  /// Mediana "resumo aberto até oferta enviada", em segundos. Nula sem dados.
  final int? medianOfferSeconds;
  final int timedOffers;

  /// Ofertas desde o início: 0 = nunca deu ofertas (a frase, não os zeros).
  final int offersAll;

  bool get neverOffered => offersAll == 0;

  /// "São só {n} ofertas": menos de 5 no período (decisão 3 A).
  bool get fewData => !neverOffered && offers < fewThreshold;

  static const fewThreshold = 5;

  factory OfficeStats.fromRow(Map<String, dynamic> row, StatsPeriod asked) {
    final offers = _int(row['offers']) ?? 0;
    return OfficeStats(
      period: asked,
      since: _day(row['since']),
      until: _day(row['until']),
      offers: offers,
      chosen: _int(row['chosen']) ?? 0,
      confirmed: _int(row['confirmed']) ?? 0,
      confirmedAbove: _int(row['confirmed_above']) ?? 0,
      medianOfferSeconds: _int(row['median_offer_seconds']),
      timedOffers: _int(row['timed_offers']) ?? 0,
      offersAll: _int(row['offers_all']) ?? offers,
    );
  }
}

/// `get_office_public_suspension`: estado de suspensão do escritório.
class OfficeSuspension {
  const OfficeSuspension({this.suspended = false, this.suspendedAt});

  final bool suspended;
  final DateTime? suspendedAt;

  factory OfficeSuspension.fromRow(Map<String, dynamic> row) =>
      OfficeSuspension(
        suspended: row['suspended'] == true,
        suspendedAt: _date(row['suspended_at']),
      );
}

/// Bloqueio pela ficha (`get_client_block`, `block_client`,
/// `unblock_client`). Mostra só o feito pela ficha, nunca o do resumo.
class ClientBlock {
  const ClientBlock({
    required this.clientId,
    required this.blocked,
    this.at,
    this.replayed = false,
  });

  final String clientId;
  final bool blocked;

  /// Quando foi bloqueado (nulo se não está bloqueado).
  final DateTime? at;
  final bool replayed;

  factory ClientBlock.fromRow(Map<String, dynamic> row) => ClientBlock(
    clientId: row['client_id'] is String ? row['client_id'] as String : '',
    blocked: row['blocked'] == true,
    at: _date(row['blocked_at']),
    replayed: row['replayed'] == true,
  );
}

/// Duração para a faixa: "18" + "min", "2" + "h 05 min", "3" + "dias"
/// (acima de 48 h). Nula: "—".
({String value, String unit})? formatMedian(int? seconds) {
  if (seconds == null) return null;
  final minutes = (seconds / 60).round();
  if (minutes < 60) {
    return (value: '${minutes < 1 ? 1 : minutes}', unit: 'min');
  }
  final hours = minutes ~/ 60;
  if (hours >= 48) return (value: '${hours ~/ 24}', unit: 'dias');
  final rest = minutes % 60;
  return (
    value: '$hours',
    unit: rest == 0 ? 'h' : 'h ${rest.toString().padLeft(2, '0')} min',
  );
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

/// Dia sem hora (`date` do Postgres, "2026-12-10").
DateTime? _day(Object? v) {
  final d = _date(v);
  return d == null ? null : DateTime(d.year, d.month, d.day);
}

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
