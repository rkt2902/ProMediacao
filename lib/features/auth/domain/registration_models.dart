// Registo aberto do cliente (006a, tarefa 1b). Contrato no cabeçalho de
// `supabase/functions/register-client/index.ts`.

/// Configuração do Turnstile na app (chave de SITE, pública por desenho; o
/// segredo só existe na função). Vem de `--dart-define=TURNSTILE_SITE_KEY=…`;
/// sem ela vale a chave de teste da Cloudflare que passa sempre (o servidor
/// em modo `teste` só aceita chaves de teste). Em produção define-se a
/// chave real; os ecrãs nunca têm a chave escrita.
class TurnstileConfig {
  const TurnstileConfig({required this.siteKey});

  /// Chave de site de teste da Cloudflare ("passa sempre").
  static const testSiteKey = '1x00000000000000000000AA';

  static const TurnstileConfig environment = TurnstileConfig(
    siteKey: String.fromEnvironment(
      'TURNSTILE_SITE_KEY',
      defaultValue: testSiteKey,
    ),
  );

  final String siteKey;

  /// Uma das chaves de teste da Cloudflare (`1x…`, `2x…`, `3x…`).
  bool get isTestKey => RegExp(r'^[123]x0+').hasMatch(siteKey);
}

/// Aviso de privacidade em vigor (`{action: "notice"}`). Mostrar "Versão
/// {version}" + " · rascunho" se [isDraft].
class PrivacyNotice {
  const PrivacyNotice({
    required this.version,
    required this.content,
    this.isDraft = false,
    this.needsLegalReview = false,
  });

  final String version;
  final String content;
  final bool isDraft;
  final bool needsLegalReview;

  factory PrivacyNotice.fromJson(Object? v) {
    final version = v is Map ? v['version'] : null;
    if (v is! Map || version is! String || version.isEmpty) {
      throw const FormatException('Aviso inválido');
    }
    return PrivacyNotice(
      version: version,
      content: v['content'] is String ? v['content'] as String : '',
      isDraft: v['is_draft'] == true,
      needsLegalReview: v['needs_legal_review'] == true,
    );
  }
}

/// A resposta neutra do registo: SEMPRE igual (conta nova, conta existente,
/// email de mediador ou admin, acima dos limites). Nunca diz se o email
/// existe.
class RegistrationAccepted {
  const RegistrationAccepted({this.resendAfterSeconds = defaultResendAfter});

  static const defaultResendAfter = 60;

  /// "Enviar outra vez" desativado durante este tempo.
  final int resendAfterSeconds;
}

enum RegistrationFailureKind {
  /// Sem ligação: "Não foi possível ligar. Verifique a ligação e tente de
  /// novo."
  network,

  /// 400/413 `invalid_input`: email, nome ou versão mal formados.
  invalidInput,

  /// 403 `verification_failed` e 503 `verification_unavailable`: "Não foi
  /// possível verificar. Tente de novo" (reiniciar o widget).
  verificationFailed,

  /// 409 `notice_outdated`: o aviso mudou
  /// ([RegistrationFailure.currentVersion]); ler de novo e mostrar o novo.
  noticeOutdated,

  /// 503 `notice_unavailable`: sem aviso (registo fechado): erro genérico.
  noticeUnavailable,

  /// `server_error` e o resto: erro genérico com "Tentar de novo".
  unknown,
}

/// Falha já classificada (nunca o texto do servidor).
class RegistrationFailure implements Exception {
  const RegistrationFailure(this.kind, {this.currentVersion});

  final RegistrationFailureKind kind;

  /// `notice_outdated`: a versão em vigor.
  final String? currentVersion;

  @override
  String toString() => 'RegistrationFailure($kind)';
}
