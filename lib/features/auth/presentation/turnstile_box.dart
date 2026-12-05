import 'package:material_ui/material_ui.dart';

import 'turnstile_box_stub.dart'
    if (dart.library.js_interop) 'turnstile_box_web.dart';

/// Como a página de registo cria o widget de verificação (os testes põem um
/// falso; na app é [TurnstileBox]).
typedef TurnstileBuilder =
    Widget Function(
      BuildContext context, {
      required String siteKey,
      required int generation,
      required ValueChanged<String> onToken,
      required VoidCallback onExpired,
      required VoidCallback onError,
    });

/// Altura do widget do Cloudflare (300 x 65, aspeto dele, não se estiliza).
const double turnstileHeight = 65;
const double turnstileWidth = 300;

/// O widget do Cloudflare Turnstile. Invólucro mínimo: na web carrega o
/// script da Cloudflare e desenha o widget num elemento HTML (65 de altura,
/// sem estilo); fora da web (e nos testes) é só um espaço com a explicação.
///
/// [generation] muda sempre que o widget tem de voltar à caixa (token usado
/// ou recusado): o widget é refeito com um token novo.
class TurnstileBox extends StatelessWidget {
  const TurnstileBox({
    super.key,
    required this.siteKey,
    required this.generation,
    required this.onToken,
    required this.onExpired,
    required this.onError,
  });

  final String siteKey;
  final int generation;
  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final VoidCallback onError;

  /// Para `PublicRegistrationPage.turnstileBuilder` por omissão.
  static Widget builder(
    BuildContext context, {
    required String siteKey,
    required int generation,
    required ValueChanged<String> onToken,
    required VoidCallback onExpired,
    required VoidCallback onError,
  }) => TurnstileBox(
    siteKey: siteKey,
    generation: generation,
    onToken: onToken,
    onExpired: onExpired,
    onError: onError,
  );

  @override
  Widget build(BuildContext context) => SizedBox(
    height: turnstileHeight,
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: turnstileWidth,
        height: turnstileHeight,
        child: PlatformTurnstile(
          key: ValueKey('turnstile-$generation'),
          siteKey: siteKey,
          onToken: onToken,
          onExpired: onExpired,
          onError: onError,
        ),
      ),
    ),
  );
}
