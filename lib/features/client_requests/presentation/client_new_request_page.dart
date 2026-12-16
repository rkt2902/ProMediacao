import 'package:flutter/semantics.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/presentation/client_frame.dart';
import '../../requests/application/new_client_request_controller.dart';
import 'client_new_request_sections.dart';
import 'client_requests_copy.dart';

/// Novo pedido do cliente (005a, 03-design.md ecrã 2): escolhas à esquerda
/// (largo) ou em cima, "O que lhe vão pedir" ao lado ou por baixo, e a barra
/// fixa com "Pedir a N escritórios". "Pedido feito" só depois de o servidor
/// confirmar; a escolha mantém-se em qualquer erro.
///
/// [officeId]: escritório já escolhido (`?escritorio=`), se tiver acesso.
class ClientNewRequestPage extends StatefulWidget {
  const ClientNewRequestPage({
    super.key,
    this.officeId,
    this.fromChoice = false,
    this.typeCode,
    this.insuranceId,
  });

  final String? officeId;

  /// 008: tipo já escolhido (`?tipo=`, a partir de um seguro); só
  /// pré-escolhe (5.1, 5.3).
  final String? typeCode;

  /// 008: o seguro de onde se partiu (`?seguro=`): o regresso pela escolha
  /// volta à escolha com o mesmo tipo e seguro. Fixa-se como [fromChoice].
  final String? insuranceId;

  /// 006a: chegou pela escolha do caminho (`?via=escolha`): o regresso é
  /// "Novo pedido" (a escolha). Fixa-se no primeiro build: o regresso de
  /// "Dar acesso de novo" volta sem `via`.
  final bool fromChoice;

  @override
  State<ClientNewRequestPage> createState() => _ClientNewRequestPageState();
}

class _ClientNewRequestPageState extends State<ClientNewRequestPage> {
  NewClientRequestController? _controller;
  late bool _fromChoice = widget.fromChoice;
  late String? _typeCode = widget.typeCode;
  late String? _insuranceId = widget.insuranceId;

  NewClientRequestController get c => _controller!;

  @override
  void didUpdateWidget(ClientNewRequestPage old) {
    super.didUpdateWidget(old);
    // Fixado no primeiro build: só passa de falso a verdadeiro.
    if (widget.fromChoice) _fromChoice = true;
    _typeCode ??= widget.typeCode;
    _insuranceId ??= widget.insuranceId;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final s = AppScope.of(context);
    _controller = NewClientRequestController(
      s.requests,
      s.clientRequests,
      s.connectivity,
      s.clientRequestsHandoff,
      preselectedOfficeId: widget.officeId,
      preselectedTypeCode: widget.typeCode,
    )..start();
    _controller!.addListener(_announceReaccepted);
  }

