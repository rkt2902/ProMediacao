import 'package:supabase_flutter/supabase_flutter.dart';

import '../../auth/data/account_deletion_http_client.dart';
import '../domain/account_deletion_models.dart';
import '../domain/account_deletion_repository.dart';

typedef DeletionRpcCall =
    Future<Object?> Function(String function, Map<String, dynamic>? params);

/// Corpo da resposta da função (lança `FunctionException` fora de 2xx).
typedef DeletionFunctionCall =
    Future<Object?> Function(Map<String, dynamic> body);

/// Implementação sobre as RPC da migração 007a e a função `account-deletion`
/// (contratos no topo de `20261207120000_007a_account_deletion.sql` e de
/// `supabase/functions/account-deletion/index.ts`). Os códigos de erro vêm
/// em `message` (RPC) ou em `error.code` (função) e são traduzidos para
/// [AccountDeletionFailure].
class SupabaseAccountDeletionRepository implements AccountDeletionRepository {
  SupabaseAccountDeletionRepository(SupabaseClient client)
    : _rpc = ((fn, params) => client.rpc<dynamic>(fn, params: params)),
      _fn = ((body) async =>
          (await client.functions.invoke(function, body: body)).data);

  /// Para testes: qualquer função que faça de `rpc` e de `invoke`.
  SupabaseAccountDeletionRepository.withCalls(this._rpc, this._fn);

  static const function = 'account-deletion';

  final DeletionRpcCall _rpc;
  final DeletionFunctionCall _fn;

  @override
  Future<DeletionPreview> preview() => _guard(() async {
    final rows = _rows(await _rpc('get_account_deletion_preview', null));
    if (rows.isEmpty) {
      throw const AccountDeletionFailure(AccountDeletionFailureKind.unknown);
    }
    return DeletionPreview.fromRow(rows.first);
  });

  @override
  Future<DeletionRequestResult> request({
    required String idempotencyKey,
    required String confirmation,
    required String consequencesVersion,
  }) => _guard(() async {
    final rows = _rows(
      await _rpc('request_account_deletion', {
        'p_idempotency_key': idempotencyKey,
        'p_confirmation': confirmation,
        'p_consequences_version': consequencesVersion,
      }),
    );
    // Sem linha não se sabe o que aconteceu: nunca "Apagamento pedido."
    if (rows.length != 1) {
      throw const AccountDeletionFailure(AccountDeletionFailureKind.unknown);
    }
    return DeletionRequestResult.fromRow(rows.single);
  });

  @override
  Future<AccountDeletion?> mine() => _guard(() async {
    final rows = _rows(await _rpc('get_my_account_deletion', null));
    for (final r in rows) {
      if (r['status'] == 'pendente') return AccountDeletion.fromRow(r);
    }
    return null;
  });

  @override
  Future<DeletionCancelResult> cancel() => _guard(() async {
    final rows = _rows(await _rpc('cancel_account_deletion', null));
    if (rows.isEmpty) {
      throw const AccountDeletionFailure(AccountDeletionFailureKind.unknown);
    }
    return DeletionCancelResult.fromRow(rows.first);
  });

  @override
  Future<ReauthReceipt> sendReauthLink() => _guard(() async {
    final data = await _fn({'action': 'reauth'});
    if (data is! Map || data['ok'] != true) {
      throw const AccountDeletionFailure(AccountDeletionFailureKind.sendFailed);
    }
    return ReauthReceipt(
      nextAllowedAt: DateTime.tryParse('${data['next_allowed_at']}'),
    );
  });

  @override
  Future<LinkCancelResult> cancelByLink(String token) => _guard(() async {
    final data = await _fn({'action': 'cancel_by_link', 'token': token});
    if (data is Map && data['ok'] == true && data['outcome'] == 'cancelled') {
      final email = data['email'];
      return LinkCancelResult(
        LinkCancelOutcome.cancelled,
        email: email is String && email.isNotEmpty ? email : null,
      );
    }
    // Nunca diz porquê (caducado, usado, de outra conta).
    return const LinkCancelResult(LinkCancelOutcome.invalid);
  });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on AccountDeletionFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas (pública para teste).
  static AccountDeletionFailure mapError(Object e) {
    if (e is AccountDeletionFailure) return e;
    if (isAccountDeletionPending(e)) {
      return const AccountDeletionFailure(
        AccountDeletionFailureKind.deletionPending,
      );
    }
    if (e is PostgrestException) {
      final kind = switch (e.message) {
        'not_authorized' => AccountDeletionFailureKind.notAuthorized,
        'invalid_input' => AccountDeletionFailureKind.invalidInput,
        'invalid_confirmation' =>
          AccountDeletionFailureKind.invalidConfirmation,
        'consequences_outdated' =>
          AccountDeletionFailureKind.consequencesOutdated,
        'reauth_required' => AccountDeletionFailureKind.reauthRequired,
        'not_found' => AccountDeletionFailureKind.notFound,
        _ =>
          e.code == '42501'
              ? AccountDeletionFailureKind.notAuthorized
              : AccountDeletionFailureKind.unknown,
      };
      return AccountDeletionFailure(kind);
    }
    if (e is FunctionException) {
      final details = e.details;
      final error = details is Map ? details['error'] : null;
      final code = error is Map ? error['code'] : null;
      final retryRaw = error is Map ? error['retry_after_seconds'] : null;
      final retry = retryRaw is num ? retryRaw.toInt() : null;
      if (code == 'too_soon' || e.status == 429) {
        return AccountDeletionFailure(
          AccountDeletionFailureKind.tooSoon,
          retryAfterSeconds: retry,
        );
      }
      if (code == 'already_pending' || e.status == 409) {
        return const AccountDeletionFailure(
          AccountDeletionFailureKind.alreadyPending,
        );
      }
      if (e.status == 401 || e.status == 403 || code == 'forbidden') {
        return const AccountDeletionFailure(
          AccountDeletionFailureKind.notAuthorized,
        );
      }
      if (e.status == 400 || code == 'invalid_input') {
        return const AccountDeletionFailure(
          AccountDeletionFailureKind.invalidInput,
        );
      }
      // send_failed (502), email_unavailable (503), função por publicar...
      return AccountDeletionFailure(
        AccountDeletionFailureKind.sendFailed,
        retryAfterSeconds: retry,
      );
    }
    if (e is AuthRetryableFetchException) {
      return const AccountDeletionFailure(AccountDeletionFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const AccountDeletionFailure(AccountDeletionFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const AccountDeletionFailure(AccountDeletionFailureKind.network);
  }
}

List<Map<String, dynamic>> _rows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];
