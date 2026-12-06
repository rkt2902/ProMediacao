import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../requests/application/premium_confirm_controller.dart';
import '../../requests/application/refuse_request_controller.dart';
import '../../requests/application/request_detail_controller.dart';
import '../../requests/application/responses_view_controller.dart';
import '../../requests/domain/request_models.dart';
import '../data/file_url_opener.dart';
import 'mediator_copy.dart';
import 'premium_confirm_section.dart';
import 'request_copy.dart';
import 'request_head.dart';
import 'request_parts.dart';
import 'request_responses.dart';
import 'review_screen.dart';

/// Pedido aberto do mediador. Etapa 1: o progresso ("Ainda não enviado",
/// 003). Etapas 2 a 4: a revisão dos documentos ([ReviewScreen], 004a,
/// 03-design ecrã 1). [clientId] é o do regresso à ficha (o do pedido tem
/// prioridade quando a página abre por uma notificação).
class MediatorRequestPage extends StatefulWidget {
  const MediatorRequestPage({
    super.key,
    required this.clientId,
    required this.requestId,
    this.opener,
    this.now,
  });

  final String clientId;
  final String requestId;

  /// Onde vão parar as URL assinadas (a web abre um separador; os testes
  /// trocam-no).
  final FileUrlOpener? opener;

  /// Relógio das URL de 60 s (os testes trocam-no).
  final DateTime Function()? now;

  @override
  State<MediatorRequestPage> createState() => _MediatorRequestPageState();
}

class _MediatorRequestPageState extends State<MediatorRequestPage> {
  RequestDetailController? _controller;
  ResponsesViewController? _responses;

  // 006b: só nos pedidos do cliente (pode ter nascido de uma escolha).
  PremiumConfirmController? _premium;
  RefuseRequestController? _refuse;

  RequestDetailController get c => _controller!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    final services = AppScope.of(context);
    _controller = RequestDetailController(
      services.requests,
      services.connectivity,
      requestId: widget.requestId,
    )..start();
    _responses = ResponsesViewController(
      services.responses,
      services.connectivity,
      requestId: widget.requestId,
    )..start();
  }

  /// Cria as secções da escolha quando se sabe que o pedido é do cliente.
  void _ensureChosenControllers(RequestDetail d) {
    if (_premium != null || d.origin != RequestOrigin.cliente) return;
    final s = AppScope.of(context);
    _premium = PremiumConfirmController(
      s.officeOffers,
      s.connectivity,
      requestId: widget.requestId,
    )..start();
    _refuse = RefuseRequestController(
      s.officeOffers,
      s.connectivity,
      requestId: widget.requestId,
    )..start();
  }

  @override
  void dispose() {
    _premium?.dispose();
    _refuse?.dispose();
    _controller?.dispose();
    _responses?.dispose();
    super.dispose();
  }

  void _toFile() {
    final id = c.detail?.clientId ?? widget.clientId;
    goTo(context, AppRoutes.mediatorClient(id));
  }

  void _toClients() => goTo(context, AppRoutes.mediator);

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
        final session = services.session;
        final detail = c.detail;
        if (c.load == RequestDetailLoad.ready && detail != null) {
          _ensureChosenControllers(detail);
        }
        if (c.load == RequestDetailLoad.ready &&
            detail != null &&
            detail.stage != RequestStage.created) {
          return ReviewScreen(
            key: const ValueKey('review-screen'),
            clientId: widget.clientId,
            requestId: widget.requestId,
            opener: widget.opener,
            now: widget.now,
          );
        }
        return MediatorFrame(
          tabLabel: session.session?.officeName ?? MediatorCopy.fallbackOffice,
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          maxWidth: AppSize.larguraLeitura,
          backLabel: detail?.clientName.isNotEmpty == true
              ? detail!.clientName
              : RequestCopy.backFallback,
          onBack: _toFile,
          banner: OfflineBar(visible: !online),
          colophon: const SessionColophon(),
          child: Padding(
            padding: const EdgeInsets.only(top: PageFrame.contentTop),
            child: switch (c.load) {
              RequestDetailLoad.loading => const _Skeleton(),
              RequestDetailLoad.error => InlineNotice(
                kind: NoticeKind.erro,
                message: RequestCopy.requestError,
                actionLabel: RequestCopy.retry,
                onAction: online ? c.start : null,
              ),
              RequestDetailLoad.notFound => NoAccessBlock(onBack: _toClients),
              RequestDetailLoad.ready => _NotSent(
                detail: detail!,
                responses: _responses!,
                currentUserName: session.session?.fullName,
                premium: _premium,
                refuse: _refuse,
              ),
            },
          ),
        );
      },
    );
  }
}

