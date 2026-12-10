import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/offer_models.dart';
import '../domain/office_stats_models.dart';
import '../domain/offers_repository.dart';
import 'supabase_client_requests_repository.dart' show RpcCall;

/// Implementação sobre as RPC da migração 006b (contrato no topo de
/// `supabase/migrations/20261206120000_006b_offers.sql`), para o cliente e
/// para o mediador. Tudo pelo `rpc()` normal (POST).
///
/// Os erros chegam com um código estável em `message`; são traduzidos para
/// [OfferFailure] e a `message` nunca chega à UI.
class SupabaseOffersRepository
    implements ClientOffersRepository, OfficeOffersRepository {
  SupabaseOffersRepository(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<dynamic>(fn, params: params));

  /// Para testes: qualquer função que faça de `rpc`.
  SupabaseOffersRepository.withRpc(this._rpc);

  final RpcCall _rpc;

  /// Máximo de ids por chamada (`my_office_offer_ids`,
  /// `get_request_refusals`).
  static const maxIds = 200;

  // ---- Cliente --------------------------------------------------------------

  @override
  Future<List<ClientOffer>> offers(String publicRequestId) => _guard(() async {
    final rows = _rows(
      await _rpc('list_my_public_request_offers', {
        'p_public_request_id': publicRequestId,
      }),
    );
    final list = [for (final r in rows) ClientOffer.fromRow(r)]
      ..sort((a, b) => a.position.compareTo(b.position));
    return list;
  });

  @override
  Future<OfferChoice> choose({
    required String idempotencyKey,
    required String offerId,
    required String consentVersion,
    PreviousAccessDecision? previousAccess,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('choose_public_request_offer', {
        'p_idempotency_key': idempotencyKey,
        'p_offer_id': offerId,
        'p_consent_version': consentVersion,
        'p_previous_access': previousAccess?.code,
      }),
    );
    // Sem linha não se sabe o que aconteceu: nunca "Pedido feito".
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return OfferChoice.fromRow(rows.single);
  });

  @override
  Future<RequestPublicContext?> requestContext(String requestId) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('get_request_public_context', {'p_request_id': requestId}),
        );
        return rows.isEmpty ? null : RequestPublicContext.fromRow(rows.first);
      });

  @override
  Future<Map<String, DateTime?>> refusals(List<String> requestIds) =>
      _guard(() async {
        final out = <String, DateTime?>{};
        for (final chunk in _chunks(requestIds)) {
          final rows = _rows(
            await _rpc('get_request_refusals', {'p_request_ids': chunk}),
          );
          for (final r in rows) {
            final id = r['request_id'];
            if (id is String) out[id] = _date(r['refused_at']);
          }
        }
        return out;
      });

  // ---- Mediador -------------------------------------------------------------

  @override
  Future<List<OfferCatalogType>> offerCatalog() => _guard(() async {
    final rows = _rows(await _rpc('get_offer_catalog', null));
    return [for (final r in rows) OfferCatalogType.fromRow(r)];
  });

  @override
  Future<OfficeOfferSaved> createOffer({
    required String idempotencyKey,
    required String publicRequestId,
    required OfferInput input,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('create_public_request_offer', {
        'p_idempotency_key': idempotencyKey,
        'p_public_request_id': publicRequestId,
        ..._offerParams(input),
      }),
    );
    return _saved(rows);
  });

  @override
  Future<OfficeOfferSaved> updateOffer({
    required String idempotencyKey,
    required String offerId,
    required OfferInput input,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('update_public_request_offer', {
        'p_idempotency_key': idempotencyKey,
        'p_offer_id': offerId,
        ..._offerParams(input),
      }),
    );
    return _saved(rows);
  });

  static Map<String, dynamic> _offerParams(OfferInput i) => {
    'p_insurer': i.insurer,
    'p_insurer_other': i.insurer == OfferCatalogType.otherInsurer
        ? i.insurerOther
        : null,
    'p_premium_min': i.premiumMin.apiValue,
    'p_premium_max': i.premiumMax.apiValue,
    'p_coverages': i.coverages,
    'p_deductible': i.deductible,
    'p_valid_days': i.validDays,
    'p_note': i.note,
  };

  static OfficeOfferSaved _saved(List<Map<String, dynamic>> rows) {
    // Sem linha: nunca "Oferta enviada".
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    final r = rows.single;
    return OfficeOfferSaved(
      OfficeOffer.fromRow(r),
      replayed: r['replayed'] == true,
    );
  }

  @override
  Future<OfficeOffer?> myOffer(String publicRequestId) => _guard(() async {
    final rows = _rows(
      await _rpc('get_my_office_offer', {
        'p_public_request_id': publicRequestId,
      }),
    );
    return rows.isEmpty ? null : OfficeOffer.fromRow(rows.first);
  });

  @override
  Future<MyOfficeOffersPage> myOffers({int limit = 25, int offset = 0}) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('list_my_office_offers', {
            'p_limit': limit,
            'p_offset': offset,
          }),
        );
        if (rows.isEmpty) return const MyOfficeOffersPage();
        return MyOfficeOffersPage(
          items: [for (final r in rows) OfficeOffer.fromRow(r)],
          totalCount: _int(rows.first['total_count']) ?? rows.length,
        );
      });

  @override
  Future<Map<String, String>> myOfferIds(List<String> publicRequestIds) =>
      _guard(() async {
        final out = <String, String>{};
        for (final chunk in _chunks(publicRequestIds)) {
          final rows = _rows(
            await _rpc('my_office_offer_ids', {'p_public_request_ids': chunk}),
          );
          for (final r in rows) {
            final pr = r['public_request_id'];
            final offer = r['offer_id'];
            if (pr is String && offer is String) out[pr] = offer;
          }
        }
        return out;
      });

  @override
  Future<PremiumConfirmation> confirmPremium({
    required String requestId,
    required EuroAmount premium,
    String? reason,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('confirm_public_request_premium', {
        'p_request_id': requestId,
        'p_premium': premium.apiValue,
        'p_reason': reason,
      }),
    );
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return PremiumConfirmation(
      RequestPublicContext.fromRow(rows.single),
      replayed: rows.single['replayed'] == true,
    );
  });

  @override
  Future<RequestRefusal> refuse(String requestId) => _guard(() async {
    final rows = _rows(
      await _rpc('refuse_client_request', {'p_request_id': requestId}),
    );
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return RequestRefusal.fromRow(rows.single);
  });

  @override
  Future<PublicRequestBlock> block(String publicRequestId) => _guard(() async {
    final rows = _rows(
      await _rpc('block_public_request_client', {
        'p_public_request_id': publicRequestId,
      }),
    );
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return PublicRequestBlock.fromRow(rows.single);
  });

  @override
  Future<List<PublicRequestBlock>> blocks() => _guard(() async {
    final rows = _rows(await _rpc('list_public_request_blocks', null));
    return [for (final r in rows) PublicRequestBlock.fromRow(r)];
  });

  @override
  Future<PublicRequestUnblock> unblock(String blockId) => _guard(() async {
    final rows = _rows(
      await _rpc('unblock_public_request_client', {'p_block_id': blockId}),
    );
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return PublicRequestUnblock.fromRow(rows.single);
  });

  // ---- 006c: números, suspensão e bloqueio pela ficha ----------------------

  @override
  Future<OfficeStats?> officeStats(StatsPeriod period) => _guard(() async {
    final rows = _rows(
      await _rpc('get_office_public_stats', {'p_period': period.code}),
    );
    return rows.isEmpty ? null : OfficeStats.fromRow(rows.first, period);
  });

  @override
  Future<OfficeSuspension> officeSuspension() => _guard(() async {
    final rows = _rows(await _rpc('get_office_public_suspension', null));
    return rows.isEmpty
        ? const OfficeSuspension()
        : OfficeSuspension.fromRow(rows.first);
  });

  @override
  Future<ClientBlock?> clientBlock(String clientId) => _guard(() async {
    final rows = _rows(
      await _rpc('get_client_block', {'p_client_id': clientId}),
    );
    return rows.isEmpty ? null : ClientBlock.fromRow(rows.first);
  });

  @override
  Future<ClientBlock> blockClient(String clientId) => _guard(() async {
    final rows = _rows(await _rpc('block_client', {'p_client_id': clientId}));
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    return ClientBlock.fromRow(rows.single);
  });

  @override
  Future<ClientBlock> unblockClient(String clientId) => _guard(() async {
    final rows = _rows(await _rpc('unblock_client', {'p_client_id': clientId}));
    if (rows.length != 1) throw const OfferFailure(OfferFailureKind.unknown);
    final r = ClientBlock.fromRow(rows.single);
    return ClientBlock(
      clientId: r.clientId.isEmpty ? clientId : r.clientId,
      blocked: false,
      replayed: r.replayed,
    );
  });

  // ---- Auxiliares -----------------------------------------------------------

  static Iterable<List<String>> _chunks(List<String> ids) sync* {
    final unique = ids.toSet().toList();
    for (var i = 0; i < unique.length; i += maxIds) {
      yield unique.sublist(
        i,
        i + maxIds > unique.length ? unique.length : i + maxIds,
      );
    }
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on OfferFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas (pública para teste). Decide pelo código
  /// estável em `message`; `details` traz o contexto quando indicado.
  static OfferFailure mapError(Object e) {
    if (e is OfferFailure) return e;
    if (e is PostgrestException) {
      final detail = e.details is String && (e.details! as String).isNotEmpty
          ? e.details! as String
          : null;
      final kind = switch (e.message) {
        'not_authorized' => OfferFailureKind.notAuthorized,
        'email_not_confirmed' => OfferFailureKind.emailNotConfirmed,
        'invalid_input' => OfferFailureKind.invalidInput,
        'invalid_premium' => OfferFailureKind.invalidPremium,
        'note_too_long' => OfferFailureKind.noteTooLong,
        'note_has_contact' => OfferFailureKind.noteHasContact,
        'offers_closed' => OfferFailureKind.offersClosed,
        'idempotency_key_reused' => OfferFailureKind.idempotencyKeyReused,
        'offer_not_found' => OfferFailureKind.offerNotFound,
        'offer_already_edited' => OfferFailureKind.offerAlreadyEdited,
        'consent_outdated' => OfferFailureKind.consentOutdated,
        'offer_not_available' => OfferFailureKind.offerNotAvailable,
        'choice_pending' => OfferFailureKind.choicePending,
        'choice_confirmed' => OfferFailureKind.choiceConfirmed,
        'previous_access_required' => OfferFailureKind.previousAccessRequired,
        'request_not_found' => OfferFailureKind.requestNotFound,
        'reason_required' => OfferFailureKind.reasonRequired,
        'choice_superseded' => OfferFailureKind.choiceSuperseded,
        'request_refused' => OfferFailureKind.requestRefused,
        'already_confirmed' => OfferFailureKind.alreadyConfirmed,
        'request_closed' => OfferFailureKind.requestClosed,
        'premium_confirmed' => OfferFailureKind.premiumConfirmed,
        'block_not_found' => OfferFailureKind.blockNotFound,
        'client_not_found' => OfferFailureKind.clientNotFound,
        // Permissão recusada sem código nosso (ex.: sessão de outro papel).
        _ =>
          e.code == '42501'
              ? OfferFailureKind.notAuthorized
              : OfferFailureKind.unknown,
      };
      return OfferFailure(
        kind,
        detail: kind == OfferFailureKind.unknown ? null : detail,
      );
    }
    if (e is AuthRetryableFetchException) {
      return const OfferFailure(OfferFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const OfferFailure(OfferFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const OfferFailure(OfferFailureKind.network);
  }
}

List<Map<String, dynamic>> _rows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
