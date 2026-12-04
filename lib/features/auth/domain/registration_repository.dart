import 'registration_models.dart';

/// Registo aberto do cliente (função `register-client`, sem sessão). Todas
/// as falhas chegam como [RegistrationFailure].
abstract interface class RegistrationRepository {
  /// O aviso de privacidade em vigor (`{action: "notice"}`).
  Future<PrivacyNotice> notice();

  /// "Continuar com o email" e "Enviar outra vez". [turnstileToken] é o
  /// token do widget, que só serve uma vez. A resposta é sempre a mesma
  /// (neutra), exista ou não a conta.
  Future<RegistrationAccepted> register({
    required String email,
    required String fullName,
    required String privacyVersion,
    required String turnstileToken,
  });
}