/// Etapa 1: cabeça, o progresso do cliente e a lista pedida (só leitura).
class _NotSent extends StatelessWidget {
  const _NotSent({
    required this.detail,
    required this.responses,
    required this.currentUserName,
    this.premium,
    this.refuse,
  });

  final RequestDetail detail;
  final ResponsesViewController responses;
  final String? currentUserName;

  /// Pedido nascido de uma escolha (006b).
  final PremiumConfirmController? premium;
  final RefuseRequestController? refuse;

  Widget _note(RequestDetail d) => MessageNote(
    label: RequestCopy.noteLabel(d, currentUserName),
    text: d.message!,
    dateLabel: AppDates.dateTime(d.createdAt),
  );

  @override
  Widget build(BuildContext context) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final d = detail;
    final notes = [
      if (d.allowPolicyConditions) RequestCopy.policyNoteReading,
      ?d.typeNote,
    ];
    final dates = d.stageDates;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RequestHead(detail: d),
        const SizedBox(height: AppSpace.s32),
        if (premium != null) ...[
          // Recusado (agora ou antes): já não há prémio a confirmar.
          ListenableBuilder(
            listenable: refuse ?? premium!,
            builder: (context, _) => refuse?.refused == true
                ? const SizedBox.shrink()
                : PremiumConfirmSection(controller: premium!),
          ),
          PublicOriginSection(controller: premium!),
        ],
        // Pedido do cliente: a nota vem antes do trabalho (render do gate 2).
        if (d.origin == RequestOrigin.cliente && d.message != null) ...[
          _note(d),
          const SizedBox(height: AppSpace.s32),
        ],
        RequestNotSent(responses: responses),
        if (d.origin != RequestOrigin.cliente && d.message != null) ...[
          const SizedBox(height: AppSpace.s32),
          _note(d),
        ],
        const SizedBox(height: AppSpace.s48),
        SectionHeader(
          title: RequestCopy.requestedList,
          count: RequestCopy.counts(d.documentCount, d.dataCount),
        ),
        if (d.origin == RequestOrigin.cliente) ...[
          const SizedBox(height: AppSpace.s12),
          Text(
            RequestCopy.clientListNote(d.typeName),
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
        const SizedBox(height: AppSpace.s24),
        RequestSheet(
          notes: notes,
          items: [
            for (final i in d.items)
              RequestItemRow(
                key: ValueKey(i.id),
                kind: i.kind == ItemKind.document
                    ? RequestItemKind.documento
                    : RequestItemKind.dado,
                text: i.label,
                free: i.source == ItemSource.free,
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s48),
        const SectionHeader(title: RequestCopy.stages),
        const SizedBox(height: AppSpace.s24),
        StageStrip(
          current: d.stage.number,
          steps: [
            for (var i = 0; i < kStageCount; i++)
              StageStripStep(
                name: RequestCopy.stageNames[i],
                date: dates[i] == null ? null : AppDates.date(dates[i]!),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s24),
        Text(RequestCopy.readOnly, style: muted),
        if (premium != null && refuse != null)
          ListenableBuilder(
            listenable: premium!,
            builder: (context, _) => premium!.load == PremiumLoad.ready
                ? Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s48),
                    child: RefuseBlock(controller: refuse!),
                  )
                : const SizedBox.shrink(),
          ),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }
}

/// Skeleton com a forma do pedido: título, faixa e itens.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [SkeletonRows(count: 7)],
    );
  }
}
