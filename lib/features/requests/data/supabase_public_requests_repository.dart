import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'supabase_client_requests_repository.dart' show RpcCall;

/// Implementação sobre as RPC da migração 006a (contrato no topo de
/// `supabase/migrations/20261204120000_006a_public_requests.sql`), para o
/// cliente e para o mediador. Tudo pelo `rpc()` normal (POST): as leituras
/// do mediador registam a leitura para o limite por hora, por isso nunca
/// `get: true`.
///
/// Os erros chegam com um código estável em `message`; são traduzidos para
/// [PublicRequestFailure] e a `message` nunca chega à UI.
class SupabasePublicRequestsRepository
    implements PublicRequestsRepository, OfficePublicRequestsRepository {
  SupabasePublicRequestsRepository(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<dynamic>(fn, params: params));

  /// Para testes: qualquer função que faça de `rpc`.
  SupabasePublicRequestsRepository.withRpc(this._rpc);

  final RpcCall _rpc;

  // ---- Catálogo -------------------------------------------------------------

  @override
  Future<List<PublicRequestType>> catalog() => _guard(() async {
    final rows = _rows(await _rpc('get_public_request_catalog', null));
    return [for (final r in rows) PublicRequestType.fromRow(r)];
  });

  @override
  Future<List<PublicDistrict>> districts() => _guard(() async {
    final rows = _rows(await _rpc('public_request_districts', null));
    return [for (final r in rows) PublicDistrict.fromRow(r)];
  });

  @override
  Future<List<PublicRequestText>> texts() => _guard(() async {
    final rows = _rows(await _rpc('get_public_request_texts', null));
    return [
      for (final r in rows)
        if (PublicRequestText.fromRow(r) case final t?) t,
    ];
  });

  // ---- Cliente --------------------------------------------------------------

  @override
  Future<List<PublicSummaryLine>> preview({
    required String typeCode,
    required Map<String, String> answers,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('preview_public_request', {
        'p_type_code': typeCode,
        'p_answers': answers,
      }),
    );
    // Sem linhas não há resumo para mostrar: nunca uma folha vazia.
    if (rows.isEmpty) {
      throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
    }
    rows.sort(
      (a, b) =>
          (_int(a['field_position']) ?? 0).compareTo(
            _int(b['field_position']) ?? 0,
          ),
    );
    return [for (final r in rows) PublicSummaryLine.fromPreviewRow(r)];
  });

  @override
  Future<PublishPublicRequestOutcome> publish({
    required String idempotencyKey,
    required String typeCode,
    required Map<String, String> answers,
    required String consentVersion,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('publish_public_request', {
        'p_idempotency_key': idempotencyKey,
        'p_type_code': typeCode,
        'p_answers': answers,
        'p_consent_version': consentVersion,
      }),
    );
    return parsePublishRows(rows);
  });

  /// Linhas de `publish_public_request` (pública para teste). Sem linhas ou
  /// com um `outcome` desconhecido: não se sabe o que aconteceu, falha
  /// genérica (nunca "Pedido publicado").
  static PublishPublicRequestOutcome parsePublishRows(
    List<Map<String, dynamic>> rows,
  ) {
    if (rows.length != 1) {
      throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
    }
    final r = rows.single;
    switch (r['outcome']) {
      case 'created':
        final id = r['public_request_id'];
        final published = _date(r['published_at']);
        final until = _date(r['open_until']);
        if (id is! String || published == null || until == null) break;
        return PublicRequestPublished(
          publicRequestId: id,
          ref: r['ref'] is String ? r['ref'] as String : '',
          status: PublicRequestStatus.parse(r['status']),
          publishedAt: published,
          openUntil: until,
          replayed: r['replayed'] == true,
        );
      case 'type_limit':
        return PublicRequestLimited(
          PublicRequestLimit.type,
          retryAt: _date(r['retry_at']),
        );
      case 'monthly_limit':
        return PublicRequestLimited(
          PublicRequestLimit.monthly,
          retryAt: _date(r['retry_at']),
        );
      case 'global_limit':
        return PublicRequestLimited(
          PublicRequestLimit.global,
          retryAt: _date(r['retry_at']),
        );
    }
    throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
  }

  @override
  Future<CancelledPublicRequest> cancel(String publicRequestId) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('cancel_public_request', {
            'p_public_request_id': publicRequestId,
          }),
        );
        if (rows.isEmpty) {
          throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
        }
        return CancelledPublicRequest.fromRow(rows.first);
      });

  @override
  Future<MyPublicRequestsPage> mine({int limit = 25, int offset = 0}) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('list_my_public_requests', {
            'p_limit': limit,
            'p_offset': offset,
          }),
        );
        if (rows.isEmpty) return const MyPublicRequestsPage();
        return MyPublicRequestsPage(
          items: [for (final r in rows) MyPublicRequest.fromRow(r)],
          totalCount: _int(rows.first['total_count']) ?? rows.length,
          ongoingCount: _int(rows.first['ongoing_count']) ?? 0,
        );
      });

  @override
  Future<MyPublicRequestDetail?> mineById(String publicRequestId) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('get_my_public_request', {
            'p_public_request_id': publicRequestId,
          }),
        );
        return rows.isEmpty ? null : MyPublicRequestDetail.fromRow(rows.first);
      });

  @override
  Future<List<PublicRequestQuota>> quota() => _guard(() async {
    final rows = _rows(await _rpc('public_request_quota', null));
    return [for (final r in rows) PublicRequestQuota.fromRow(r)];
  });

  // ---- Mediador -------------------------------------------------------------

  @override
  Future<OfficePublicSettings?> settings() => _guard(() async {
    final rows = _rows(await _rpc('get_office_public_settings', null));
    return rows.isEmpty ? null : OfficePublicSettings.fromRow(rows.first);
  });

  @override
  Future<OfficePublicSettings> saveSettings({
    required String officeDistrict,
    required String asfNumber,
    required List<String> typeCodes,
    required List<String> districts,
    String? termsVersion,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('save_office_public_settings', {
        'p_office_district': officeDistrict,
        'p_asf_number': asfNumber,
        'p_type_codes': typeCodes,
        'p_districts': districts,
        'p_terms_version': termsVersion,
      }),
    );
    return _settingsRow(rows);
  });

  @override
  Future<OfficePublicSettings> disable() => _guard(() async {
    final rows = _rows(await _rpc('disable_office_public_requests', null));
    return _settingsRow(rows);
  });

  @override
  Future<int> openCount() => _guard(() async {
    final v = await _rpc('office_public_request_count', null);
    return _int(v is List && v.isNotEmpty ? v.first : v) ?? 0;
  });

  @override
  Future<MediatorPublicRequestsOutcome> list({
    String? typeCode,
    String? district,
    int limit = 25,
    int offset = 0,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('list_public_requests', {
        'p_type_code': typeCode,
        'p_district': district,
        'p_limit': limit,
        'p_offset': offset,
      }),
    );
    if (rows.isEmpty) return const MediatorPublicRequestsPage();
    if (rows.first['outcome'] == 'read_limit') {
      return MediatorPublicReadLimited(retryAt: _date(rows.first['retry_at']));
    }
    if (rows.any((r) => r['outcome'] != 'ok')) {
      throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
    }
    return MediatorPublicRequestsPage(
      items: [for (final r in rows) MediatorPublicRequest.fromRow(r)],
      totalCount: _int(rows.first['total_count']) ?? rows.length,
    );
  });

  @override
  Future<MediatorPublicSummaryOutcome> summary(String publicRequestId) =>
      _guard(() async {
        final rows = _rows(
          await _rpc('get_public_request_summary', {
            'p_public_request_id': publicRequestId,
          }),
        );
        if (rows.isEmpty) return const MediatorPublicSummaryUnavailable();
        final r = rows.first;
        switch (r['outcome']) {
          case 'read_limit':
            return MediatorPublicSummaryReadLimited(
              retryAt: _date(r['retry_at']),
            );
          case 'ok':
            return MediatorPublicSummaryFound(MediatorPublicRequest.fromRow(r));
        }
        throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
      });

  // ---- Auxiliares -----------------------------------------------------------

  static OfficePublicSettings _settingsRow(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty) {
      throw const PublicRequestFailure(PublicRequestFailureKind.unknown);
    }
    return OfficePublicSettings.fromRow(rows.first);
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on PublicRequestFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas (pública para teste). Decide pelo código
  /// estável em `message`; `details` traz o contexto quando indicado.
  static PublicRequestFailure mapError(Object e) {
    if (e is PublicRequestFailure) return e;
    if (e is PostgrestException) {
      final detail = e.details is String && (e.details! as String).isNotEmpty
          ? e.details! as String
          : null;
      final kind = switch (e.message) {
        'not_authorized' => PublicRequestFailureKind.notAuthorized,
        'invalid_type' => PublicRequestFailureKind.invalidType,
        'missing_answers' => PublicRequestFailureKind.missingAnswers,
        'invalid_answer' => PublicRequestFailureKind.invalidAnswer,
        'email_not_confirmed' => PublicRequestFailureKind.emailNotConfirmed,
        'invalid_input' => PublicRequestFailureKind.invalidInput,
        'consent_outdated' => PublicRequestFailureKind.consentOutdated,
        'idempotency_key_reused' =>
          PublicRequestFailureKind.idempotencyKeyReused,
        'not_found' => PublicRequestFailureKind.notFound,
        'request_closed' => PublicRequestFailureKind.requestClosed,
        'office_suspended' => PublicRequestFailureKind.officeSuspended,
        'invalid_asf_number' => PublicRequestFailureKind.invalidAsfNumber,
        'terms_outdated' => PublicRequestFailureKind.termsOutdated,
        // Permissão recusada sem código nosso (ex.: sessão de outro papel).
        _ =>
          e.code == '42501'
              ? PublicRequestFailureKind.notAuthorized
              : PublicRequestFailureKind.unknown,
      };
      return PublicRequestFailure(
        kind,
        detail: kind == PublicRequestFailureKind.unknown ? null : detail,
      );
    }
    if (e is AuthRetryableFetchException) {
      return const PublicRequestFailure(PublicRequestFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const PublicRequestFailure(PublicRequestFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const PublicRequestFailure(PublicRequestFailureKind.network);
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
