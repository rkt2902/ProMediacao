import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/presentation/auth_layout.dart';
import '../domain/account_deletion_models.dart';
import 'account_copy.dart';

enum _LinkState { working, cancelled, invalid, error }

/// Ecrã 4 da 007a, sem sessão: a página aberta pelo link "Cancelar o
/// apagamento" do email (`/cancelar-apagamento#t=<token>`). O link é de uso
/// único, não abre sessão e termina todas as sessões da conta; inválido
/// (caducado, usado, de outra conta) nunca diz porquê.
class DeletionCancelLinkPage extends StatefulWidget {
  const DeletionCancelLinkPage({super.key, required this.token});

  final String? token;

  @override
  State<DeletionCancelLinkPage> createState() => _DeletionCancelLinkPageState();
}

class _DeletionCancelLinkPageState extends State<DeletionCancelLinkPage> {
  _LinkState _state = _LinkState.working;
  String? _email;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _cancel();
  }

  Future<void> _cancel() async {
    final token = widget.token;
    if (token == null) {
      setState(() => _state = _LinkState.invalid);
      return;
    }
    final services = AppScope.of(context);
    setState(() => _state = _LinkState.working);
    try {
      final r = await services.accountDeletion.cancelByLink(token);
      services.connectivity.reportReachable();
      if (!mounted) return;
      if (r.outcome == LinkCancelOutcome.cancelled) {
        setState(() {
          _state = _LinkState.cancelled;
          _email = r.email;
        });
        // O servidor terminou as sessões da conta cancelada: só esta acaba
        // aqui se for dessa conta (pode haver outra pessoa neste navegador).
        final current = services.session.session?.email;
        final cancelled = r.email;
        if (services.session.status == SessionStatus.signedIn &&
            current != null &&
            cancelled != null &&
            current.trim().toLowerCase() == cancelled.trim().toLowerCase()) {
          await services.session.signOut();
        }
      } else {
        setState(() => _state = _LinkState.invalid);
      }
    } on AccountDeletionFailure catch (f) {
      if (!mounted) return;
      if (f.kind == AccountDeletionFailureKind.network) {
        services.connectivity.reportNetworkFailure();
        setState(() => _state = _LinkState.error);
      } else if (f.kind == AccountDeletionFailureKind.invalidInput) {
        setState(() => _state = _LinkState.invalid);
      } else {
        setState(() => _state = _LinkState.error);
      }
    }
  }

  Widget _signIn() => PrimaryButton(
    label: AccountCopy.signIn,
    principal: true,
    expand: true,
    onPressed: () => context.go(AppRoutes.entry),
  );

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      offlineMessage: AccountCopy.linkOfflineBar,
      children: switch (_state) {
        _LinkState.working => const [SizedBox.shrink()],
        _LinkState.cancelled => [
          const AuthTitle(AccountCopy.linkCancelledTitle, focus: true),
          if (_email != null) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              _email!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ],
          const SizedBox(height: AppSpace.s24),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                child: Icon(
                  Icons.check_circle_outline,
                  size: AppSize.iconePequeno,
                  color: AppColors.tinta,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  AccountCopy.linkCancelledBody,
                  style: AppType.corpoForte,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s24),
          Text(AccountCopy.linkCancelledDetail, style: AppType.corpo),
          const SizedBox(height: AppSpace.s32),
          _signIn(),
        ],
        _LinkState.invalid => [
          const AuthTitle(AccountCopy.linkInvalidTitle, focus: true),
          const SizedBox(height: AppSpace.s16),
          Text(AccountCopy.linkInvalidBody, style: AppType.corpo),
          const SizedBox(height: AppSpace.s32),
          _signIn(),
        ],
        _LinkState.error => [
          const AuthTitle(AccountCopy.cancelDeletion, focus: true),
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            kind: NoticeKind.erro,
            message: AccountCopy.cancelLinkNetworkError,
            actions: Padding(
              padding: const EdgeInsets.only(top: AppSpace.s12),
              child: SecondaryButton(
                label: AccountCopy.tryAgain,
                icon: Icons.refresh,
                onPressed: _cancel,
              ),
            ),
          ),
        ],
      },
    );
  }
}