  /// Ao voltar de "Dar acesso de novo": anuncia como ficou o escritório.
  void _announceReaccepted() {
    final r = c.takeReaccepted();
    if (r == null || !mounted) return;
    SemanticsService.sendAnnouncement(
      View.of(context),
      r.chosen
          ? NewClientRequestCopy.accessAgainAnnounce(r.officeName)
          : NewClientRequestCopy.accessAgainNotChosen(
              r.officeName,
              c.maxOffices,
            ),
      Directionality.of(context),
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  /// "Pedir…": abre a confirmação; fechá-la (véu, Esc, "Rever antes") deixa
  /// a escolha como estava.
  Future<void> _ask() async {
    if (!c.openConfirmation()) return;
    final origin = FocusManager.instance.primaryFocus;
    await showConfirmSheet<void>(
      context,
      builder: (sheet) => _ConfirmBody(
        controller: c,
        onDone: (route) {
          Navigator.of(sheet).pop();
          if (mounted) context.go(route);
        },
      ),
    );
    if (c.phase == NewClientRequestPhase.confirming) {
      c.cancelConfirmation();
      // Com a folha aberta o botão estava desativado e não aceitava o foco:
      // devolve-o ao botão de origem quando voltar a estar ativo.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && origin != null && origin.context != null) {
          origin.requestFocus();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final bp = AppBreakpoints.fromContext(context);
    return ListenableBuilder(
      listenable: Listenable.merge([c, services.connectivity]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final showBar =
            c.officesLoad != RequestsLoad.error && !c.hasNoActiveOffice;
        return ClientFrame(
          backLabel: _fromChoice
              ? NewClientRequestCopy.backToChoice
              : NewClientRequestCopy.back,
          backTo: AppRoutes.clientNewRequestBack(
            fromChoice: _fromChoice,
            typeCode: _typeCode,
            insuranceId: _insuranceId,
          ),
          offlineMessage: NewClientRequestCopy.offlineBar,
          maxWidth: bp == Breakpoint.largo
              ? AppSize.larguraLista
              : AppSize.larguraLeitura,
          bottom: showBar ? _bar(context, online) : null,
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: _content(context, bp),
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, Breakpoint bp) {
    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              NewClientRequestCopy.title,
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              NewClientRequestCopy.intro,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
      ],
    );

    final Widget body;
    if (c.officesLoad == RequestsLoad.error) {
      body = InlineNotice(
        kind: NoticeKind.erro,
        message: NewClientRequestCopy.officesError,
        actionLabel: NewClientRequestCopy.retry,
        onAction: c.retry,
      );
    } else if (c.hasNoActiveOffice) {
      body = _NoActiveOffice(controller: c);
    } else {
      body = _form(context, bp);
    }

    final limited = c.block == NewClientRequestBlock.dailyLimit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        if (limited) ...[
          const SizedBox(height: AppSpace.s32),
          InlineNotice(
            kind: NoticeKind.aviso,
            message: NewClientRequestCopy.dailyLimit,
            detail: NewClientRequestCopy.dailyLimitDetail(
              c.quota?.maxSends24h ?? 5,
            ),
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        body,
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  Widget _form(BuildContext context, Breakpoint bp) {
    final wide = bp == Breakpoint.largo;
    final choices = _Choices(controller: c);
    final preview = AskedPreview(controller: c);
    return IgnorePointer(
      ignoring: !c.isEditing,
      child: wide
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: AppSize.larguraFormulario, child: choices),
                const SizedBox(width: AppSpace.s48),
                Expanded(child: preview),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                choices,
                const SizedBox(height: AppSpace.s48),
                preview,
              ],
            ),
    );
  }

  // ---- Barra fixa -----------------------------------------------------------

  Widget _bar(BuildContext context, bool online) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final types = [for (final t in c.selectedTypes) t.name];
    final offices = [for (final o in c.selectedOffices) o.officeName];
    final title = types.isEmpty
        ? NewClientRequestCopy.summaryEmpty
        : (offices.isEmpty
              ? ClientRequestsCopy.joinNames(types)
              : NewClientRequestCopy.summary(types, offices));
    final both = types.isNotEmpty && offices.isNotEmpty;
    final lists = both ? NewClientRequestCopy.lists(c.requestCount) : null;

    final block = c.block;
    final reasonText = block == null
        ? null
        : NewClientRequestCopy.blockReason(block);
    final reason = reasonText == null || reasonText.isEmpty ? null : reasonText;

    final summary = Semantics(
      container: true,
      child: AnimatedSwitcher(
        duration: AppMotion.resolve(context, AppMotion.base),
        switchInCurve: AppMotion.mudar,
        switchOutCurve: AppMotion.mudar,
        layoutBuilder: (current, previous) => Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [...previous, ?current],
        ),
        child: Semantics(
          key: ValueKey('$title|$lists'),
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: compact ? 2 : 1,
                overflow: TextOverflow.ellipsis,
                style: AppType.corpoForte,
              ),
              if (lists != null)
                Text(
                  lists,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final button = PrimaryButton(
      label: NewClientRequestCopy.ask(offices.length),
      principal: compact,
      expand: compact,
      reasonAlignEnd: !compact,
      disabledReason: reason,
      onPressed: c.canConfirm ? _ask : null,
    );

    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          summary,
          const SizedBox(height: AppSpace.s12),
          button,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: summary),
        const SizedBox(width: AppSpace.s24),
        button,
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Escolhas
// ---------------------------------------------------------------------------

class _Choices extends StatelessWidget {
  const _Choices({required this.controller});

  final NewClientRequestController controller;

  NewClientRequestController get c => controller;

  @override
  Widget build(BuildContext context) {
    final Widget types = switch (c.catalogLoad) {
      RequestsLoad.loading => const SkeletonRows(count: 8),
      RequestsLoad.error => InlineNotice(
        kind: NoticeKind.erro,
        message: NewClientRequestCopy.typesError,
        actionLabel: NewClientRequestCopy.retry,
        onAction: c.retry,
      ),
      RequestsLoad.ready => TypesChoice(controller: c),
    };
    final single = c.officesLoad == RequestsLoad.ready && c.singleOffice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        NewRequestSection(
          number: 1,
          title: NewClientRequestCopy.sectionOffices(single),
          hint: NewClientRequestCopy.officesHint(single, c.maxOffices),
          child: OfficesChoice(controller: c),
        ),
        const SizedBox(height: AppSpace.s48),
        NewRequestSection(
          number: 2,
          title: NewClientRequestCopy.sectionTypes,
          hint: NewClientRequestCopy.typesHint(c.maxTypes),
          child: types,
        ),
        if (c.catalogLoad == RequestsLoad.ready) ...[
          const SizedBox(height: AppSpace.s48),
          NewRequestSection(
            number: 3,
            title: NewClientRequestCopy.sectionNote,
            child: NoteField(controller: c),
          ),
        ],
      ],
    );
  }
}

/// Nenhum escritório com acesso: só o que falta para poder pedir.
class _NoActiveOffice extends StatelessWidget {
  const _NoActiveOffice({required this.controller});

  final NewClientRequestController controller;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            NewClientRequestCopy.noOfficeTitle,
            style: AppType.corpoForte,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSize.larguraLeitura),
            child: Text(
              NewClientRequestCopy.noOfficeBody,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
          ),
        ),
        if (controller.unavailableOffices.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s48),
          UnavailableOffices(controller: controller),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Confirmação
// ---------------------------------------------------------------------------

/// Conteúdo da folha de confirmação: a quem vai e o quê, "A pedir…" e os
/// erros dentro da folha. Fecha-se (e navega) só com a resposta do servidor.
class _ConfirmBody extends StatelessWidget {
  const _ConfirmBody({required this.controller, required this.onDone});

  final NewClientRequestController controller;
  final void Function(String route) onDone;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final connectivity = AppScope.of(context).connectivity;
    return ListenableBuilder(
      listenable: Listenable.merge([c, connectivity]),
      builder: (context, _) {
        final offices = c.askedOffices;
        final types = [for (final t in c.askedTypes) t.name];
        final single = offices.length == 1;
        final error = c.sendError;
        final retry = error == null || NewClientRequestCopy.canRetry(error);
        final String? errorText;
        if (error == null) {
          errorText = null;
        } else if (error == ClientRequestSendError.dailyLimit ||
            error == ClientRequestSendError.openLimit) {
          errorText =
              '${NewClientRequestCopy.dailyLimit} '
              '${NewClientRequestCopy.limitDetail}';
        } else {
          errorText = NewClientRequestCopy.sendError(
            error,
            officeName: c.lostOfficeName,
            online: connectivity.online,
          );
        }
        return PopScope(
          canPop: !c.sending,
          child: ConfirmSheet(
            destructive: false,
            title: NewClientRequestCopy.confirmTitle(types, [
              for (final o in offices) o.officeName,
            ]),
            message: NewClientRequestCopy.confirmIntro(
              single,
              c.note.trim().isNotEmpty,
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                RuledList(
                  children: [
                    for (final o in offices)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpace.s12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(o.officeName, style: AppType.corpoForte),
                            Text(
                              ClientRequestsCopy.joinNames(types),
                              style: AppType.corpoPequeno.copyWith(
                                color: AppColors.tintaMedia,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpace.s16),
                Text(
                  NewClientRequestCopy.confirmOutro(single, c.askedCount),
                  style: AppType.corpo,
                ),
              ],
            ),
            errorMessage: errorText,
            confirmLabel: !retry
                ? null
                : (error == null
                      ? NewClientRequestCopy.confirmAsk
                      : NewClientRequestCopy.tryAgain),
            loadingLabel: NewClientRequestCopy.asking,
            loading: c.sending,
            cancelLabel: retry
                ? NewClientRequestCopy.review
                : NewClientRequestCopy.backToRequest,
            onCancel: () => Navigator.of(context).pop(),
            onConfirm: () async {
              final result = await c.confirm();
              if (result != null) onDone(AppRoutes.afterClientRequest(result));
            },
          ),
        );
      },
    );
  }
}
