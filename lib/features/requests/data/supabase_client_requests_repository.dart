import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';

/// Chamada a uma RPC (trocada nos testes).
typedef RpcCall =
    Future<Object?> Function(String function, Map<String, dynamic>? params);

/// Implementação sobre as RPC da migração 005a (contrato no topo de
/// `supabase/migrations/20261203120000_005a_client_requests.sql`). Os erros
/// chegam com um código estável em `message`; são traduzidos para
/// [ClientRequestFailure] e a `message` nunca chega à UI.
class SupabaseClientRequestsRepository implements ClientRequestsRepository {
  SupabaseClientRequestsRepository(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<dynamic>(fn, params: params));

  /// Para testes: qualquer função que faça de `rpc`.
  SupabaseClientRequestsRepository.withRpc(this._rpc);

  final RpcCall _rpc;

  /// Máximo de ids por chamada a `get_my_request_batches`.
  static const maxBatchLookup = 200;

  @override
  Future<List<RequestableOffice>> offices() => _guard(() async {
    final rows = _rows(await _rpc('client_request_offices', null));
    return [for (final r in rows) RequestableOffice.fromRow(r)];
  });

  @override
  Future<ClientRequestQuota> quota() => _guard(() async {
    final rows = _rows(await _rpc('client_request_quota', null));
    return rows.isEmpty
        ? const ClientRequestQuota()
        : ClientRequestQuota.fromRow(rows.first);
  });

  @override
  Future<CreateClientRequestsOutcome> create({
    required String idempotencyKey,
    required List<String> officeIds,
    required List<String> typeCodes,
    String? note,
  }) => _guard(() async {
    final text = note?.trim();
    final rows = _rows(
      await _rpc('create_client_requests', {
        'p_idempotency_key': idempotencyKey,
        'p_office_ids': officeIds,
        'p_type_codes': typeCodes,
        'p_note': text == null || text.isEmpty ? null : text,
      }),
    );
    return parseCreateRows(rows);
  });

  /// Linhas de `create_client_requests` (pública para teste). Sem linhas ou
  /// com um `outcome` desconhecido: não se sabe o que aconteceu, falha
  /// genérica (nunca "Pedido feito").
  static CreateClientRequestsOutcome parseCreateRows(
    List<Map<String, dynamic>> rows,
  ) {
    if (rows.isEmpty) {
      throw const ClientRequestFailure(ClientRequestFailureKind.unknown);
    }
    final first = rows.first;
    switch (first['outcome']) {
      case 'daily_limit':
        return ClientRequestsLimited(
          ClientRequestLimit.daily,
          retryAt: _date(first['retry_at']),
        );
      case 'open_limit':
        return ClientRequestsLimited(ClientRequestLimit.open);
      case 'created':
        if (rows.any((r) => r['outcome'] != 'created')) break;
        final created = [for (final r in rows) ClientCreatedRequest.fromRow(r)];
        if ({for (final c in created) c.batchId}.length != 1) break;
        return ClientRequestsCreated(
          List.unmodifiable(created),
          replayed: rows.any((r) => r['replayed'] == true),
        );
    }
    throw const ClientRequestFailure(ClientRequestFailureKind.unknown);
  }

  @override
  Future<List<ClientRequestBatchRow>> batch(
    String batchId, {
    String? typeCode,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('get_client_request_batch', {
        'p_batch_id': batchId,
        'p_type_code': typeCode,
      }),
    );
    return [for (final r in rows) ClientRequestBatchRow.fromRow(r)];
  });

  @override
  Future<Map<String, MyRequestBatchLink>> myRequestBatches(
    List<String> requestIds,
  ) => _guard(() async {
    final ids = requestIds.toSet().toList();
    final out = <String, MyRequestBatchLink>{};
    for (var i = 0; i < ids.length; i += maxBatchLookup) {
      final end = i + maxBatchLookup < ids.length
          ? i + maxBatchLookup
          : ids.length;
      final rows = _rows(
        await _rpc('get_my_request_batches', {
          'p_request_ids': ids.sublist(i, end),
        }),
      );
      for (final r in rows) {
        final link = MyRequestBatchLink.fromRow(r);
        out[link.requestId] = link;
      }
    }
    return out;
  });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ClientRequestFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas (pública para teste). Decide pelo código
  /// estável em `message`; `details` traz o contexto quando indicado.
  static ClientRequestFailure mapError(Object e) {
    if (e is ClientRequestFailure) return e;
    if (e is PostgrestException) {
      final detail = e.details is String && (e.details! as String).isNotEmpty
          ? e.details! as String
          : null;
      final kind = switch (e.message) {
        'not_authorized' => ClientRequestFailureKind.notAuthorized,
        'email_not_confirmed' => ClientRequestFailureKind.emailNotConfirmed,
        'invalid_input' => ClientRequestFailureKind.invalidInput,
        'note_too_long' => ClientRequestFailureKind.noteTooLong,
        'office_not_available' => ClientRequestFailureKind.officeNotAvailable,
        'office_not_accepting' => ClientRequestFailureKind.officeNotAccepting,
        'idempotency_key_reused' =>
          ClientRequestFailureKind.idempotencyKeyReused,
        // Permissão recusada sem código nosso (ex.: sessão de outro papel).
        _ =>
          e.code == '42501'
              ? ClientRequestFailureKind.notAuthorized
              : ClientRequestFailureKind.unknown,
      };
      return ClientRequestFailure(
        kind,
        detail: kind == ClientRequestFailureKind.unknown ? null : detail,
      );
    }
    if (e is AuthRetryableFetchException) {
      return const ClientRequestFailure(ClientRequestFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const ClientRequestFailure(ClientRequestFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const ClientRequestFailure(ClientRequestFailureKind.network);
  }
}

List<Map<String, dynamic>> _rows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
