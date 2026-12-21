import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../application/delete_account_controller.dart';
import '../domain/account_deletion_models.dart';
import 'account_copy.dart';
import 'deletion_widgets.dart';

/// Ecrã 2 da 007a, "Apagar a conta": uma página de leitura (Quando, Quem
/// deixa de ver, O que é apagado, O que fica conservado e porquê) que acaba
/// na folha de confirmação. O servidor decide o passo da folha (sessão
/// recente) e a data; a app nunca as calcula.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key, this.controller});

  /// Para testes: um controlador já criado (a página não o descarta).
  final DeleteAccountController? controller;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  DeleteAccountController? _c;
  bool _owns = false;
  final _word = TextEditingController();
  final _wordFocus = FocusNode(debugLabel: 'apagar');
  final _sheetTitleFocus = FocusNode(debugLabel: 'folha');
  final _errorFocus = FocusNode(debugLabel: 'erro');
  final _errorKey = GlobalKey();
  DeleteStep? _lastStep;
  bool _lastRequestError = false;
  bool _lastExpired = false;

  DeleteAccountController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final services = AppScope.of(context);
    _c =
        widget.controller ??
        DeleteAccountController(
          services.accountDeletion,
          services.connectivity,
          services.session,
          services.accountDeletionHandoff,
        );
    _owns = widget.controller == null;
    c.addListener(_onChange);
    if (_owns) c.start();
  }

  @override
  void dispose() {
    c.removeListener(_onChange);
    if (_owns) c.dispose();
    _word.dispose();
    _wordFocus.dispose();
    _sheetTitleFocus.dispose();
    _errorFocus.dispose();
    super.dispose();
  }

  /// Foco: ao mudar de passo, o título da folha; com o aviso de erro, o
  /// aviso (trazido à vista).
  void _onChange() {
    final step = c.load == DeleteAccountLoad.ready ? c.step : null;
    final stepChanged = _lastStep != null && step != null && step != _lastStep;
    final newError =
        (c.requestError && !_lastRequestError) || (c.expired && !_lastExpired);
    if (step != null) _lastStep = step;
    _lastRequestError = c.requestError;
    _lastExpired = c.expired;
    if (!stepChanged && !newError) return;
    if (step == DeleteStep.identify) _word.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (newError) {
        final ctx = _errorKey.currentContext;
        if (ctx != null) {
          Scrollable.ensureVisible(
            ctx,
            duration: AppMotion.resolve(context, AppMotion.lento),
            curve: AppMotion.mudar,
            alignment: 0.2,
          );
        }
        _errorFocus.requestFocus();
      } else {
        _sheetTitleFocus.requestFocus();
      }
    });
  }

  Future<void> _delete() async {
    final ok = await c.request(_word.text);
    if (!ok && mounted) _wordFocus.requestFocus();
  }

  void _keep() => context.go(AppRoutes.clientSharing);

  @override
  Widget build(BuildContext context) {
    final email = AppScope.of(context).session.session?.email ?? '';
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) => ClientFrame(
        backLabel: AccountCopy.backToSharing,
        backTo: AppRoutes.clientSharing,
        offlineMessage: AccountCopy.offlineBar,
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpace.s32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [..._head(context, email), ..._body(context)],
          ),
        ),
      ),
    );
  }

  List<Widget> _head(BuildContext context, String sessionEmail) {
    final bp = AppBreakpoints.fromContext(context);
    final email = c.preview?.email ?? sessionEmail;
    return [
      Focus(
        autofocus: bp != Breakpoint.compacto,
        child: Semantics(
          header: true,
          child: Text(AccountCopy.title, style: AppType.tituloPara(bp)),
        ),
      ),
      if (email.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s8),
        Text(
          email,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
      const SizedBox(height: AppSpace.s24),
      Text(AccountCopy.intro, style: AppType.corpo),
    ];
  }

  List<Widget> _body(BuildContext context) {
    if (c.load == DeleteAccountLoad.error) {
      return [
        const SizedBox(height: AppSpace.s32),
        InlineNotice(
          kind: NoticeKind.erro,
          message: AccountCopy.loadError,
          actions: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: SecondaryButton(
              label: AccountCopy.tryAgain,
              icon: Icons.refresh,
              onPressed: c.retry,
            ),
          ),
        ),
      ];
    }
    final p = c.preview;
    final loading = c.load == DeleteAccountLoad.loading || p == null;
    final date = p?.scheduledForIfNow;
    final onRequestText = (p?.insurances ?? 0) > 0
        ? AccountCopy.whenOnRequestText + AccountCopy.whenOnRequestInsurances
        : AccountCopy.whenOnRequestText;
    return [
      const SizedBox(height: AppSpace.s48),
      const SectionHeader(title: AccountCopy.whenTitle),
      const SizedBox(height: AppSpace.s16),
      RuledList(
        children: [
          DeletionDefinitionRow(
            label: AccountCopy.whenOnRequest,
            value: TextSpan(text: onRequestText),
            semanticsValue: onRequestText,
            width: DefinitionLabelWidth.nature,
          ),
          const DeletionDefinitionRow(
            label: AccountCopy.whenDuring,
            value: TextSpan(text: AccountCopy.whenDuringText),
            semanticsValue: AccountCopy.whenDuringText,
            width: DefinitionLabelWidth.nature,
          ),
          DeletionDefinitionRow(
            label: AccountCopy.whenEnd,
            value: date == null
                ? const TextSpan(text: AccountCopy.whenEndNoDate)
                : TextSpan(
                    children: [
                      const TextSpan(text: AccountCopy.whenEndBefore),
                      registoDate(date),
                      const TextSpan(text: AccountCopy.whenEndAfter),
                    ],
                  ),
            semanticsValue: date == null
                ? AccountCopy.whenEndNoDate
                : '${AccountCopy.whenEndBefore}${spokenDate(date)}'
                      '${AccountCopy.whenEndAfter}',
            width: DefinitionLabelWidth.nature,
          ),
        ],
      ),
      const SizedBox(height: AppSpace.s48),
      const SectionHeader(
        title: AccountCopy.whoTitle,
        count: AccountCopy.whoRegister,
      ),
      const SizedBox(height: AppSpace.s16),
      if (loading) const SkeletonRows(count: 3) else ..._who(p),
      const SizedBox(height: AppSpace.s48),
      SectionHeader(
        title: AccountCopy.erasedTitle,
        count: date == null ? null : 'a ${nbDate(date)}',
      ),
      const SizedBox(height: AppSpace.s16),
      if (loading) const SkeletonRows(count: 5) else ..._erased(p),
      const SizedBox(height: AppSpace.s48),
      ..._kept(p),
      const SizedBox(height: AppSpace.s48),
      WorkSheet(child: loading ? const _SheetSkeleton() : _sheet(context, p)),
    ];
  }

  List<Widget> _who(DeletionPreview p) {
    final n = p.officesWithAccess;
    return [
      RuledList(
        children: [
          n > 0
              ? DeletionIconRow(
                  icon: Icons.visibility_off,
                  text: AccountCopy.whoOffices(n),
                  detail: AccountCopy.whoOfficesDetail,
                )
              : const DeletionIconRow(
                  icon: Icons.visibility_off,
                  text: AccountCopy.whoNoOffices,
                ),
          if (p.openPublicRequests > 0)
            const DeletionIconRow(
              icon: Icons.visibility_off,
              text: AccountCopy.whoPublic,
              detail: AccountCopy.whoPublicDetail,
            ),
          const DeletionIconRow(
            icon: Icons.visibility_off,
            text: AccountCopy.whoDevices,
            detail: AccountCopy.whoDevicesDetail,
          ),
        ],
      ),
      if (n > 0)
        Padding(
          padding: const EdgeInsets.only(top: AppSpace.s16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                child: Icon(
                  Icons.info_outline,
                  size: AppSize.iconePequeno,
                  color: AppColors.tintaMedia,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  AccountCopy.whoDownloaded,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ),
            ],
          ),
        ),
    ];
  }

  List<Widget> _erased(DeletionPreview p) {
    DeletionDefinitionRow row(String label, String value) =>
        DeletionDefinitionRow(
          label: label,
          value: TextSpan(text: value),
          semanticsValue: value,
        );
    final account = row(
      AccountCopy.erasedAccount,
      p.hasPassword
          ? AccountCopy.erasedAccountPassword
          : AccountCopy.erasedAccountNoPassword,
    );
    if (p.nothingStored) {
      return [
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s16),
          child: Text(AccountCopy.erasedNothing, style: AppType.corpoForte),
        ),
        RuledList(children: [account]),
      ];
    }
    return [
      RuledList(
        children: [
          if (p.files > 0)
            row(AccountCopy.erasedFiles, AccountCopy.erasedFilesValue(p.files)),
          if (p.requests > 0)
            row(
              AccountCopy.erasedRequests,
              AccountCopy.erasedRequestsValue(p.requests),
            ),
          if (p.publicRequests > 0)
            row(
              AccountCopy.erasedPublic,
              AccountCopy.erasedPublicValue(p.publicRequests),
            ),
          if (p.insurances > 0)
            row(
              AccountCopy.erasedInsurances,
              AccountCopy.erasedInsurancesValue(p.insurances),
            ),
          account,
        ],
      ),
    ];
  }

  List<Widget> _kept(DeletionPreview? p) {
    DeletionDefinitionRow row(String label, String value, String why) =>
        DeletionDefinitionRow(
          label: label,
          value: TextSpan(text: value),
          semanticsValue: value,
          why: why,
        );
    final version = p?.consequencesVersion ?? '';
    return [
      const SectionHeader(
        title: AccountCopy.keptTitle,
        count: AccountCopy.keptRegister,
      ),
      const SizedBox(height: AppSpace.s12),
      Text(
        AccountCopy.keptIntro,
        style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
      ),
      const SizedBox(height: AppSpace.s16),
      RuledList(
        children: [
          row(
            AccountCopy.keptConsent,
            AccountCopy.keptConsentValue,
            AccountCopy.keptConsentWhy,
          ),
          row(
            AccountCopy.keptActions,
            AccountCopy.keptActionsValue,
            AccountCopy.keptActionsWhy,
          ),
          row(
            AccountCopy.keptBackups,
            AccountCopy.keptBackupsValue,
            AccountCopy.keptBackupsWhy,
          ),
        ],
      ),
      if (version.isNotEmpty) ...[
        const SizedBox(height: AppSpace.s16),
        Text(
          AccountCopy.version(version),
          style: AppType.registo.copyWith(color: AppColors.tintaTenue),
        ),
      ],
    ];
  }

  // ---- Folha de confirmação -------------------------------------------------

  Widget _sheet(BuildContext context, DeletionPreview p) {
    final dur = AppMotion.resolve(context, AppMotion.base);
    final content = switch (c.step) {
      DeleteStep.identify => _identify(p),
      DeleteStep.linkSent => _linkSent(p),
      DeleteStep.confirm => _confirm(p),
    };
    return AnimatedSize(
      duration: dur,
      curve: AppMotion.mudar,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: dur,
        switchInCurve: AppMotion.mudar,
        switchOutCurve: AppMotion.mudar,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topLeft,
          children: [...previous, ?current],
        ),
        child: KeyedSubtree(key: ValueKey(c.step), child: content),
      ),
    );
  }

  Widget _sheetTitle(String text) => Focus(
    focusNode: _sheetTitleFocus,
    child: Semantics(header: true, child: Text(text, style: AppType.subtitulo)),
  );

  /// Regra "Par igual de uma decisão" (DESIGN.md): o par fica em
  /// `larguraFormulario` só se cada rótulo, com o padding `s24` dos botões,
  /// couber em metade (194); senão vai à largura da folha. Nunca com
  /// larguras diferentes.
  bool _fitsHalf(BuildContext context, List<String> labels) {
    const half = (AppSize.larguraFormulario - AppSpace.s12) / 2;
    final scaler = MediaQuery.textScalerOf(context);
    for (final label in labels) {
      final painter = TextPainter(
        text: TextSpan(text: label, style: AppType.botao),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width + 2 * AppSpace.s24;
      painter.dispose();
      if (width > half) return false;
    }
    return true;
  }

  /// Par "Manter a conta" + ação, do mesmo tamanho, a segura primeiro; em
  /// compacto empilhados ("Manter a conta" em cima). [labels] são os rótulos
  /// que os dois botões podem mostrar.
  Widget _pair(
    BuildContext context,
    Widget keep,
    Widget action, {
    required List<String> labels,
  }) {
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          keep,
          const SizedBox(height: AppSpace.s12),
          action,
        ],
      );
    }
    final pair = ButtonPair(fill: true, first: keep, second: action);
    if (!_fitsHalf(context, labels)) return pair;
    // Lado a lado em `larguraFormulario`, alinhados ao início da folha, com
    // larguras iguais.
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: AppSize.larguraFormulario),
        child: pair,
      ),
    );
  }

  bool get _compact =>
      AppBreakpoints.fromContext(context) == Breakpoint.compacto;

  Widget _keepButton({bool enabled = true}) => SecondaryButton(
    label: AccountCopy.keepAccount,
    principal: true,
    expand: true,
    onPressed: enabled ? _keep : null,
  );

  Widget _identify(DeletionPreview p) {
    final online = c.online;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (c.expired) ...[
          Focus(
            key: _errorKey,
            focusNode: _errorFocus,
            child: const InlineNotice(
              message: AccountCopy.expired,
              detail: AccountCopy.expiredDetail,
            ),
          ),
          const SizedBox(height: AppSpace.s24),
        ],
        _sheetTitle(AccountCopy.identifyTitle),
        const SizedBox(height: AppSpace.s16),
        Text(AccountCopy.identifyBody(p.email), style: AppType.corpo),
        if (c.reauthError != null) ...[
          const SizedBox(height: AppSpace.s16),
          InlineNotice(
            kind: NoticeKind.erro,
            message: c.reauthError == ReauthError.network
                ? AccountCopy.linkNetworkError
                : AccountCopy.linkFailed,
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        _pair(
          context,
          _keepButton(enabled: !c.sendingLink),
          PrimaryButton(
            label: AccountCopy.confirmByEmail,
            loadingLabel: AccountCopy.sendingLink,
            loading: c.sendingLink,
            principal: true,
            expand: true,
            onPressed: online ? c.sendLink : null,
            disabledReason: online ? null : AccountCopy.offlineReason,
          ),
          labels: const [AccountCopy.keepAccount, AccountCopy.confirmByEmail],
        ),
      ],
    );
  }

  Widget _linkSent(DeletionPreview p) {
    final wait = c.resendIn;
    final online = c.online;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _sheetTitle(AccountCopy.identifyTitle),
        const SizedBox(height: AppSpace.s16),
        Semantics(
          liveRegion: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4 / 2),
                child: Icon(
                  Icons.mail_outline,
                  size: AppSize.iconePequeno,
                  color: AppColors.tinta,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AccountCopy.linkSent(p.email),
                      style: AppType.corpoForte,
                    ),
                    const SizedBox(height: AppSpace.s4),
                    Text(
                      AccountCopy.linkSentDetail,
                      style: AppType.corpoPequeno.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        Text(AccountCopy.linkNotArrived, style: AppType.corpo),
        if (c.reauthError != null) ...[
          const SizedBox(height: AppSpace.s16),
          InlineNotice(
            kind: NoticeKind.erro,
            message: c.reauthError == ReauthError.network
                ? AccountCopy.linkNetworkError
                : AccountCopy.linkFailed,
          ),
        ],
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextAction(
            label: AccountCopy.sendAgain,
            icon: Icons.refresh,
            loading: c.sendingLink,
            loadingLabel: AccountCopy.sendingLink,
            onPressed: online && wait == 0 ? c.sendLink : null,
            disabledReason: !online
                ? AccountCopy.offlineReason
                : (wait > 0 ? AccountCopy.resendIn(wait) : null),
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
            width: _compact ? double.infinity : AppSize.larguraFormulario,
            child: SecondaryButton(
              label: AccountCopy.keepAccount,
              principal: true,
              expand: true,
              onPressed: _keep,
            ),
          ),
        ),
      ],
    );
  }

  Widget _confirm(DeletionPreview p) {
    final online = c.online;
    final requesting = c.requesting;
    final date = p.scheduledForIfNow;
    final authAt = p.sessionAuthAt;
    final until = p.sessionRecentUntil;
    final dateText = date == null ? '' : nbDate(date);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (c.requestError) ...[
          Focus(
            key: _errorKey,
            focusNode: _errorFocus,
            child: const InlineNotice(
              kind: NoticeKind.erro,
              message: AccountCopy.requestError,
            ),
          ),
          const SizedBox(height: AppSpace.s24),
        ],
        _sheetTitle(AccountCopy.confirmTitle),
        if (authAt != null && until != null) ...[
          const SizedBox(height: AppSpace.s12),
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
                child: Text.rich(
                  TextSpan(
                    style: AppType.corpoPequeno,
                    children: [
                      const TextSpan(text: AccountCopy.confirmedAtBefore),
                      registoTime(authAt),
                      const TextSpan(text: AccountCopy.confirmedAtMiddle),
                      registoTime(until),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppSize.larguraFormulario,
            ),
            child: LabeledField(
              label: AccountCopy.fieldLabel,
              controller: _word,
              focusNode: _wordFocus,
              readOnly: requesting,
              textInputAction: TextInputAction.done,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              enableSuggestions: false,
              errorText: c.fieldError ? AccountCopy.fieldError : null,
              onChanged: (_) => c.clearFieldError(),
              // Enter não submete: sem botão por defeito.
              onSubmitted: (_) {},
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s24),
        _pair(
          context,
          _keepButton(enabled: !requesting),
          Semantics(
            hint: date == null ? null : AccountCopy.buttonHint(dateText),
            child: DestructiveButton(
              label: c.requestError
                  ? AccountCopy.tryAgain
                  : AccountCopy.deleteAccount,
              loadingLabel: AccountCopy.requesting,
              loading: requesting,
              principal: true,
              expand: true,
              onPressed: online ? _delete : null,
              disabledReason: online ? null : AccountCopy.offlineReason,
            ),
          ),
          labels: const [
            AccountCopy.keepAccount,
            AccountCopy.deleteAccount,
            AccountCopy.tryAgain,
          ],
        ),
        if (date != null) ...[
          const SizedBox(height: AppSpace.s16),
          ExcludeSemantics(
            child: Text.rich(
              TextSpan(
                style: AppType.corpoPequeno.copyWith(
                  color: AppColors.tintaMedia,
                ),
                children: [
                  const TextSpan(text: AccountCopy.footBefore),
                  registoDate(date),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _SheetSkeleton extends StatelessWidget {
  const _SheetSkeleton();

  @override
  Widget build(BuildContext context) {
    return const LoadingPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          LoadingBlock(widthFactor: 0.5, height: AppSpace.s24),
          SizedBox(height: AppSpace.s16),
          LoadingBlock(widthFactor: 0.9, height: AppSpace.s16),
          SizedBox(height: AppSpace.s8),
          LoadingBlock(widthFactor: 0.7, height: AppSpace.s16),
          SizedBox(height: AppSpace.s24),
          LoadingBlock(widthFactor: 0.6, height: AppSize.alvoPrincipal),
        ],
      ),
    );
  }
}
