import 'dart:async';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';
import '../../../core/format/sizes.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../client_requests/presentation/file_row.dart';
import '../../client_requests/presentation/respond_copy.dart';
import '../../client_requests/presentation/response_item.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/application/premium_confirm_controller.dart';
import '../../requests/application/refuse_request_controller.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import '../application/reading_session.dart';
import '../application/review_controller.dart';
import '../data/file_url_opener.dart';
import '../domain/review_failure.dart';
import '../domain/review_models.dart';
import 'request_copy.dart';
import 'request_head.dart';
import 'request_parts.dart';
import 'premium_confirm_section.dart';
import 'review_item.dart';
import 'sheet_copy.dart';
import 'sheet_frame.dart';

enum _LastAction { accept, reopen, stage }

/// Pedido do mediador nas etapas 2 a 4 (03-design, ecrã 1): revisão dos
/// documentos, leitura por ficheiro, ação principal por estado e, em largo,
/// a margem fixa com a revisão e a ficha.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.clientId,
    required this.requestId,
    this.opener,
    this.now,
    this.premium,
    this.refuse,
  });

  final String clientId;
  final String requestId;
  final FileUrlOpener? opener;
  final DateTime Function()? now;

  /// Pedido nascido de uma escolha (006b): confirmar o prémio, pedido
  /// público e recusar (os controladores são da página que o abre).
  final PremiumConfirmController? premium;
  final RefuseRequestController? refuse;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  ReviewController? _review;
  FileOpenController? _files;
  ReadingSession? _reading;
  late final FileUrlOpener _opener = widget.opener ?? platformFileUrlOpener();
  final Set<String> _downloading = {};
  final Map<String, GlobalKey> _itemKeys = {};
  final Map<String, FocusNode> _itemNodes = {};
  final GlobalKey _noticeKey = GlobalKey();
  _LastAction? _last;
  AppServices? _services;

  ReviewController get c => _review!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_review != null) return;
    final s = AppScope.of(context);
    _services = s;
    _reading = s.readingHub.acquire(widget.requestId);
    _review = ReviewController(
      requestId: widget.requestId,
      requests: s.requests,
      responses: s.responses,
      review: s.review,
      form: s.form,
      connectivity: s.connectivity,
      reading: _reading,
    )..start();
    _files = FileOpenController(
      s.mediatorFileUrls,
      s.connectivity,
      now: widget.now,
    );
  }

  @override
  void dispose() {
    _review?.dispose();
    _files?.dispose();
    for (final n in _itemNodes.values) {
      n.dispose();
    }
    _services?.readingHub.release(widget.requestId);
    super.dispose();
  }

  GlobalKey _keyOf(String id) => _itemKeys.putIfAbsent(id, GlobalKey.new);
  FocusNode _nodeOf(String id) =>
      _itemNodes.putIfAbsent(id, () => FocusNode(debugLabel: 'item-$id'));

  Future<void> _goTo(String id) async {
    final ctx = _keyOf(id).currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: AppMotion.resolve(context, AppMotion.lento),
      curve: AppMotion.mudar,
      alignment: 0.1,
    );
    _nodeOf(id).requestFocus();
  }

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

  void _toClients() => goTo(context, AppRoutes.mediator);

  void _toRequestFile() {
    final id = c.detail?.clientId ?? widget.clientId;
    goTo(context, AppRoutes.mediatorClient(id));
  }

  void _openForm() =>
      goTo(context, AppRoutes.mediatorForm(widget.clientId, widget.requestId));

  // ---- Ações com confirmação -------------------------------------------------

  String _failText(ReviewFailure f, String fallback) {
    if (f.kind == ReviewFailureKind.reviewChanged ||
        f.kind == ReviewFailureKind.nothingToSend) {
      return 'Os itens mudaram entretanto. A lista foi atualizada: reveja-a '
          'e tente de novo.';
    }
    return SheetCopy.failure(f, fallback: fallback);
  }

  Future<void> _acceptAll() async {
    c.clearNotice();
    _last = _LastAction.accept;
    final n = c.acceptableIds.length;
    await showActionSheet(
      context,
      title: SheetCopy.acceptAllTitle(n),
      message: SheetCopy.acceptAllBody,
      confirmLabel: SheetCopy.acceptAllConfirm,
      loadingLabel: 'A aceitar…',
      action: () async {
        final f = await c.acceptAll();
        return f == null ? null : _failText(f, SheetCopy.acceptFailed);
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _sendReopen() async {
    c.clearNotice();
    _last = _LastAction.reopen;
    final n = c.reopenPendingCount;
    await showActionSheet(
      context,
      title: SheetCopy.sendReopenTitle(n, c.detail?.clientName ?? ''),
      message: SheetCopy.sendReopenBody,
      confirmLabel: SheetCopy.sendReopenConfirm,
      loadingLabel: 'A pedir…',
      action: () async {
        final f = await c.sendReopen();
        return f == null ? null : _failText(f, SheetCopy.reopenFailed);
      },
    );
    if (mounted) setState(() {});
  }

  Future<void> _startReview() async {
    c.clearNotice();
    _last = _LastAction.stage;
    await c.startReview();
    _showNotice();
  }

  Future<void> _markSent() async {
    c.clearNotice();
    _last = _LastAction.stage;
    final ok = await showActionSheet(
      context,
      title: SheetCopy.markSentTitle,
      message: SheetCopy.markSentBody,
      confirmLabel: SheetCopy.markSentConfirm,
      loadingLabel: 'A marcar…',
      action: () async {
        final f = await c.markSentToInsurers();
        return f == null ? null : _failText(f, SheetCopy.stageFailed);
      },
    );
    if (ok) _showNotice();
  }

  /// Aviso na página que nasce de uma ação feita lá em baixo: trazido à
  /// vista (regra "Feedback e estados").
  void _showNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _noticeKey.currentContext;
      if (!mounted || ctx == null) return;
      Scrollable.ensureVisible(
        ctx,
        duration: AppMotion.resolve(context, AppMotion.lento),
        curve: AppMotion.mudar,
      );
    });
  }

  void _retryLast() {
    switch (_last) {
      case _LastAction.accept:
        _acceptAll();
      case _LastAction.reopen:
        _sendReopen();
      case _LastAction.stage:
        c.stage == RequestStage.inReview ? _markSent() : _startReview();
      case null:
        c.clearNotice();
    }
  }

  // ---- Construção -----------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        _files!,
        _reading!,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        final detail = c.detail;
        final ready = c.load == ReviewLoad.ready && detail != null;
        final wide = AppBreakpoints.fromContext(context) == Breakpoint.largo;
        return SheetFrame(
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: detail?.clientName.isNotEmpty == true
              ? detail!.clientName
              : RequestCopy.backFallback,
          onBack: _toRequestFile,
          banner: OfflineBar(
            visible: !online,
            message: SheetCopy.offlineReview,
          ),
          leftWidth: AppSize.larguraLeitura,
          panelWidth:
              AppSize.larguraLista - AppSize.larguraLeitura - AppSpace.s48,
          content: switch (c.load) {
            ReviewLoad.loading => const _Skeleton(),
            ReviewLoad.error => InlineNotice(
              kind: NoticeKind.erro,
              message: SheetCopy.openError,
              actionLabel: SheetCopy.retry,
              onAction: online ? c.start : null,
            ),
            ReviewLoad.noAccess => NoAccessBlock(onBack: _toClients),
            ReviewLoad.ready => _content(context, detail!, online, wide),
          },
          panel: ready && wide ? _margin(context, detail, online) : null,
          bottomBar: ready && !wide ? _bar(context, online) : null,
        );
      },
    );
  }

  Widget _content(
    BuildContext context,
    RequestDetail d,
    bool online,
    bool wide,
  ) {
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final exported = c.lastExport;
    final dates = d.stageDates;
    final reviewable = d.stage != RequestStage.created;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RequestHead(
          detail: d,
          exportedLine: exported == null || d.stage.number < 3
              ? null
              : SheetCopy.exportedIn(exported.exportedAt),
        ),
        ..._notices(d),
        if (widget.premium != null) ...[
          const SizedBox(height: AppSpace.s32),
          ChosenTopSections(premium: widget.premium!, refuse: widget.refuse),
        ],
        if (d.message != null) ...[
          const SizedBox(height: AppSpace.s32),
          MessageNote(
            label: RequestCopy.noteLabel(
              d,
              AppScope.of(context).session.session?.fullName,
            ),
            text: d.message!,
            dateLabel: AppDates.dateTime(d.createdAt),
          ),
        ],
        const SizedBox(height: AppSpace.s48),
        if (reviewable) ..._reviewSection(context, d, online),
        if (!wide) ...[
          const SizedBox(height: AppSpace.s48),
          SectionHeader(title: SheetCopy.sectionFormTitle),
          const SizedBox(height: AppSpace.s24),
          _formBlock(context, online),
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
        if (!c.hasReview) ...[
          const SizedBox(height: AppSpace.s24),
          Text(RequestCopy.responsesFooter, style: muted),
        ],
        if (widget.premium != null && widget.refuse != null && d.stage.isOpen)
          ChosenRefuseSection(premium: widget.premium!, refuse: widget.refuse!),
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  List<Widget> _notices(RequestDetail d) {
    final n = c.notice;
    final f = c.actionFailure;
    Widget wrap(Widget w) => Padding(
      key: _noticeKey,
      padding: const EdgeInsets.only(top: AppSpace.s32),
      child: w,
    );
    if (n != null) {
      final (String msg, String detail) = switch (n.kind) {
        ReviewNoticeKind.movedToReview => (
          SheetCopy.movedToReview(n.at ?? DateTime.now()),
          SheetCopy.movedToReviewDetail,
        ),
        ReviewNoticeKind.sentToInsurers => (
          SheetCopy.sentToInsurers(n.at ?? DateTime.now()),
          SheetCopy.sentToInsurersDetail,
        ),
        ReviewNoticeKind.reopenSent => (
          SheetCopy.reopenSent(n.count),
          SheetCopy.reopenSentDetail,
        ),
        ReviewNoticeKind.stageChanged => (
          SheetCopy.stageChanged,
          SheetCopy.stageChangedDetail,
        ),
      };
      return [wrap(InlineNotice(message: msg, detail: detail))];
    }
    if (f != null) {
      final fallback = switch (_last) {
        _LastAction.accept => SheetCopy.acceptFailed,
        _LastAction.reopen => SheetCopy.reopenFailed,
        _ => SheetCopy.stageFailed,
      };
      return [
        wrap(
          InlineNotice(
            kind: NoticeKind.erro,
            message: _failText(f, fallback),
            actionLabel: SheetCopy.retry,
            onAction: c.online ? _retryLast : null,
          ),
        ),
      ];
    }
    return const [];
  }

  List<Widget> _reviewSection(
    BuildContext context,
    RequestDetail d,
    bool online,
  ) {
    final docs = [
      for (final i in c.items)
        if (i.kind == ItemKind.document) i,
    ];
    final data = [
      for (final i in c.items)
        if (i.kind == ItemKind.data) i,
    ];
    final cond = c.conditions;
    final fileCount =
        [
          for (final r in [
            ...c.items.map((i) => c.responseOf(i.requestItemId)),
            cond,
          ])
            ?r,
        ].fold<int>(
          0,
          (a, r) => a + r.visibleFiles.where((f) => !f.removed).length,
        );
    final bytes =
        [
          for (final i in c.items) ?c.responseOf(i.requestItemId),
          ?cond,
        ].fold<int>(
          0,
          (a, r) =>
              a +
              r.visibleFiles
                  .where((f) => !f.removed)
                  .fold<int>(0, (b, f) => b + (f.sizeBytes ?? 0)),
        );
    final n = c.toReviewCount;
    final accept = c.acceptableIds.length;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    Widget note(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
            child: ExcludeSemantics(
              child: Icon(
                icon,
                size: AppSize.iconePequeno,
                color: AppColors.tintaMedia,
              ),
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(child: Text(text, style: muted)),
        ],
      ),
    );
    final readOnly = !c.hasReview;
    return [
      SectionHeader(
        title: SheetCopy.reviewTitle,
        count: RequestCopy.responseCounts(
          d.documentCount,
          d.dataCount,
          files: fileCount,
          bytes: bytes,
        ),
      ),
      if (!readOnly) ...[
        const SizedBox(height: AppSpace.s12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: AppSpace.s4,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                SheetCopy.toReviewSentence(n, c.reviewableCount),
                style: AppType.corpoForte,
              ),
            ),
            if (accept > 0)
              TextAction(
                label: SheetCopy.acceptPending(accept),
                icon: Icons.done_all,
                loading: c.bulkBusy,
                loadingLabel: 'A aceitar…',
                onPressed: c.canDecide ? _acceptAll : null,
              ),
          ],
        ),
      ],
      note(Icons.document_scanner_outlined, SheetCopy.readingNote),
      note(Icons.info_outline, SheetCopy.acceptNote),
      const SizedBox(height: AppSpace.s24),
      WorkSheet(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (docs.isNotEmpty || cond != null)
              _Group(
                title: RequestCopy.documentsGroup,
                count: '${docs.length}',
                items: [
                  if (cond != null) _conditionsItem(cond, online),
                  for (final i in docs) _item(i, online),
                ],
              ),
            if ((docs.isNotEmpty || cond != null) && data.isNotEmpty)
              const SizedBox(height: AppSpace.s32),
            if (data.isNotEmpty)
              _Group(
                title: RequestCopy.dataGroup,
                count: '${data.length}',
                items: [for (final i in data) _item(i, online)],
              ),
          ],
        ),
      ),
    ];
  }

  Widget _conditionsItem(ResponseRow r, bool online) {
    final shown = r.visibleFiles;
    return ResponseItem(
      key: const ValueKey('condicoes'),
      label: RequestCopy.conditionsTitle,
      itemKind: ItemKind.document,
      state: r.state,
      fileCount: shown.where((f) => !f.removed).length,
      mode: ResponseItemMode.mediator,
      natureLabel: RequestCopy.conditionsNature,
      child: shown.isEmpty
          ? null
          : FileBox(
              children: [
                for (var i = 0; i < shown.length; i++)
                  _file(shown[i], i, online),
              ],
            ),
    );
  }

  Widget _item(ReviewItemRow i, bool online) {
    final r = c.responseOf(i.requestItemId);
    final shown = r?.visibleFiles ?? const <ResponseFile>[];
    final warned = [
      for (final f in shown)
        if (f.checkKind != null && !f.removed) f,
    ];
    Widget? mark;
    if (warned.isNotEmpty) {
      final kinds = <String>{};
      final parts = <String>[];
      for (final f in warned) {
        if (kinds.add('${f.checkKind}-${f.name}')) {
          parts.add(SheetCopy.warningFor(f.checkKind, fileName: f.name));
        }
      }
      mark = SendWarningMark(
        warning: parts.join('; '),
        at: warned.first.checkedAt,
      );
    }
    return KeyedSubtree(
      key: _keyOf(i.requestItemId),
      child: ReviewItem(
        key: ValueKey(i.requestItemId),
        review: i,
        response: r,
        canDecide: c.canDecide,
        canRequestAgain: c.canRequestAgain,
        readOnly: !c.hasReview,
        busy: c.isBusy(i.requestItemId),
        failure: c.failureOf(i.requestItemId),
        focusNode: _nodeOf(i.requestItemId),
        currentUserName: AppScope.of(context).session.session?.fullName,
        suggestedReason: c.suggestsIllegiblePhoto(i.requestItemId)
            ? SheetCopy.reasonIllegible
            : null,
        warning: mark,
        fileRows: [
          for (var k = 0; k < shown.length; k++) _file(shown[k], k, online),
        ],
        onAccept: () => c.accept(i.requestItemId),
        onUndo: () => c.undo(i.requestItemId),
        onSaveReason: (note) => c.requestAgain(i.requestItemId, note),
        onDontAsk: () => c.cancelRequest(i.requestItemId),
      ),
    );
  }

  Widget _file(ResponseFile f, int index, bool online) {
    final key = ValueKey(f.linkId);
    final files = _files!;
    if (f.removed) {
      return ReviewFileRow(
        key: key,
        name: RequestCopy.removedFile,
        isPdf: false,
        phase: FileRowPhase.removed,
        statusText: RequestCopy.removedAt(f.removedAt),
        showTopRule: index > 0,
      );
    }
    final name = f.name ?? '';
    final phase = files.phaseOf(f.linkId);
    final busy = phase == FileOpenPhase.preparing;
    final downloading = _downloading.contains(f.linkId);
    final can = online && !busy;
    final reason = online ? null : RequestCopy.noConnection;
    final open = TextAction(
      label: busy && !downloading
          ? RequestCopy.preparing
          : (phase == FileOpenPhase.expired
                ? RequestCopy.openAgain
                : RequestCopy.open),
      icon: busy && !downloading ? null : Icons.open_in_new,
      semanticsLabel: '${RequestCopy.open} $name',
      disabledReason: reason,
      onPressed: can ? () => _onFile(f, download: false) : null,
    );
    final download = TextAction(
      label: busy && downloading ? RequestCopy.preparing : RequestCopy.download,
      icon: busy && downloading ? null : Icons.download_outlined,
      semanticsLabel: '${RequestCopy.download} $name',
      disabledReason: reason,
      onPressed: can ? () => _onFile(f, download: true) : null,
    );
    final failure = files.failureOf(f.linkId);
    final (rowPhase, status) = switch (phase) {
      FileOpenPhase.expired => (FileRowPhase.expired, RequestCopy.linkExpired),
      FileOpenPhase.failed => (
        FileRowPhase.failed,
        failure == ResponseFailureKind.fileNotFound
            ? RequestCopy.fileUnavailable
            : RequestCopy.prepareFailed,
      ),
      _ => (FileRowPhase.loaded, null),
    };
    return ReviewFileRow(
      key: key,
      name: name,
      isPdf: f.isPdf,
      phase: rowPhase,
      statusText: status,
      showTopRule: index > 0,
      meta:
          '${RespondCopy.fileType(f.mimeType, f.name)}'
          '${f.sizeBytes == null ? '' : ' · ${AppSizes.bytes(f.sizeBytes!)}'}'
          ' · ${AppDates.dateTimeUnbroken(f.addedAt)}',
      actions: [open, download],
      reading: FileReadingLine(
        state: _reading!.stateOf(f.fileId),
        fileName: name,
        canReadAgain: online && c.hasReview,
        onReadAgain: () => _reading!.readAgain(f.fileId),
      ),
    );
  }

  // ---- Ação principal, barra e margem ----------------------------------------

  /// Botão principal e a razão por baixo (03-design, "Ação principal por
  /// estado").
  Widget _primaryButton({
    required bool expand,
    required bool principal,
    bool reasonEnd = false,
  }) {
    final p = c.primary;
    switch (p.kind) {
      case ReviewPrimaryKind.none:
        return const SizedBox.shrink();
      case ReviewPrimaryKind.sendReopen:
        return PrimaryButton(
          label: SheetCopy.sendReopen(p.count),
          expand: expand,
          principal: principal,
          loading: c.bulkBusy,
          onPressed: p.enabled ? _sendReopen : null,
        );
      case ReviewPrimaryKind.startReview:
        return PrimaryButton(
          label: SheetCopy.startReview,
          reasonAlignEnd: reasonEnd,
          expand: expand,
          principal: principal,
          loading: c.stageBusy,
          loadingLabel: 'A passar…',
          onPressed: p.enabled ? _startReview : null,
          disabledReason: !p.enabled && p.count > 0
              ? SheetCopy.startReviewReason(p.count)
              : null,
        );
      case ReviewPrimaryKind.openForm:
        return PrimaryButton(
          label: SheetCopy.openForm,
          icon: Icons.arrow_forward,
          expand: expand,
          principal: principal,
          onPressed: _openForm,
        );
      case ReviewPrimaryKind.markSent:
        return PrimaryButton(
          label: SheetCopy.markSent,
          expand: expand,
          principal: principal,
          loading: c.stageBusy,
          loadingLabel: 'A marcar…',
          onPressed: p.enabled ? _markSent : null,
        );
    }
  }

  Widget _bar(BuildContext context, bool online) {
    final p = c.primary;
    if (p.kind == ReviewPrimaryKind.none && !c.readOnly) {
      return const SizedBox.shrink();
    }
    if (c.readOnly) return const SizedBox.shrink();
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            SheetCopy.summaryBar(c.acceptedCount, c.reviewableCount),
            style: AppType.corpoForte,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        ItemProgress(
          total: c.reviewableCount,
          done: c.acceptedCount,
          width: AppSize.colunaEtapa,
        ),
      ],
    );
    final stageDisabled = p.kind == ReviewPrimaryKind.openForm;
    final markSentButton = stageDisabled
        ? SecondaryButton(
            label: SheetCopy.markSent,
            expand: compact,
            onPressed: null,
            disabledReason: SheetCopy.markSentReason,
          )
        : null;
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          summary,
          const SizedBox(height: AppSpace.s12),
          _primaryButton(expand: true, principal: true),
          if (markSentButton != null) ...[
            const SizedBox(height: AppSpace.s12),
            markSentButton,
          ],
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: summary),
        const SizedBox(width: AppSpace.s16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: AppSpace.s12,
              runSpacing: AppSpace.s12,
              alignment: WrapAlignment.end,
              children: [
                ?markSentButton,
                _primaryButton(expand: false, principal: true, reasonEnd: true),
              ],
            ),
          ],
        ),
      ],
    );
  }

  /// Bloco "Ficha" (margem em largo; secção em compacto e médio).
  Widget _formBlock(BuildContext context, bool online, {bool fill = false}) {
    final s = c.formStatus;
    final reading = _reading!;
    final muted = AppType.registo.copyWith(color: AppColors.tintaMedia);
    final points = s?.unresolvedCount ?? 0;
    final open = c.readOnly ? SheetCopy.openFormReadOnly : SheetCopy.openForm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (s != null)
          Text(
            SheetCopy.requiredConfirmed(s.requiredConfirmed, s.requiredTotal),
            style: AppType.corpoForte,
          ),
        if (reading.isReading || points > 0) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            reading.isReading
                ? SheetCopy.readingDocs(reading.readingCount, points)
                : SheetCopy.pointsToResolve(points),
            style: muted,
          ),
        ],
        const SizedBox(height: AppSpace.s12),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: SecondaryButton(
            label: open,
            icon: Icons.arrow_forward,
            principal: false,
            expand:
                fill ||
                AppBreakpoints.fromContext(context) == Breakpoint.compacto,
            onPressed: _openForm,
          ),
        ),
      ],
    );
  }

  Widget _margin(BuildContext context, RequestDetail d, bool online) {
    final p = c.primary;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final first = c.firstToReview;
    final more = c.toReviewCount - first.length;
    final labelStyle = AppType.rotulo.copyWith(color: AppColors.tintaMedia);
    final stage3 = d.stage == RequestStage.inReview;
    final body = Container(
      padding: const EdgeInsetsDirectional.only(start: AppSpace.s24),
      decoration: const BoxDecoration(
        border: BorderDirectional(
          start: BorderSide(color: AppColors.regua, width: AppStroke.fino),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c.reviewableCount > 0) ...[
            Semantics(
              header: true,
              child: Text(SheetCopy.marginReview, style: labelStyle),
            ),
            const SizedBox(height: AppSpace.s8),
            Semantics(
              liveRegion: true,
              child: Text(
                SheetCopy.ofTotal(c.acceptedCount, c.reviewableCount),
                style: AppType.titulo.copyWith(
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            Text(
              SheetCopy.itemsAccepted,
              style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
            ),
            const SizedBox(height: AppSpace.s12),
            ItemProgress(total: c.reviewableCount, done: c.acceptedCount),
          ],
          if (first.isNotEmpty) ...[
            const SizedBox(height: AppSpace.s24),
            Text(SheetCopy.toReviewHeader, style: labelStyle),
            for (final i in first)
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextAction(
                  label: i.label,
                  icon: Icons.chevron_right,
                  onPressed: () => _goTo(i.requestItemId),
                ),
              ),
            if (more > 0)
              Padding(
                padding: const EdgeInsets.only(top: AppSpace.s4),
                child: Text(SheetCopy.andMore(more), style: muted),
              ),
          ],
          if (p.kind != ReviewPrimaryKind.none) ...[
            const SizedBox(height: AppSpace.s24),
            _primaryButton(expand: true, principal: true),
            if (p.kind == ReviewPrimaryKind.startReview && p.enabled) ...[
              const SizedBox(height: AppSpace.s12),
              Text(SheetCopy.startReviewNote(d.typeName), style: muted),
            ],
          ],
          const SizedBox(height: AppSpace.s24),
          const AppRule(),
          const SizedBox(height: AppSpace.s24),
          Text(SheetCopy.marginForm, style: labelStyle),
          const SizedBox(height: AppSpace.s8),
          _formBlock(context, online, fill: true),
          if (stage3 && p.kind == ReviewPrimaryKind.openForm) ...[
            const SizedBox(height: AppSpace.s24),
            const AppRule(),
            const SizedBox(height: AppSpace.s24),
            Text(SheetCopy.marginStage, style: labelStyle),
            const SizedBox(height: AppSpace.s12),
            SecondaryButton(
              label: SheetCopy.markSent,
              expand: true,
              onPressed: null,
              disabledReason: SheetCopy.markSentReason,
            ),
          ],
        ],
      ),
    );
    return PanelScroll(body: body);
  }
}

