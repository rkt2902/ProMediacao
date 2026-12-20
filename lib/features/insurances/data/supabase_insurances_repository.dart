import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/account_deletion_http_client.dart';
import '../domain/insurance_models.dart';
import '../domain/insurances_repository.dart';

typedef InsurancesRpcCall =
    Future<Object?> Function(String function, Map<String, dynamic>? params);

/// Implementação sobre as RPC da migração
/// `20261216120000_008_client_insurances.sql` (contrato em
/// `docs/features/008-meus-seguros/04-contract.md`). O código do erro vem em
/// `message` e é traduzido para [InsuranceFailure]; o `message` nunca chega
/// ao utilizador.
class SupabaseInsurancesRepository implements InsurancesRepository {
  SupabaseInsurancesRepository(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<dynamic>(fn, params: params));

  /// Para testes: qualquer função que faça de `rpc`.
  SupabaseInsurancesRepository.withCall(this._rpc);

  final InsurancesRpcCall _rpc;

  @override
  Future<InsuranceOptions> options() => _guard(() async {
    final rows = _rows(await _rpc('get_client_insurance_options', null));
    // Não cliente: 0 linhas.
    if (rows.isEmpty) {
      throw const InsuranceFailure(InsuranceFailureKind.notAuthorized);
    }
    return InsuranceOptions.fromRow(rows.first);
  });

  @override
  Future<List<ClientInsurance>> list() => _guard(() async {
    final rows = _rows(await _rpc('list_my_client_insurances', null));
    return [for (final r in rows) ClientInsurance.fromRow(r)];
  });

  @override
  Future<ClientInsurance> get(String id) => _guardId(() async {
    final rows = _rows(await _rpc('get_my_client_insurance', {'p_id': id}));
    if (rows.isEmpty) {
      throw const InsuranceFailure(InsuranceFailureKind.notFound);
    }
    return ClientInsurance.fromRow(rows.first);
  });

  @override
  Future<InsuranceSaveResult> create({
    required String idempotencyKey,
    required InsuranceInput input,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('create_client_insurance', {
        'p_idempotency_key': idempotencyKey,
        ...input.toParams(),
      }),
    );
    // Sem linha não se sabe o que aconteceu: nunca "guardado".
    if (rows.length != 1) {
      throw const InsuranceFailure(InsuranceFailureKind.unknown);
    }
    return InsuranceSaveResult(
      ClientInsurance.fromRow(rows.single),
      replayed: rows.single['replayed'] == true,
    );
  });

  @override
  Future<InsuranceSaveResult> update(String id, InsuranceInput input) =>
      _guardId(() async {
        final rows = _rows(
          await _rpc('update_client_insurance', {
            'p_id': id,
            ...input.toParams(),
          }),
        );
        if (rows.length != 1) {
          throw const InsuranceFailure(InsuranceFailureKind.unknown);
        }
        return InsuranceSaveResult(
          ClientInsurance.fromRow(rows.single),
          dateChanged: rows.single['date_changed'] == true,
        );
      });

  @override
  Future<InsuranceDeleteResult> delete(String id) => _guardId(() async {
    final rows = _rows(await _rpc('delete_client_insurance', {'p_id': id}));
    if (rows.isEmpty || rows.first['deleted'] != true) {
      throw const InsuranceFailure(InsuranceFailureKind.unknown);
    }
    final n = rows.first['notifications_deleted'];
    return InsuranceDeleteResult(
      id: '${rows.first['insurance_id'] ?? id}',
      notificationsDeleted: n is num ? n.toInt() : 0,
    );
  });

  @override
  Future<List<ClientInsurance>> find({
    required String typeCode,
    String? insurer,
    String? insurerOther,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('find_my_client_insurances', {
        'p_type_code': typeCode,
        'p_insurer': insurer,
        'p_insurer_other': insurerOther,
      }),
    );
    return [for (final r in rows) ClientInsurance.fromRow(r)];
  });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on InsuranceFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Um id que não é uuid (`/cliente/seguros/abc`, link cortado) é igual a
  /// um id de outro cliente (3.4): o servidor responde 22P02 (texto que não
  /// é uuid) e a app mostra "já não existe".
  Future<T> _guardId<T>(Future<T> Function() body) {
    return _guard(() async {
      try {
        return await body();
      } on PostgrestException catch (e) {
        if (e.code == '22P02') {
          throw const InsuranceFailure(InsuranceFailureKind.notFound);
        }
        rethrow;
      }
    });
  }

  /// Classificação das falhas (pública para teste).
  static InsuranceFailure mapError(Object e) {
    if (e is InsuranceFailure) return e;
    if (isAccountDeletionPending(e)) {
      return const InsuranceFailure(InsuranceFailureKind.deletionPending);
    }
    if (e is PostgrestException) {
      return switch (e.message) {
        'not_found' => const InsuranceFailure(InsuranceFailureKind.notFound),
        'invalid_input' => InsuranceFailure(
          InsuranceFailureKind.invalidInput,
          field: InsuranceField.parse(e.details),
        ),
        'idempotency_key_reused' => const InsuranceFailure(
          InsuranceFailureKind.keyReused,
        ),
        'insurance_limit' => InsuranceFailure(
          InsuranceFailureKind.limit,
          limit: int.tryParse('${e.details ?? ''}'),
        ),
        'account_deletion_pending' => const InsuranceFailure(
          InsuranceFailureKind.deletionPending,
        ),
        'not_authorized' => const InsuranceFailure(
          InsuranceFailureKind.notAuthorized,
        ),
        _ =>
          e.code == '42501'
              ? const InsuranceFailure(InsuranceFailureKind.notAuthorized)
              : const InsuranceFailure(InsuranceFailureKind.unknown),
      };
    }
    if (e is AuthRetryableFetchException) {
      return const InsuranceFailure(InsuranceFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const InsuranceFailure(InsuranceFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const InsuranceFailure(InsuranceFailureKind.network);
  }
}

List<Map<String, dynamic>> _rows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];
