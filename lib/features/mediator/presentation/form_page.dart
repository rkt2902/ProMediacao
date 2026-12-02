import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../extraction/extraction.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/response_models.dart';
import '../application/form_controller.dart';
import '../application/reading_session.dart';
import '../application/review_controller.dart';
import '../data/file_url_opener.dart';
import '../domain/form_models.dart';
import 'coverage_table.dart';
import 'document_view.dart';
import 'export_flow.dart';
import 'field_row.dart';
import 'form_parts.dart';
import 'request_copy.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';
import 'sheet_frame.dart';

/// Ficha por blocos (03-design, ecrãs 2, 3 e 5): campos com origem e estado,
/// condições particulares, "o que falta", o documento ao lado e a exportação.
/// Em largo, a coluna da esquerda faz scroll e a margem da direita fica fixa.
class FormPage extends StatefulWidget {
  const FormPage({
    super.key,
    required this.clientId,
    required this.requestId,
    this.opener,
    this.now,
  });

  final String clientId;
  final String requestId;
  final FileUrlOpener? opener;
  final DateTime Function()? now;

  @override
  State<FormPage> createState() => _FormPageState();
}

class _ExportNotice {
  const _ExportNotice(this.at, this.fileName);
  final DateTime at;
  final String fileName;
}

class _CpResult {
  const _CpResult(this.file, this.state, this.result);
  final ResponseFile file;
  final FileReadState state;
  final ReadingResult result;
}

class _FormPageState extends State<FormPage> {
  FormController? _form;
  ReviewController? _review;
  ReadingSession? _reading;
  FileOpenController? _files;
  AppServices? _services;
  late final FileUrlOpener _opener = widget.opener ?? platformFileUrlOpener();
  final Map<String, GlobalKey> _rowKeys = {};
  final Map<String, FocusNode> _nodes = {};
  final GlobalKey _coveragesKey = GlobalKey();
  final FocusNode _coveragesFocus = FocusNode(debugLabel: 'coverages');
  final GlobalKey _noticeKey = GlobalKey();
  final ScrollController _scroll = ScrollController();
  final Map<String, String> _associated = {};
  final Set<String> _ignoredPairs = {};
  final Set<String> _openPairPicker = {};
  DocTarget? _doc;
  FocusNode? _viewOrigin;
  _ExportNotice? _exported;
  String? _exportError;

