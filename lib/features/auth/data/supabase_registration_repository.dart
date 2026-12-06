import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/registration_models.dart';
import '../domain/registration_repository.dart';

/// Chamada à função (trocada nos testes): devolve o corpo da resposta 200.
typedef RegisterFunctionCall =
    Future<Object?> Function(Map<String, Object?> body);

/// Implementação sobre a função `register-client` (contrato no cabeçalho de
/// `supabase/functions/register-client/index.ts`). Chamada sem sessão, com a
/// chave anon, por POST. Os erros chegam como `{error: {code}}`; são
/// traduzidos para [RegistrationFailure] e nada do servidor chega à UI.
class SupabaseRegistrationRepository implements RegistrationRepository {
  SupabaseRegistrationRepository(SupabaseClient client)
    : _call = ((body) async =>
          (await client.functions.invoke('register-client', body: body)).data);

  /// Para testes.
  SupabaseRegistrationRepository.withCall(this._call);

  final RegisterFunctionCall _call;

  @override
  Future<PrivacyNotice> notice() => _guard(() async {
    final res = await _call({'action': 'notice'});
    if (res is! Map || res['ok'] != true) {
      throw const RegistrationFailure(RegistrationFailureKind.unknown);
    }
    return PrivacyNotice.fromJson(res['notice']);
  });

  @override
  Future<RegistrationAccepted> register({
    required String email,
    required String fullName,
    required String privacyVersion,
    required String turnstileToken,
  }) => _guard(() async {
    final res = await _call({
      'action': 'register',
      'email': email.trim(),
      'full_name': fullName.trim(),
      'privacy_version': privacyVersion,
      'turnstile_token': turnstileToken,
    });
    if (res is! Map || res['ok'] != true) {
      throw const RegistrationFailure(RegistrationFailureKind.unknown);
    }
    final after = res['resend_after_seconds'];
    return RegistrationAccepted(
      resendAfterSeconds: after is num && after > 0
          ? after.toInt()
          : RegistrationAccepted.defaultResendAfter,
    );
  });

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on RegistrationFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas (pública para teste).
  static RegistrationFailure mapError(Object e) {
    if (e is RegistrationFailure) return e;
    if (e is FunctionException) {
      final details = e.details;
      final error = details is Map && details['error'] is Map
          ? details['error'] as Map
          : const {};
      final code = error['code'];
      return switch (code) {
        'verification_failed' || 'verification_unavailable' =>
          const RegistrationFailure(RegistrationFailureKind.verificationFailed),
        'notice_outdated' => RegistrationFailure(
          RegistrationFailureKind.noticeOutdated,
          currentVersion: error['current_version'] is String
              ? error['current_version'] as String
              : null,
        ),
        'notice_unavailable' => const RegistrationFailure(
          RegistrationFailureKind.noticeUnavailable,
        ),
        'invalid_input' => const RegistrationFailure(
          RegistrationFailureKind.invalidInput,
        ),
        _ =>
          e.status == 413 || (code == null && e.status == 400)
              ? const RegistrationFailure(RegistrationFailureKind.invalidInput)
              : const RegistrationFailure(RegistrationFailureKind.unknown),
      };
    }
    if (e is FormatException || e is TypeError || e is AuthException) {
      return const RegistrationFailure(RegistrationFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const RegistrationFailure(RegistrationFailureKind.network);
  }
}