/// Grupo: `rotulo` `tintaMedia` + contagem, régua `fino`, itens com réguas
/// entre eles.
class _Group extends StatelessWidget {
  const _Group({required this.title, required this.count, required this.items});

  final String title;
  final String count;
  final List<Widget> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: AppSpace.s12,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
              ),
            ),
            Text(count, style: AppType.registo),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        for (var i = 0; i < items.length; i++) ...[
          items[i],
          if (i < items.length - 1) const AppRule(),
        ],
      ],
    );
  }
}

/// Skeleton com a forma do pedido: título, cabeça, itens com quadrado 24 e
/// bloco de controlo.
class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    return LoadingPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LoadingBlock(widthFactor: 0.4, height: AppSpace.s32),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(widthFactor: 0.5, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(widthFactor: 0.7, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s48),
          for (var i = 0; i < 4; i++) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
              child: Row(
                children: [
                  LoadingBlock(width: AppSize.icone, height: AppSize.icone),
                  SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: LoadingBlock(widthFactor: 0.6, height: AppSpace.s24),
                  ),
                ],
              ),
            ),
            const LoadingBlock(height: AppSize.alvoMinimo),
            const SizedBox(height: AppSpace.s24),
            const AppRule(),
          ],
        ],
      ),
    );
  }
}