  FormController get c => _form!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_form != null) return;
    final s = AppScope.of(context);
    _services = s;
    _reading = s.readingHub.acquire(widget.requestId);
    _form = FormController(
      requestId: widget.requestId,
      requests: s.requests,
      responses: s.responses,
      form: s.form,
      rules: s.insurerRules,
      connectivity: s.connectivity,
      reading: _reading,
    )..start();
    _review = ReviewController(
      requestId: widget.requestId,
      requests: s.requests,
      responses: s.responses,
      review: s.review,
      form: s.form,
      connectivity: s.connectivity,
    )..start();
    _files = FileOpenController(
      s.mediatorFileUrls,
      s.connectivity,
      now: widget.now,
    );
  }

  @override
  void dispose() {
    _form?.dispose();
    _review?.dispose();
    _files?.dispose();
    _scroll.dispose();
    _coveragesFocus.dispose();
    for (final n in _nodes.values) {
      n.dispose();
    }
    _services?.readingHub.release(widget.requestId);
    super.dispose();
  }

  GlobalKey _keyOf(String k) => _rowKeys.putIfAbsent(k, GlobalKey.new);
  FocusNode _nodeOf(String k) =>
      _nodes.putIfAbsent(k, () => FocusNode(debugLabel: 'field-$k'));

  String _labelOf(String key) {
    if (key.startsWith('cov:')) {
      for (final cv in c.coverages) {
        if ('cov:${cv.id}' == key) {
          return coverageLabel(c.detail?.typeCode ?? '', cv.canonicalKey);
        }
      }
    }
    return c.field(key)?.label ?? key;
  }

  // ---- Navegação ---------------------------------------------------------------

  void _toRequest() => goTo(
    context,
    AppRoutes.mediatorRequest(widget.clientId, widget.requestId),
  );
  void _toClients() => goTo(context, AppRoutes.mediator);
  void _toFinalReview() => goTo(
    context,
    AppRoutes.mediatorFinalReview(widget.clientId, widget.requestId),
  );
  void _toRules() => goTo(context, AppRoutes.mediatorReadingRules);

  Future<void> _scrollTo(GlobalKey key) async {
    final ctx = key.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: AppMotion.resolve(context, AppMotion.lento),
      curve: AppMotion.mudar,
      alignment: 0.15,
    );
  }

  /// Scroll ao grupo e foco à primeira cobertura por confirmar.
  Future<void> _toCoverages({required bool focus}) async {
    await _scrollTo(_coveragesKey);
    if (focus && mounted) focusFirstUnconfirmedCoverage(_coveragesFocus);
  }

  Future<void> _goToPoint(MissingPoint p) async {
    switch (p.kind) {
      case MissingKind.readToConfirm:
        _toFinalReview();
      case MissingKind.itemNotAccepted:
        _toRequest();
      case MissingKind.coverageUnassociated:
        await _scrollTo(_coveragesKey);
      case MissingKind.coverageReadToConfirm:
        await _toCoverages(focus: true);
      default:
        final k = p.fieldKey;
        if (k == null) return;
        await _scrollTo(_keyOf(k));
        _nodeOf(k).requestFocus();
    }
  }

  // ---- Documento ao lado ----------------------------------------------------------

  ResponseFile? _responseFile(String fileId) {
    for (final r in c.snapshot?.documents ?? const <ResponseRow>[]) {
      for (final f in r.files) {
        if (f.fileId == fileId) return f;
      }
    }
    return null;
  }

  Future<void> _openFile(String fileId) async {
    final f = _responseFile(fileId);
    if (f == null) return;
    final target = _opener.prepare(download: false);
    final signed = await _files!.open(f);
    if (signed == null) {
      target.cancel();
    } else {
      target.go(signed.url);
    }
  }

  void _view(DocTarget t) {
    _viewOrigin = FocusManager.instance.primaryFocus;
    final bp = AppBreakpoints.fromContext(context);
    switch (bp) {
      case Breakpoint.largo:
        setState(() => _doc = t);
      case Breakpoint.medio:
        showSideSheet<void>(
          context,
          builder: (ctx) => ListenableBuilder(
            listenable: c,
            builder: (ctx, _) => SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpace.s24),
              child: _documentView(t, onClose: () => Navigator.of(ctx).pop()),
            ),
          ),
        );
      case Breakpoint.compacto:
        goTo(
          context,
          AppRoutes.mediatorFormDocument(
            widget.clientId,
            widget.requestId,
            t.fileId,
            fieldKey: t.fieldKey,
          ),
        );
    }
  }

  Widget _documentView(DocTarget t, {VoidCallback? onClose}) {
    final f = _responseFile(t.fileId);
    return DocumentView(
      session: _reading!,
      target: t,
      fileName: f?.name ?? c.fileName(t.fileId),
      fieldLabel: _labelOf(t.fieldKey),
      isPdf: DocumentView.isPdfFile(f),
      onOpenFile: () => _openFile(t.fileId),
      onClose: onClose,
    );
  }

  void _closeDoc() {
    setState(() => _doc = null);
    final origin = _viewOrigin;
    if (origin != null && origin.context != null && origin.canRequestFocus) {
      origin.requestFocus();
    }
  }

  // ---- Exportação ---------------------------------------------------------------

  Future<void> _export(ExportFormat format) async {
    setState(() {
      _exportError = null;
      _exported = null;
    });
    final r = await runExport(
      context,
      form: c,
      format: format,
      reviews: _review?.items ?? const [],
      exportedBy: _services!.session.session?.fullName,
    );
    if (!mounted || (r.error == null && !r.ok)) return;
    setState(() {
      if (r.ok) {
        _exported = _ExportNotice(r.at!, r.fileName!);
      } else {
        _exportError = r.error;
      }
    });
    _bringNoticeIntoView();
  }

  void _bringNoticeIntoView() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _noticeKey.currentContext != null) {
        _scrollTo(_noticeKey);
      }
    });
  }

  // ---- Condições particulares e regras ---------------------------------------------

  List<_CpResult> _cpResults() {
    final out = <_CpResult>[];
    final reading = _reading;
    if (reading == null) return out;
    for (final r in c.snapshot?.documents ?? const <ResponseRow>[]) {
      for (final f in r.visibleFiles) {
        if (f.removed) continue;
        final s = reading.stateOf(f.fileId);
        final res = s?.reading?.result;
        if (s != null &&
            res != null &&
            res.docType == 'condicoes_particulares') {
          out.add(_CpResult(f, s, res));
        }
      }
    }
    return out;
  }

  static String _fold(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  static bool _sameValue(String a, String b) {
    String n(String s) => s.toLowerCase().replaceAll(RegExp(r'[\s€]'), '');
    if (n(a) == n(b)) return true;
    double? num(String s) {
      var t = n(s);
      if (t.contains(',')) t = t.replaceAll('.', '').replaceAll(',', '.');
      return double.tryParse(t);
    }

    final x = num(a);
    final y = num(b);
    return x != null && y != null && x == y;
  }

  ({String label, int page})? _foundLabel(FormFieldRow f) {
    if (!f.hasValue) return null;
    for (final cp in _cpResults()) {
      for (final p in cp.result.unassigned) {
        if (_sameValue(p.value, f.value!)) {
          return (label: p.label, page: p.page);
        }
      }
    }
    return null;
  }

  Widget? _teachFor(FormFieldRow f) {
    if (!c.editable || f.origin != FieldOrigin.mediador) return null;
    final found = _foundLabel(f);
    if (found == null) return null;
    String? hadRead;
    for (final cand in f.candidates) {
      if (cand.origin == FieldOrigin.documento && cand.label != null) {
        hadRead = cand.label;
        break;
      }
    }
    if (hadRead != null && _fold(hadRead) == _fold(found.label)) return null;
    return _teachBox(
      foundLabel: found.label,
      hadRead: hadRead,
      page: found.page,
      targetKind: 'campo',
      targetKey: f.fieldKey,
      targetName: f.label,
      busyKey: f.fieldKey,
    );
  }

  Widget _teachBox({
    required String foundLabel,
    required String targetKind,
    required String targetKey,
    required String targetName,
    required String busyKey,
    String? hadRead,
    int? page,
  }) {
    OfficeRule? existing;
    for (final r in c.officeRules) {
      if (r.insurerKey == c.insurerKey &&
          r.insuranceTypeCode == c.detail?.typeCode &&
          r.targetKind == targetKind &&
          r.targetKey == targetKey &&
          _fold(r.sourceLabel) == _fold(foundLabel)) {
        existing = r;
      }
    }
    final insurer = insurerName(c.insurerKey);
    final type = c.detail?.typeName ?? '';
    final failure = c.failureOf('rule:$targetKey');
    return TeachRule(
      foundLabel: foundLabel,
      hadRead: hadRead,
      page: page,
      saved: existing != null,
      canSave: c.insurerKey != null && c.canConfirm,
      busy:
          c.isBusy('rule:$targetKey') ||
          (existing != null && c.isBusy('rule-del:${existing.ruleId}')),
      errorText: failure == null
          ? null
          : SheetCopy.failure(failure, fallback: SheetCopy.ruleSaveFailed),
      savedText: SheetCopy.ruleSavedBody(insurer, type, foundLabel, targetName),
      onSave: () => c.saveRule(
        sourceLabel: foundLabel,
        targetKind: targetKind,
        targetKey: targetKey,
      ),
      onDelete: existing == null ? null : () => c.deleteRule(existing!.ruleId),
    );
  }

  Widget? _coverageRule(FormCoverage cov) {
    final read = cov.readLabel;
    final key = cov.canonicalKey;
    if (!c.editable ||
        read == null ||
        key == null ||
        cov.status != CoverageStatus.confirmado) {
      return null;
    }
    if (canonicalCoverageKey(read, c.detail?.typeCode) == key) return null;
    return _teachBox(
      foundLabel: read,
      page: cov.page,
      targetKind: 'cobertura',
      targetKey: key,
      targetName: coverageLabel(c.detail?.typeCode ?? '', key),
      busyKey: key,
    );
  }

  // ---- Construção -----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        _reading!,
        _files!,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        final d = c.detail;
        final ready = c.load == FormLoad.ready && d != null;
        final wide = AppBreakpoints.fromContext(context) == Breakpoint.largo;
        return CallbackShortcuts(
          bindings: {
            if (_doc != null)
              const SingleActivator(LogicalKeyboardKey.escape): _closeDoc,
          },
          child: SheetFrame(
            accountName: accountNameFor(session.session),
            onSignOut: session.signOut,
            backLabel: d == null
                ? RequestCopy.backFallback
                : SheetCopy.backToRequest(d.typeName, d.clientName),
            onBack: _toRequest,
            banner: OfflineBar(
              visible: !online,
              message: SheetCopy.offlineForm,
            ),
            leftController: _scroll,
            leftWidth:
                AppSize.larguraLista - AppSize.folhaLateral - AppSpace.s48,
            panelWidth: AppSize.folhaLateral,
            columnWidth: AppSize.larguraLeitura,
            content: switch (c.load) {
              FormLoad.loading => const _FormSkeleton(),
              FormLoad.error => InlineNotice(
                kind: NoticeKind.erro,
                message: SheetCopy.formOpenError,
                actionLabel: SheetCopy.retry,
                onAction: online ? c.start : null,
              ),
              FormLoad.noAccess => NoAccessBlock(
                title: SheetCopy.noAccessTitle,
                body: SheetCopy.noAccessBody,
                onBack: _toClients,
              ),
              FormLoad.ready => _content(context, d!),
            },
            panel: ready && wide ? _margin(context) : null,
            bottomBar: ready && !wide ? _bar(context) : null,
          ),
        );
      },
    );
  }

  Widget _content(BuildContext context, RequestDetail d) {
    final bp = AppBreakpoints.fromContext(context);
    final blocks = <Widget>[
      for (final b in FormBlock.values)
        if (c.fieldsOf(b).isNotEmpty) ...[
          const SizedBox(height: AppSpace.s48),
          _blockSection(b, d),
        ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(
              SheetCopy.formTitle(d.typeName),
              style: AppType.tituloPara(bp),
            ),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          d.clientName,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s8),
        ReadSummaryLine(
          text: SheetCopy.docsRead(_reading!.readCount),
          at: _reading!.lastReadAt,
        ),
        const SizedBox(height: AppSpace.s16),
        StageTrack(
          stage: d.stage.number,
          label:
              'Etapa ${d.stage.number} de 4: ${RequestCopy.stageLong(d.stage)}',
          semanticsLabel:
              'Etapa ${d.stage.number} de 4: ${RequestCopy.stageLong(d.stage)}',
        ),
        ..._notices(d, wide: bp == Breakpoint.largo),
        ...blocks,
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  List<Widget> _notices(RequestDetail d, {required bool wide}) {
    Widget wrap(Widget w, {Key? key}) => Padding(
      key: key,
      padding: const EdgeInsets.only(top: AppSpace.s24),
      child: w,
    );
    return [
      if (_reading!.isReading)
        wrap(
          InlineNotice(
            message: SheetCopy.readingDocsNotice(_reading!.readingCount),
            detail: SheetCopy.readingDocsNoticeDetail,
            icon: Icons.document_scanner_outlined,
          ),
        ),
      if (c.stage == RequestStage.sentToInsurers)
        wrap(const InlineNotice(message: SheetCopy.formReadOnlyNote)),
      if (_exported != null && !wide)
        wrap(_exportNoticeWidget(), key: _noticeKey),
      if (_exportError != null)
        wrap(
          InlineNotice(
            key: wide ? null : _noticeKey,
            kind: NoticeKind.erro,
            message: _exportError!,
            actionLabel: SheetCopy.retry,
            onAction: c.online
                ? () => setState(() => _exportError = null)
                : null,
          ),
        )
      else if (c.actionFailure != null && !wide)
        wrap(
          InlineNotice(
            kind: NoticeKind.erro,
            message: SheetCopy.failure(
              c.actionFailure!,
              fallback: SheetCopy.bulkFailed,
            ),
          ),
        ),
    ];
  }

  Widget _exportNoticeWidget() {
    final n = _exported!;
    return InlineNotice(
      message: SheetCopy.exportedAt(n.at),
      detail: SheetCopy.exportedFile(n.fileName),
      icon: Icons.check_circle_outline,
      actionLabel: SheetCopy.backToRequestAction,
      onAction: _toRequest,
    );
  }

  String _blockTitle(FormBlock b, RequestDetail d) => switch (b) {
    FormBlock.tomador => SheetCopy.blockTomador,
    FormBlock.seguro => SheetCopy.blockSeguro,
    FormBlock.especificos => d.typeName,
  };

  Widget _blockSection(FormBlock b, RequestDetail d) {
    final req = c.requiredOf(b);
    final confirmable = c.clientConfirmable(b);
    final fields = c.fieldsOf(b);
    final children = <Widget>[];
    if (b == FormBlock.seguro) {
      final pre = [
        for (final f in fields)
          if (!f.fieldKey.startsWith('apolice.') &&
              f.fieldKey != 'seguro.observacoes')
            f,
      ];
      final policy = [
        for (final f in fields)
          if (f.fieldKey.startsWith('apolice.')) f,
      ];
      final post = [
        for (final f in fields)
          if (f.fieldKey == 'seguro.observacoes') f,
      ];
      children
        ..addAll(_ruled(pre))
        ..add(const SizedBox(height: AppSpace.s32))
        ..add(_policyGroup(policy, d))
        ..add(const SizedBox(height: AppSpace.s32))
        ..add(_coveragesGroup(d))
        ..addAll(_unassignedGroup(d))
        ..add(const SizedBox(height: AppSpace.s32))
        ..addAll(_ruled(post));
    } else {
      children.addAll(_ruled(fields));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionHeader(
          title: _blockTitle(b, d),
          count: SheetCopy.blockRequired(req.confirmed, req.total),
          action: confirmable.isEmpty
              ? null
              : TextAction(
                  label: SheetCopy.confirmAll(confirmable.length),
                  icon: Icons.done_all,
                  disabledReason: null,
                  onPressed: c.canConfirm ? () => _confirmBlock(b, d) : null,
                ),
        ),
        const SizedBox(height: AppSpace.s16),
        ...children,
      ],
    );
  }

  List<Widget> _ruled(List<FormFieldRow> fields) {
    if (fields.isEmpty) return const [];
    return [
      const AppRule(),
      for (final f in fields) ...[_fieldRow(f), const AppRule()],
    ];
  }

  Widget _fieldRow(FormFieldRow f) {
    String? labelOverride;
    if (f.fieldKey.startsWith('apolice.')) {
      labelOverride = f.fieldKey == 'apolice.numero'
          ? 'N.º da apólice'
          : f.label
                .replaceAll(' da apólice atual', '')
                .replaceAll(' atual', '');
    }
    return KeyedSubtree(
      key: _keyOf(f.fieldKey),
      child: FieldRow(
        key: ValueKey('field-${f.fieldKey}'),
        field: f,
        form: c,
        focusNode: _nodeOf(f.fieldKey),
        onView: _view,
        labelOverride: labelOverride,
        associatedLabel: _associated[f.fieldKey],
        teach: _teachFor(f),
      ),
    );
  }

  Future<void> _confirmBlock(FormBlock b, RequestDetail d) async {
    final n = c.clientConfirmable(b).length;
    await showActionSheet(
      context,
      title: SheetCopy.confirmBlockTitle(n, _blockTitle(b, d)),
      message: SheetCopy.confirmBlockBody,
      confirmLabel: SheetCopy.confirmBlockConfirm,
      loadingLabel: 'A confirmar…',
      action: () async {
        final r = await c.confirmBlock(b);
        final f = c.actionFailure;
        if (r == null && f != null) {
          return SheetCopy.failure(f, fallback: SheetCopy.bulkFailed);
        }
        return null;
      },
    );
  }

  Widget _groupHeader(String title, {String? sub}) => Column(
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
          if (sub != null) Text(sub, style: AppType.registo),
        ],
      ),
      const SizedBox(height: AppSpace.s8),
    ],
  );

  Widget _policyGroup(List<FormFieldRow> fields, RequestDetail d) {
    final cps = _cpResults();
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    Widget? note;
    if (cps.isEmpty) {
      note = Text(SheetCopy.noPolicy, style: muted);
    } else {
      final insurer = [
        for (final cp in cps)
          if (cp.result.insurerKey != null) cp,
      ].firstOrNull;
      if (insurer != null) {
        final name = insurerName(insurer.result.insurerKey);
        note = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpace.s4 / 2),
              child: Icon(Icons.check, size: AppSize.iconePequeno),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: AppType.corpoPequeno,
                  children: [
                    TextSpan(
                      text: SheetCopy.insurerRecognized(name),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    TextSpan(
                      text: SheetCopy.insurerRecognizedTail(
                        name,
                        c.rulesInUse.length,
                        d.typeName,
                      ),
                    ),
                    inlineActionSpan(
                      TextAction(
                        label: SheetCopy.seeRules,
                        inline: true,
                        onPressed: _toRules,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      } else {
        note = Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: AppSpace.s4 / 2),
              child: Icon(Icons.help_outline, size: AppSize.iconePequeno),
            ),
            const SizedBox(width: AppSpace.s8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  style: AppType.corpoPequeno,
                  children: [
                    const TextSpan(
                      text: SheetCopy.insurerUnknown,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const TextSpan(text: SheetCopy.insurerUnknownBody),
                  ],
                ),
              ),
            ),
          ],
        );
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _groupHeader(
          SheetCopy.policyGroup,
          sub: cps.isEmpty
              ? null
              : cps.map((e) => e.file.name ?? '').join(', '),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: AppSpace.s12),
          child: note,
        ),
        ..._ruled(fields),
      ],
    );
  }

  Widget _coveragesGroup(RequestDetail d) {
    final shown = [
      for (final cv in c.coverages)
        if (cv.status != CoverageStatus.ignorada) cv,
    ];
    final unassoc = shown.where((cv) => cv.unassociated).length;
    return KeyedSubtree(
      key: _coveragesKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _groupHeader(
            SheetCopy.coveragesGroup,
            sub: shown.isEmpty
                ? null
                : SheetCopy.coveragesCount(
                    shown.length,
                    unassoc,
                    c.coveragesToConfirm,
                  ),
          ),
          if (shown.isNotEmpty) const AppRule(),
          CoverageTable(
            form: c,
            typeCode: d.typeCode,
            ruleBuilder: _coverageRule,
            onView: _view,
            focusNode: _coveragesFocus,
          ),
        ],
      ),
    );
  }

  List<Widget> _unassignedGroup(RequestDetail d) {
    final pairs = <({String id, String label, String value, int page})>[];
    for (final cp in _cpResults()) {
      for (final p in cp.result.unassigned) {
        final id = '${cp.file.fileId}|${p.label}|${p.value}';
        if (_ignoredPairs.contains(id)) continue;
        pairs.add((id: id, label: p.label, value: p.value, page: p.page));
      }
    }
    if (pairs.isEmpty) return const [];
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    return [
      const SizedBox(height: AppSpace.s32),
      _groupHeader(SheetCopy.unassignedGroup, sub: '${pairs.length}'),
      Padding(
        padding: const EdgeInsets.only(bottom: AppSpace.s12),
        child: Text(SheetCopy.unassignedHelp, style: muted),
      ),
      const AppRule(),
      for (final p in pairs) ...[
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpace.s12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('«${p.label}»', style: AppType.corpoForte),
                  Text(
                    '${p.value} · ${SheetCopy.pageShort(p.page)}',
                    style: AppType.registo,
                  ),
                ],
              ),
              const SizedBox(height: AppSpace.s8),
              Wrap(
                spacing: AppSpace.s12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SecondaryButton(
                    label: SheetCopy.associateToField,
                    icon: Icons.expand_more,
                    onPressed: c.canConfirm
                        ? () => setState(() {
                            if (!_openPairPicker.add(p.id)) {
                              _openPairPicker.remove(p.id);
                            }
                          })
                        : null,
                  ),
                  TextAction(
                    label: SheetCopy.ignore,
                    icon: Icons.close,
                    onPressed: () => setState(() => _ignoredPairs.add(p.id)),
                  ),
                ],
              ),
              if (_openPairPicker.contains(p.id))
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s8),
                  child: PickList(
                    options: [for (final f in c.fields) (f.fieldKey, f.label)],
                    onPick: (key) => _associate(p.id, p.label, p.value, key),
                  ),
                ),
            ],
          ),
        ),
        const AppRule(),
      ],
    ];
  }

  Future<void> _associate(
    String id,
    String label,
    String value,
    String key,
  ) async {
    setState(() {
      _openPairPicker.remove(id);
      _ignoredPairs.add(id);
      _associated[key] = label;
    });
    c.edit(key, value);
    await c.flush(key);
  }

  // ---- Margem (largo) e barra (compacto e médio) ----------------------------------

  Widget _margin(BuildContext context) {
    final doc = _doc;
    final points = c.whatsMissing;
    final reading = _reading!;
    final entries = <(String, String)>[
      for (final r in c.snapshot?.documents ?? const <ResponseRow>[])
        for (final f in r.visibleFiles)
          if (!f.removed) (f.name ?? '', f.fileId),
    ];
    final body = Padding(
      padding: const EdgeInsets.all(AppSpace.s24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_exported != null) ...[
            KeyedSubtree(key: _noticeKey, child: _exportNoticeWidget()),
            const SizedBox(height: AppSpace.s16),
          ],
          if (doc == null) ...[
            FormStatusBlock(form: c),
            const SizedBox(height: AppSpace.s24),
            Wrap(
              spacing: AppSpace.s8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  SheetCopy.whatsMissing,
                  style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
                ),
                Text('${points.length}', style: AppType.registo),
              ],
            ),
            const SizedBox(height: AppSpace.s8),
            const AppRule(),
            MissingList(points: points, labelOf: _labelOf, onGoTo: _goToPoint),
            const SizedBox(height: AppSpace.s24),
            ReadDocumentsList(entries: entries, session: reading),
          ] else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    SheetCopy.whatsMissingCount(points.length),
                    style: AppType.corpoPequeno,
                  ),
                ),
                TextAction(
                  label: SheetCopy.show,
                  icon: Icons.chevron_right,
                  onPressed: _closeDoc,
                ),
              ],
            ),
            const SizedBox(height: AppSpace.s16),
            _documentView(doc, onClose: _closeDoc),
          ],
        ],
      ),
    );
    final footer = DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(color: AppColors.regua, width: AppStroke.fino),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpace.s24),
        child: ExportActions(
          form: c,
          principal: true,
          onReview: _toFinalReview,
          onReviewCoverages: () => _toCoverages(focus: true),
          onExport: _export,
          showReason: doc == null,
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: AppRadius.superficieBorda,
        border: Border.all(color: AppColors.regua, width: AppStroke.fino),
      ),
      child: ClipRRect(
        borderRadius: AppRadius.superficieBorda,
        child: PanelScroll(body: body, footer: footer),
      ),
    );
  }

  Widget _bar(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final s = c.status;
    final total = s?.requiredTotal ?? c.fields.where((f) => f.required).length;
    final done = s?.requiredConfirmed ?? 0;
    final n = c.whatsMissing.length;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final summaryText = Semantics(
      liveRegion: true,
      child: Text(
        '$done de $total obrigatórios confirmados',
        style: AppType.corpoForte,
      ),
    );
    final missing = TextAction(
      label: SheetCopy.whatsMissingAction(n),
      onPressed: _showMissing,
    );
    final blocked = c.exportBlock == ExportBlock.readUnconfirmed;
    final actions = ExportActions(
      form: c,
      principal: compact,
      barMode: true,
      showReason: false,
      onReview: _toFinalReview,
      onReviewCoverages: () => _toCoverages(focus: true),
      onExport: _export,
    );
    // Com texto grande, o botão e o resumo não cabem lado a lado: empilha
    // como em compacto.
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    if (compact || large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [summaryText, missing],
          ),
          const SizedBox(height: AppSpace.s8),
          actions,
          if (blocked) ...[
            const SizedBox(height: AppSpace.s8),
            Text(SheetCopy.exportAfter, style: muted),
          ],
        ],
      );
    }
    // Médio: resumo e "O que falta" empilhados à esquerda; o botão à direita
    // com a razão por baixo, alinhada ao fim.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              summaryText,
              const SizedBox(height: AppSpace.s4),
              missing,
            ],
          ),
        ),
        const SizedBox(width: AppSpace.s24),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: AppSize.colunaAcao),
              child: IntrinsicWidth(child: actions),
            ),
            if (blocked) ...[
              const SizedBox(height: AppSpace.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSize.larguraFormulario,
                ),
                child: Text(
                  SheetCopy.exportAfter,
                  textAlign: TextAlign.end,
                  style: muted,
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Future<void> _showMissing() async {
    final point = await showConfirmSheet<MissingPoint>(
      context,
      readOnly: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) => ConfirmSheet(
          title: SheetCopy.whatsMissing,
          cancelLabel: SheetCopy.close,
          body: MissingList(
            points: c.whatsMissing,
            labelOf: _labelOf,
            onGoTo: (p) => Navigator.of(ctx).pop(p),
          ),
        ),
      ),
    );
    if (point != null && mounted) await _goToPoint(point);
  }
}

/// Skeleton com a forma da ficha: linhas com ícone, rótulo e campo.
class _FormSkeleton extends StatelessWidget {
  const _FormSkeleton();

  @override
  Widget build(BuildContext context) {
    return LoadingPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LoadingBlock(widthFactor: 0.4, height: AppSpace.s32),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(widthFactor: 0.5, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s48),
          for (var i = 0; i < 5; i++) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
              child: Row(
                children: [
                  LoadingBlock(width: AppSize.icone, height: AppSize.icone),
                  SizedBox(width: AppSpace.s12),
                  LoadingBlock(
                    width: AppSize.colunaEstado,
                    height: AppSpace.s16,
                  ),
                  SizedBox(width: AppSpace.s12),
                  Expanded(child: LoadingBlock(height: AppSize.campo)),
                ],
              ),
            ),
            const AppRule(),
          ],
        ],
      ),
    );
  }
}
