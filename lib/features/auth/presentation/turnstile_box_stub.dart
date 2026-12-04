import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';

/// Fora da web não há Turnstile: um espaço com a razão (o registo aberto é
/// da web). Nunca devolve um token.
class PlatformTurnstile extends StatelessWidget {
  const PlatformTurnstile({
    super.key,
    required this.siteKey,
    required this.onToken,
    required this.onExpired,
    required this.onError,
  });

  final String siteKey;
  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final VoidCallback onError;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: AppColors.folha,
      border: Border.all(color: AppColors.regua, width: AppStroke.fino),
    ),
    child: Padding(
      padding: const EdgeInsets.all(AppSpace.s12),
      child: Text(
        'A verificação só está disponível no navegador.',
        style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
      ),
    ),
  );
}
