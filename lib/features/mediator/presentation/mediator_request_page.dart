import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../notifications/presentation/mediator_frame.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/application/request_detail_controller.dart';
import '../../requests/application/responses_view_controller.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import '../data/file_url_opener.dart';
import 'mediator_copy.dart';
import 'request_copy.dart';
import 'request_parts.dart';
import 'request_responses.dart';
import 'review_screen.dart';

/// Pedido aberto, só leitura (03-design.md, ecrã 3b e 003 ecrã 3). Etapa 1:
/// o progresso ("Ainda não enviado"); etapa 2+: as respostas do cliente com
/// "Abrir" e "Descarregar" por URL assinada de 60 s. [clientId] é o do
/// regresso à ficha (o do pedido tem prioridade quando a página abre por uma
/// notificação).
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
  FileOpenController? _files;
  late final FileUrlOpener _opener = widget.opener ?? platformFileUrlOpener();

  /// Ficheiros cuja última ação foi "Descarregar" (para dizer qual das duas
  /// ações está "A preparar…").
  final Set<String> _downloading = {};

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
    _files = FileOpenController(
      services.mediatorFileUrls,
      services.connectivity,
      now: widget.now,
    );
  }

  @override
  void dispose() {
    _controller?.dispose();
    _responses?.dispose();
    _files?.dispose();
    super.dispose();
  }

  /// "Abrir" / "Descarregar": o separador abre-se já no toque (o gesto
  /// acaba depois de esperar pela função) e recebe a URL de 60 s, que não se
  /// guarda; se falhar, fecha-se.
  Future<void> _onFile(ResponseFile file, {required bool download}) async {
    final target = _opener.prepare(download: download);
    if (download) {
      _downloading.add(file.linkId);
    } else {
      _downloading.remove(file.linkId);
    }
    final signed = await _files!.open(file, download: download);
    if (signed == null) {
      target.cancel();
    } else {
      target.go(signed.url);
    }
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
        if (c.load == RequestDetailLoad.ready &&
            detail != null &&
            detail.stage != RequestStage.created) {
          // Etapas 2 a 4: revisão dos documentos (004a, tarefa 4).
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
              RequestDetailLoad.ready => _Reading(
                detail: detail!,
                responses: _responses!,
                files: _files!,
                online: online,
                onFile: _onFile,
                isDownloading: _downloading.contains,
                currentUserName: session.session?.fullName,
              ),
            },
          ),
        );
      },
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading({
    required this.detail,
    required this.responses,
    required this.files,
    required this.online,
    required this.onFile,
    required this.isDownloading,
    required this.currentUserName,
  });

  final RequestDetail detail;
  final ResponsesViewController responses;
  final FileOpenController files;
  final bool online;
  final void Function(ResponseFile file, {required bool download}) onFile;
  final bool Function(String linkId) isDownloading;
  final String? currentUserName;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final d = detail;
    final notes = [
      if (d.allowPolicyConditions) RequestCopy.policyNoteReading,
      ?d.typeNote,
    ];
    final dates = d.stageDates;
    final sent = d.stage.number >= RequestStage.documentsSent.number;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(d.typeName, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          RequestCopy.forClient(d.clientName),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s8),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(RequestCopy.createdBy(d.authorName), style: muted),
            Text(AppDates.dateTime(d.createdAt), style: AppType.registo),
            TagLabel(
              d.origin == RequestOrigin.mediador
                  ? RequestCopy.originMediator
                  : RequestCopy.originClient,
            ),
            if (d.allowPolicyConditions)
              const TagLabel(RequestCopy.policyConditions),
          ],
        ),
        const SizedBox(height: AppSpace.s16),
        Wrap(
          spacing: AppSpace.s12,
          runSpacing: AppSpace.s8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            StageTrack(
              stage: d.stage.number,
              label:
                  'Etapa ${d.stage.number} de 4: ${RequestCopy.stageLong(d.stage)}',
              semanticsLabel:
                  'Etapa ${d.stage.number} de 4: ${RequestCopy.stageLong(d.stage)}',
            ),
            if (sent && d.documentsSentAt != null)
              Text(
                RequestCopy.sentOn(d.documentsSentAt!),
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
        if (!sent) ...[
          const SizedBox(height: AppSpace.s32),
          RequestNotSent(responses: responses),
        ],
        if (d.message != null) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: d.authorName == null || d.authorName == currentUserName
                ? RequestCopy.ownMessage
                : RequestCopy.messageFrom(d.authorName),
            text: d.message!,
            dateLabel: AppDates.dateTime(d.createdAt),
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        if (sent) ...[
          RequestResponses(
            detail: d,
            responses: responses,
            files: files,
            online: online,
            onFile: onFile,
            isDownloading: isDownloading,
          ),
        ] else ...[
          SectionHeader(
            title: RequestCopy.requestedList,
            count: RequestCopy.counts(d.documentCount, d.dataCount),
          ),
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
        ],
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
        Text(
          sent ? RequestCopy.responsesFooter : RequestCopy.readOnly,
          style: muted,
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
