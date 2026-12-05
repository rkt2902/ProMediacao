import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../requests/application/public_requests_adhesion_controller.dart';
import '../../requests/domain/public_request_models.dart';
import 'public_requests_copy.dart';

/// Abre "Receber pedidos públicos": folha lateral em médio e largo, página
/// inteira em compacto ([AppRoutes.mediatorPublicAdhesion]). Devolve `true`
/// se o servidor confirmou uma alteração (ligar, guardar ou deixar de
/// receber); quem chama volta a ler o que mostra.
Future<bool> openPublicRequestsAdhesion(BuildContext context) async {
  final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
  if (compact) {
    final router = GoRouter.maybeOf(context);
    if (router == null) return false;
    final saved = await router.push<bool>(AppRoutes.mediatorPublicAdhesion);
    return saved ?? false;
  }
  final saved = await showSideSheet<bool>(
    context,
    builder: (_) => const PublicRequestsAdhesionSheet(),
  );
  return saved ?? false;
}

/// "Receber pedidos públicos" (006a, ecrã 7): o distrito do escritório, o
/// n.º ASF, os tipos, os distritos e os termos. Vale para todo o escritório.
/// Com [asPage] é o ecrã inteiro de compacto; senão é o conteúdo da folha
/// lateral. Fecha com `true` quando o servidor confirma.
class PublicRequestsAdhesionSheet extends StatefulWidget {
  const PublicRequestsAdhesionSheet({super.key, this.asPage = false});

  final bool asPage;

  @override
  State<PublicRequestsAdhesionSheet> createState() =>
      _PublicRequestsAdhesionSheetState();
}

