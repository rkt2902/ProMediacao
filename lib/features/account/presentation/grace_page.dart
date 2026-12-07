import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../application/account_deletion_handoff.dart';
import '../application/grace_controller.dart';
import '../domain/account_deletion_models.dart';
import 'account_copy.dart';
import 'deletion_widgets.dart';

/// Ecrã 3 da 007a, a carência: "A sua conta vai ser apagada a {data}". Uma
/// conta em apagamento só vê este ecrã (o router leva aqui qualquer
/// endereço). A data é fixa, sem contagem decrescente; "Cancelar o
/// apagamento" é a ação principal, sem diálogo.
class GracePage extends StatefulWidget {
  const GracePage({super.key, this.controller});

  /// Para testes: um controlador já criado (a página não o descarta).
  final GraceController? controller;

  @override
  State<GracePage> createState() => _GracePageState();
}

class _GracePageState extends State<GracePage> {
  GraceController? _c;
  bool _owns = false;

  GraceController get c => _c!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final services = AppScope.of(context);
    _c =
        widget.controller ??
        GraceController(
          services.accountDeletion,
          services.connectivity,
          services.session,
          services.accountDeletionHandoff,
        );
    _owns = widget.controller == null;
    if (_owns) c.start();
  }

  @override
  void dispose() {
    if (_owns) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) => PageFrame(
        tabLabel: AccountCopy.graceTab,
        maxWidth: AppSize.larguraLeitura,
        // Sem sino: na carência não há notificações nem outras páginas.
        onSignOut: services.session.signOut,
        banner: OfflineBar(
          visible: !services.connectivity.online,
          message: AccountCopy.graceOfflineBar,
        ),
        colophon: const SessionColophon(),
        child: Padding(
          padding: const EdgeInsets.only(top: PageFrame.contentTop),
          child: _body(context),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    switch (c.load) {
      case GraceLoad.loading:
        // O ecrã só abre com o estado do servidor (papel vazio).
        return const SizedBox.shrink();
      case GraceLoad.error:
        return InlineNotice(
          kind: NoticeKind.erro,
          message: AccountCopy.graceLoadError,
          actions: Padding(
            padding: const EdgeInsets.only(top: AppSpace.s12),
            child: SecondaryButton(
              label: AccountCopy.tryAgain,
              icon: Icons.refresh,
              onPressed: c.online ? c.retry : null,
            ),
          ),
        );
      case GraceLoad.ready:
        return _ready(context, c.deletion!);
    }
  }

  Widget _ready(BuildContext context, AccountDeletion d) {
    final bp = AppBreakpoints.fromContext(context);
    final compact = bp == Breakpoint.compacto;
    final online = c.online;
    final scheduled = nbDate(d.scheduledFor);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: true,
          child: Semantics(
            header: true,
            label: AccountCopy.graceTitle(spokenDate(d.scheduledFor)),
            excludeSemantics: true,
            child: Text(
              AccountCopy.graceTitle(scheduled),
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        if (d.email.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s8),
          Text(
            d.email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s4),
        Text(
          AccountCopy.graceRecord(
            AppDates.dateTimeUnbroken(d.requestedAt),
            AppDates.dateTimeUnbroken(d.scheduledFor),
          ),
          style: AppType.registo.copyWith(color: AppColors.tintaMedia),
        ),
        if (c.arrival != null) ...[
          const SizedBox(height: AppSpace.s32),
          c.arrival == GraceArrival.requested
              ? const InlineNotice(
                  message: AccountCopy.arrivedRequested,
                  detail: AccountCopy.arrivedRequestedDetail,
                  icon: Icons.check_circle_outline,
                )
              : const InlineNotice(
                  message: AccountCopy.arrivedAlready,
                  icon: Icons.check_circle_outline,
                ),
        ],
        if (c.emailFailed) ...[
          SizedBox(height: c.arrival != null ? AppSpace.s16 : AppSpace.s32),
          InlineNotice(
            kind: NoticeKind.aviso,
            message: AccountCopy.emailFailed,
            detail: AccountCopy.emailFailedDetail(scheduled),
          ),
        ],
        const SizedBox(height: AppSpace.s32),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SizedBox(
            width: compact ? double.infinity : AppSize.larguraFormulario,
            // A consequência fica colada ao botão, à largura dele.
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                PrimaryButton(
                  label: AccountCopy.cancelDeletion,
                  loadingLabel: AccountCopy.cancelling,
                  loading: c.cancelling,
                  principal: true,
                  expand: true,
                  onPressed: online ? c.cancel : null,
                  disabledReason: online ? null : AccountCopy.cancelOffline,
                ),
                const SizedBox(height: AppSpace.s8),
                Text(
                  AccountCopy.cancelHint,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (c.cancelError) ...[
          const SizedBox(height: AppSpace.s16),
          const InlineNotice(
            kind: NoticeKind.erro,
            message: AccountCopy.cancelError,
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        SectionHeader(
          title: AccountCopy.doneTitle,
          count: AppDates.dateTimeUnbroken(d.requestedAt),
        ),
        const SizedBox(height: AppSpace.s16),
        RuledList(
          children: [
            if (d.officesWithdrawn > 0)
              DeletionIconRow(
                icon: Icons.check_circle,
                iconColor: AppColors.tinta,
                iconSize: AppSize.icone,
                text: AccountCopy.doneOffices(d.officesWithdrawn),
              ),
            if (d.publicRequestsCancelled > 0)
              const DeletionIconRow(
                icon: Icons.check_circle,
                iconColor: AppColors.tinta,
                iconSize: AppSize.icone,
                text: AccountCopy.donePublic,
              ),
            const DeletionIconRow(
              icon: Icons.check_circle,
              iconColor: AppColors.tinta,
              iconSize: AppSize.icone,
              text: AccountCopy.doneSessions,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s48),
        SectionHeader(title: AccountCopy.nextTitle, count: 'a $scheduled'),
        const SizedBox(height: AppSpace.s16),
        RuledList(
          children: [
            DeletionIconRow(
              icon: Icons.schedule,
              iconSize: AppSize.icone,
              text: AccountCopy.nextErased(d.files, d.requests),
            ),
            const DeletionIconRow(
              icon: Icons.schedule,
              iconSize: AppSize.icone,
              text: AccountCopy.nextEmail,
            ),
            const DeletionIconRow(
              icon: Icons.schedule,
              iconSize: AppSize.icone,
              text: AccountCopy.nextKept,
            ),
          ],
        ),
        const SizedBox(height: AppSpace.s32),
        Text(
          AccountCopy.graceNote,
          style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );
  }
}
