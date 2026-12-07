import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import 'account_copy.dart';

/// Ecrã 1 da 007a: 3.ª linha de "A sua conta" ("Apagamento"), igual à da
/// palavra-passe. "Apagar a conta" em contorno com o texto a lacre, à
/// direita em médio/largo e a toda a largura por baixo em compacto (ou
/// quando o texto ficaria abaixo de `textoMinimo`).
class DeletionEntryRow extends StatelessWidget {
  const DeletionEntryRow({super.key});

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          AccountCopy.entryLabel,
          style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(AccountCopy.entryBody, style: AppType.corpo),
      ],
    );
    Widget action(bool expand) => SecondaryButton(
      label: AccountCopy.deleteAccount,
      danger: true,
      expand: expand,
      onPressed: () => context.go(AppRoutes.clientDeleteAccount),
    );
    return LayoutBuilder(
      builder: (context, c) {
        final sideBySide =
            !compact &&
            c.maxWidth - AppSize.colunaAcao - AppSpace.s24 >=
                AppSize.textoMinimo;
        if (!sideBySide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              text,
              const SizedBox(height: AppSpace.s16),
              action(true),
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: text),
            const SizedBox(width: AppSpace.s24),
            action(false),
          ],
        );
      },
    );
  }
}
