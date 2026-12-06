import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/registration_controller.dart';
import '../application/validators.dart';
import 'auth_copy.dart';
import 'auth_layout.dart';
import 'registration_copy.dart';
import 'sent_notice.dart';
import 'turnstile_box.dart';

/// "Criar conta de cliente" (006a, ecrã 1; sem sessão): como funciona em 3
/// passos, nome, email, verificação (Turnstile), aviso de privacidade
/// versionado e "Continuar com o email". Depois do envio mostra sempre a
/// mesma resposta neutra (nunca diz se o email já existia).
///
/// Largo: formulário (400) e passos (400) lado a lado; compacto e médio: os
/// passos vêm antes do formulário.
class PublicRegistrationPage extends StatefulWidget {
  const PublicRegistrationPage({super.key, this.turnstileBuilder});

  /// O widget da verificação (os testes põem um falso).
  final TurnstileBuilder? turnstileBuilder;

  @override
  State<PublicRegistrationPage> createState() => _PublicRegistrationPageState();
}

class _PublicRegistrationPageState extends State<PublicRegistrationPage> {
  RegistrationController? _c;
  final _name = TextEditingController();
  final _email = TextEditingController();
  bool _widgetFailed = false;

  RegistrationController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = RegistrationController(s.registration, s.connectivity)..start();
  }

  @override
  void dispose() {
    _c?.dispose();
    _name.dispose();
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _widgetFailed = false);
    await c.submit();
  }

  Future<void> _readNotice() async {
    final notice = c.notice;
    if (notice == null) return;
    await showConfirmSheet<void>(
      context,
      readOnly: true,
      builder: (_) => ConfirmSheet(
        title: RegistrationCopy.readNotice,
        body: SelectableText(notice.content, style: AppType.corpo),
        cancelLabel: RegistrationCopy.closeNotice,
        destructive: false,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    final wide = bp == Breakpoint.largo;
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final sent = c.phase == RegistrationPhase.sent;
        final left = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const AuthTitle(RegistrationCopy.title, focus: true),
            const SizedBox(height: AppSpace.s8),
            Text(
              RegistrationCopy.intro,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s24),
            if (!wide && !sent) ...[
              const _HowItWorks(),
              const SizedBox(height: AppSpace.s32),
            ],
            AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.base),
              switchInCurve: AppMotion.mudar,
              switchOutCurve: AppMotion.mudar,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topLeft,
                children: [...previous, ?current],
              ),
              child: sent
                  ? KeyedSubtree(key: const ValueKey('sent'), child: _sent())
                  : KeyedSubtree(
                      key: const ValueKey('form'),
                      child: _form(services.connectivity.online),
                    ),
            ),
          ],
        );
        final Widget body = wide && !sent
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: AppSize.larguraFormulario, child: left),
                  const SizedBox(width: AppSpace.s72),
                  const SizedBox(
                    width: AppSize.larguraFormulario,
                    child: _HowItWorks(),
                  ),
                ],
              )
            : left;
        return PageFrame(
          tabLabel: AuthCopy.tabAccess,
          maxWidth: wide && !sent
              ? 2 * AppSize.larguraFormulario + AppSpace.s72
              : AppSize.larguraFormulario,
          banner: OfflineBar(
            visible: !services.connectivity.online,
            message: RegistrationCopy.offlineBar,
          ),
          colophon: const Colophon.signedOut(),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: body,
          ),
        );
      },
    );
  }

  // ---- Formulário -----------------------------------------------------------

  Widget _turnstile() {
    final builder = widget.turnstileBuilder ?? TurnstileBox.builder;
    return builder(
      context,
      siteKey: AppScope.of(context).turnstile.siteKey,
      generation: c.widgetGeneration,
      onToken: (t) {
        if (_widgetFailed) setState(() => _widgetFailed = false);
        c.setTurnstileToken(t);
      },
      onExpired: c.clearTurnstileToken,
      onError: () {
        c.clearTurnstileToken();
        setState(() => _widgetFailed = true);
      },
    );
  }

  Widget _verification({String? error}) {
    return Semantics(
      container: true,
      label: RegistrationCopy.verification,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          const FieldLabel(RegistrationCopy.verification),
          const SizedBox(height: AppSpace.s8),
          _turnstile(),
          const SizedBox(height: AppSpace.s8),
          if (error != null)
            InlineNotice(kind: NoticeKind.erro, message: error)
          else
            Text(
              RegistrationCopy.verificationHelp,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
        ],
      ),
    );
  }

  String? get _verificationError {
    if (_widgetFailed || c.error == RegistrationError.verification) {
      return RegistrationCopy.verifyFailed;
    }
    return c.hasError(RegistrationField.verification)
        ? RegistrationCopy.verificationMissing
        : null;
  }

  String? get _nameError {
    if (!c.hasError(RegistrationField.name)) return null;
    return c.name.trim().isEmpty
        ? RegistrationCopy.nameEmpty
        : RegistrationCopy.nameInvalid;
  }

  String? get _emailError =>
      c.hasError(RegistrationField.email) ? validateEmail(c.email) : null;

  String? get _formError => switch (c.error) {
    RegistrationError.network => RegistrationCopy.network,
    RegistrationError.noticeOutdated => RegistrationCopy.noticeOutdated,
    RegistrationError.invalidInput => RegistrationCopy.invalidInput,
    RegistrationError.unknown => RegistrationCopy.unknown,
    _ => null,
  };

  Widget _form(bool online) {
    final sending = c.phase == RegistrationPhase.sending;
    final notice = c.notice;
    final retry =
        c.error == RegistrationError.network ||
        c.error == RegistrationError.unknown;
    final block = c.block;
    final reason = switch (block) {
      RegistrationBlock.offline => RegistrationCopy.offlineReason,
      RegistrationBlock.loading =>
        c.noticeLoad == RegistrationNoticeLoad.loading
            ? null
            : RegistrationCopy.noticeNotReady,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              LabeledField(
                label: RegistrationCopy.name,
                controller: _name,
                readOnly: sending,
                helperText: RegistrationCopy.nameHelp,
                errorText: _nameError,
                keyboardType: TextInputType.name,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                onChanged: c.setName,
              ),
              const SizedBox(height: AppSpace.s16),
              LabeledField(
                label: RegistrationCopy.email,
                controller: _email,
                readOnly: sending,
                errorText: _emailError,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                onChanged: c.setEmail,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s16),
        _verification(error: _verificationError),
        const SizedBox(height: AppSpace.s24),
        Text(RegistrationCopy.acceptNotice, style: AppType.corpo),
        if (c.noticeLoad == RegistrationNoticeLoad.error) ...[
          const SizedBox(height: AppSpace.s8),
          InlineNotice(
            kind: NoticeKind.erro,
            message: RegistrationCopy.noticeError,
            actionLabel: RegistrationCopy.tryAgain,
            onAction: c.loadNotice,
          ),
        ] else if (c.noticeLoad == RegistrationNoticeLoad.loading) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            RegistrationCopy.noticeLoading,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ] else if (notice != null) ...[
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: RegistrationCopy.readNotice,
              onPressed: _readNotice,
            ),
          ),
          Text(
            RegistrationCopy.noticeVersion(
              notice.version,
              draft: notice.isDraft,
            ),
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        if (_formError != null) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(kind: NoticeKind.erro, message: _formError!),
        ],
        const SizedBox(height: AppSpace.s24),
        PrimaryButton(
          label: retry ? RegistrationCopy.tryAgain : RegistrationCopy.submit,
          loadingLabel: RegistrationCopy.sending,
          loading: sending,
          principal: true,
          expand: true,
          onPressed: online && block == null ? _submit : null,
          disabledReason: reason,
        ),
        const SizedBox(height: AppSpace.s24),
        const AppRule(),
        const SizedBox(height: AppSpace.s24),
        Text(RegistrationCopy.haveAccount, style: AppType.corpoForte),
        const SizedBox(height: AppSpace.s12),
        SecondaryButton(
          label: RegistrationCopy.signIn,
          principal: true,
          expand: true,
          onPressed: sending ? null : () => context.go(AppRoutes.entry),
        ),
      ],
    );
  }

  // ---- Resposta neutra ------------------------------------------------------

  Widget _sent() {
    final locked = c.remaining > 0;
    final needsToken = !locked && !c.verified;
    final String? reason = locked
        ? AuthCopy.waitToResend(c.remaining)
        : (needsToken ? RegistrationCopy.resendVerify : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SentNotice(
          before: RegistrationCopy.sentBefore,
          emphasis: c.sentTo,
          after: RegistrationCopy.sentAfter,
          children: [
            const SizedBox(height: AppSpace.s16),
            TextAction(
              label: AuthCopy.sendAgain,
              loading: c.phase == RegistrationPhase.sending,
              loadingLabel: RegistrationCopy.sending,
              onPressed: c.canResend ? c.resend : null,
              disabledReason: reason,
            ),
            TextAction(
              label: AuthCopy.otherEmail,
              onPressed: () {
                _email.clear();
                c.setEmail('');
                c.useAnotherEmail();
              },
            ),
          ],
        ),
        if (!locked && !c.verified) ...[
          const SizedBox(height: AppSpace.s16),
          _verification(error: _verificationError),
        ],
        if (c.error == RegistrationError.network ||
            c.error == RegistrationError.unknown) ...[
          const SizedBox(height: AppSpace.s16),
          InlineNotice(kind: NoticeKind.erro, message: _formError!),
        ],
        const SizedBox(height: AppSpace.s16),
        Text(
          RegistrationCopy.sentNote,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
  }
}

/// "Como funciona um pedido público": 3 passos numerados (Source Serif em
/// `tintaTenue`) entre réguas finas, e a nota dos escritórios que já conhece.
class _HowItWorks extends StatelessWidget {
  const _HowItWorks();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            RegistrationCopy.howTitle,
            style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        RuledList(
          children: [
            for (var i = 0; i < RegistrationCopy.steps.length; i++)
              Semantics(
                container: true,
                label: 'Passo ${i + 1}. ${RegistrationCopy.steps[i]}',
                excludeSemantics: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: AppSpace.s32,
                        child: Text(
                          '${i + 1}',
                          style: AppType.subtitulo.copyWith(
                            color: AppColors.tintaTenue,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          RegistrationCopy.steps[i],
                          style: AppType.corpo,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        Text(
          RegistrationCopy.howNote,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
  }
}
