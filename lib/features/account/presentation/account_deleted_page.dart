import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/auth_layout.dart';
import 'account_copy.dart';
import 'deletion_widgets.dart';

/// Ecrã 5 da 007a, "Conta apagada": aparece neste navegador quando a sessão
/// que estava em carência deixa de ser válida depois da data prevista (a
/// app guarda só essa data). Sem sessão, separador "Acesso".
class AccountDeletedPage extends StatelessWidget {
  const AccountDeletedPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    final date = session.accountDeletedOn;
    return AuthLayout(
      children: [
        const AuthTitle(AccountCopy.deletedTitle, focus: true),
        const SizedBox(height: AppSpace.s16),
        if (date != null)
          Text.rich(
            TextSpan(
              style: AppType.corpo,
              children: [
                const TextSpan(text: AccountCopy.deletedBefore),
                registoDate(date),
                const TextSpan(text: AccountCopy.deletedAfter),
              ],
            ),
            semanticsLabel:
                '${AccountCopy.deletedBefore}${spokenDate(date)}'
                '${AccountCopy.deletedAfter}',
          ),
        const SizedBox(height: AppSpace.s16),
        Text(
          AccountCopy.deletedComeBack,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s24),
        SecondaryButton(
          label: AccountCopy.createAccount,
          principal: true,
          expand: true,
          onPressed: () {
            session.dismissAccountDeleted();
            context.go(AppRoutes.register);
          },
        ),
      ],
    );
  }
}