class _PublicRequestsAdhesionSheetState
    extends State<PublicRequestsAdhesionSheet> {
  PublicRequestsAdhesionController? _c;
  final TextEditingController _asf = TextEditingController();
  bool _asfSet = false;

  PublicRequestsAdhesionController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final s = AppScope.of(context);
    _c = PublicRequestsAdhesionController(
      s.officePublicRequests,
      s.connectivity,
      s.publicRequestsHandoff,
    )..addListener(_syncAsf);
    c.start();
  }

  /// O n.º ASF do servidor entra no campo uma só vez, ao carregar.
  void _syncAsf() {
    if (_asfSet || c.load != RequestsLoad.ready) return;
    _asfSet = true;
    _asf.text = c.asfNumber;
  }

  @override
  void dispose() {
    _c?.removeListener(_syncAsf);
    _c?.dispose();
    _asf.dispose();
    super.dispose();
  }

  void _close([bool saved = false]) {
    if (!mounted) return;
    if (widget.asPage) {
      final router = GoRouter.of(context);
      if (router.canPop()) {
        router.pop(saved);
      } else {
        router.go(AppRoutes.mediator);
      }
    } else {
      Navigator.of(context).pop(saved);
    }
  }

  Future<void> _save() async {
    final ok = await c.save();
    if (ok) _close(true);
  }

  Future<void> _readTerms() async {
    final t = c.termsText;
    await showConfirmSheet<void>(
      context,
      readOnly: true,
      builder: (_) => ConfirmSheet(
        title: MediatorPublicCopy.sectionTerms,
        message: t == null
            ? null
            : MediatorPublicCopy.termsVersion(t.version, t.isDraft),
        body: t == null ? null : Text(t.content, style: AppType.corpo),
        cancelLabel: MediatorPublicCopy.termsClose,
      ),
    );
  }

  Future<void> _disable() async {
    if (!c.openDisable()) return;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => ListenableBuilder(
        listenable: c,
        builder: (_, _) {
          final busy = c.phase == AdhesionPhase.disabling;
          return ConfirmSheet(
            title: MediatorPublicCopy.disableTitle,
            message: MediatorPublicCopy.disableBody,
            confirmLabel: MediatorPublicCopy.disableConfirm,
            cancelLabel: MediatorPublicCopy.disableKeep,
            loadingLabel: MediatorPublicCopy.disableLoading,
            loading: busy,
            errorMessage: c.error == null ? null : _errorText(c.error!, false),
            onConfirm: () async {
              final ok = await c.confirmDisable();
              if (ok && sheet.mounted) Navigator.of(sheet).pop();
            },
          );
        },
      ),
    );
    if (c.phase == AdhesionPhase.done) {
      _close(true);
    } else {
      c.dismissDisable();
    }
  }

  String _errorText(AdhesionError e, bool enabled) => switch (e) {
    AdhesionError.failed =>
      enabled ? MediatorPublicCopy.failedSave : MediatorPublicCopy.failed,
    AdhesionError.suspended => MediatorPublicCopy.suspended,
    AdhesionError.termsOutdated => MediatorPublicCopy.termsOutdated,
    AdhesionError.notAuthorized => MediatorPublicCopy.notAuthorized,
  };

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        if (widget.asPage) {
          final session = services.session;
          return MediatorFrame(
            tabLabel: session.session?.officeName,
            accountName: accountNameFor(session.session),
            onSignOut: session.signOut,
            backLabel: MediatorPublicCopy.backToClients,
            onBack: () => _close(),
            maxWidth: AppSize.larguraLeitura,
            banner: OfflineBar(
              visible: !online,
              message: MediatorPublicCopy.offlineSheet,
            ),
            colophon: const SessionColophon(),
            child: Padding(
              padding: const EdgeInsets.only(top: PageFrame.contentTop),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      MediatorPublicCopy.adhesionTitle,
                      style: AppType.tituloCompacto,
                    ),
                  ),
                  const SizedBox(height: AppSpace.s24),
                  _body(online),
                  const SizedBox(height: AppSpace.s32),
                  _actions(online),
                  const SizedBox(height: AppSpace.s24),
                ],
              ),
            ),
          );
        }
        return Semantics(
          scopesRoute: true,
          namesRoute: true,
          explicitChildNodes: true,
          label: MediatorPublicCopy.adhesionTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpace.s24,
                  AppSpace.s24,
                  AppSpace.s24,
                  AppSpace.s16,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          MediatorPublicCopy.adhesionTitle,
                          style: AppType.subtitulo,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpace.s16),
                    TextAction(
                      label: MediatorPublicCopy.close,
                      icon: Icons.close,
                      onPressed: c.canClose ? () => _close() : null,
                    ),
                  ],
                ),
              ),
              const AppRule(),
              OfflineBar(
                visible: !online,
                message: MediatorPublicCopy.offlineSheet,
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpace.s24),
                  child: _body(online),
                ),
              ),
              const AppRule(),
              Padding(
                padding: const EdgeInsets.all(AppSpace.s24),
                child: _actions(online),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _body(bool online) {
    switch (c.load) {
      case RequestsLoad.loading:
        return const SkeletonRows(count: 6);
      case RequestsLoad.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: MediatorPublicCopy.loadError,
          actionLabel: MediatorPublicCopy.retry,
          onAction: online ? c.reload : null,
        );
      case RequestsLoad.ready:
        break;
    }
    if (c.settings == null) {
      return const InlineNotice(
        kind: NoticeKind.erro,
        message: MediatorPublicCopy.notAuthorized,
      );
    }
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final editable = c.phase == AdhesionPhase.editing;
    final error = c.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(MediatorPublicCopy.adhesionSupport, style: AppType.corpo),
        const SizedBox(height: AppSpace.s12),
        Text(MediatorPublicCopy.adhesionNote, style: muted),
        if (c.isSuspended) ...[
          const SizedBox(height: AppSpace.s24),
          const InlineNotice(
            kind: NoticeKind.aviso,
            message: MediatorPublicCopy.suspended,
          ),
        ],
        const SizedBox(height: AppSpace.s32),
        const _GroupHeader(title: MediatorPublicCopy.sectionOffice),
        const SizedBox(height: AppSpace.s16),
        ChoiceField(
          label: MediatorPublicCopy.officeDistrict,
          options: [
            for (final d in c.allDistricts)
              ChoiceOption(value: d.code, label: d.name),
          ],
          value: c.officeDistrict,
          enabled: editable,
          errorText: c.hasError(AdhesionField.officeDistrict)
              ? MediatorPublicCopy.officeDistrictError
              : null,
          onChanged: c.setOfficeDistrict,
        ),
        const SizedBox(height: AppSpace.s16),
        LabeledField(
          label: MediatorPublicCopy.asfLabel,
          controller: _asf,
          enabled: editable,
          keyboardType: TextInputType.number,
          helperText: MediatorPublicCopy.asfHelp,
          errorText: c.hasError(AdhesionField.asfNumber)
              ? MediatorPublicCopy.asfError
              : null,
          onChanged: c.setAsfNumber,
        ),
        const SizedBox(height: AppSpace.s32),
        _GroupHeader(
          title: MediatorPublicCopy.sectionTypes,
          count: c.selectedTypes.isEmpty ? null : '${c.selectedTypes.length}',
        ),
        const SizedBox(height: AppSpace.s8),
        for (final t in c.allTypes)
          CheckRow(
            label: t.name,
            checked: c.isTypeSelected(t.code),
            onChanged: editable ? (_) => c.toggleType(t.code) : null,
          ),
        const SizedBox(height: AppSpace.s8),
        Text(MediatorPublicCopy.typesHelp, style: muted),
        if (c.hasError(AdhesionField.types))
          const _FieldError(MediatorPublicCopy.typesError),
        const SizedBox(height: AppSpace.s32),
        _GroupHeader(
          title: MediatorPublicCopy.sectionDistricts,
          count: c.selectedDistricts.isEmpty
              ? null
              : MediatorPublicCopy.districtsCount(c.selectedDistricts.length),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(MediatorPublicCopy.districtsHelp, style: muted),
        const SizedBox(height: AppSpace.s8),
        _districts(editable),
        if (c.hasError(AdhesionField.districts))
          const _FieldError(MediatorPublicCopy.districtsError),
        const SizedBox(height: AppSpace.s32),
        const _GroupHeader(title: MediatorPublicCopy.sectionTerms),
        const SizedBox(height: AppSpace.s12),
        for (final t in MediatorPublicCopy.terms)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpace.s8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('·  ', style: AppType.corpo),
                Expanded(child: Text(t, style: AppType.corpo)),
              ],
            ),
          ),
        const SizedBox(height: AppSpace.s4),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextAction(
            label: MediatorPublicCopy.readTerms,
            onPressed: c.termsText == null ? null : _readTerms,
          ),
        ),
        if (c.termsText != null)
          Text(
            MediatorPublicCopy.termsVersion(
              c.termsText!.version,
              c.termsText!.isDraft,
            ),
            style: AppType.registo.copyWith(color: AppColors.tintaMedia),
          ),
        if (error != null && c.phase != AdhesionPhase.confirmingDisable) ...[
          const SizedBox(height: AppSpace.s24),
          InlineNotice(
            key: ValueKey(error),
            kind: error == AdhesionError.termsOutdated
                ? NoticeKind.aviso
                : NoticeKind.erro,
            message: _errorText(error, c.isEnabled),
            actionLabel: error == AdhesionError.failed
                ? MediatorPublicCopy.retry
                : null,
            onAction: error == AdhesionError.failed && c.block == null
                ? _save
                : null,
          ),
        ],
        if (c.isEnabled) ...[
          const SizedBox(height: AppSpace.s32),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextAction(
              label: MediatorPublicCopy.disableAction,
              danger: true,
              onPressed: online && editable && !c.isSuspended ? _disable : null,
            ),
          ),
        ],
      ],
    );
  }

  /// Os 20 distritos em 2 colunas (a primeira metade à esquerda).
  Widget _districts(bool editable) {
    final all = c.allDistricts;
    final half = (all.length + 1) ~/ 2;
    Widget column(List<PublicDistrict> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final d in items)
          CheckRow(
            label: d.name,
            checked: c.isDistrictSelected(d.code),
            onChanged: editable ? (_) => c.toggleDistrict(d.code) : null,
          ),
      ],
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column(all.take(half).toList())),
        const SizedBox(width: AppSpace.s8),
        Expanded(child: column(all.skip(half).toList())),
      ],
    );
  }

  Widget _actions(bool online) {
    final enabled = c.isEnabled;
    final accepts = c.acceptsTerms;
    final label = !enabled
        ? MediatorPublicCopy.connect
        : (accepts
              ? MediatorPublicCopy.saveAndAccept
              : MediatorPublicCopy.save);
    final saving = c.phase == AdhesionPhase.saving;
    final block = c.block;
    final reason = switch (block) {
      AdhesionBlock.offline =>
        enabled
            ? MediatorPublicCopy.offlineSave
            : MediatorPublicCopy.offlineConnect,
      AdhesionBlock.suspended => MediatorPublicCopy.suspendedReason,
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        PrimaryButton(
          label: label,
          loadingLabel: enabled
              ? MediatorPublicCopy.saving
              : MediatorPublicCopy.connecting,
          loading: saving,
          principal: true,
          expand: true,
          onPressed: block == null ? _save : null,
          disabledReason: reason,
        ),
        const SizedBox(height: AppSpace.s12),
        SecondaryButton(
          label: MediatorPublicCopy.cancel,
          principal: true,
          expand: true,
          onPressed: c.canClose ? () => _close() : null,
        ),
      ],
    );
  }
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Semantics(
        liveRegion: true,
        child: Text(
          text,
          style: AppType.corpoPequeno.copyWith(color: AppColors.erro),
        ),
      ),
    );
  }
}

/// Cabeça de grupo (nível 4): `rotulo` em `tintaMedia` com a contagem, régua
/// `fino` por baixo. Os grupos desta folha não são secções de página.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title, this.count});

  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) {
    final style = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    return Container(
      padding: const EdgeInsets.only(bottom: AppSpace.s8),
      decoration: const BoxDecoration(
        border: Border(
          bottom: BorderSide(color: AppColors.regua, width: AppStroke.fino),
        ),
      ),
      child: Semantics(
        header: true,
        child: Text(count == null ? title : '$title · $count', style: style),
      ),
    );
  }
}
