import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/domain/response_models.dart';
import '../application/form_controller.dart';
import '../application/reading_session.dart';
import '../application/review_controller.dart';
import '../data/file_url_opener.dart';
import '../domain/form_models.dart';
import 'document_view.dart';
import 'export_flow.dart';
import 'field_row.dart';
import 'form_parts.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';
import 'sheet_frame.dart';

/// Revisão final obrigatória (03-design, ecrã 4; 4.19): cada valor lido ao
/// lado do recorte do documento. Só esta página abre a exportação; os campos
/// lidos nunca se confirmam sem o recorte à vista.
class FinalReviewPage extends StatefulWidget {
  const FinalReviewPage({
    super.key,
    required this.clientId,
    required this.requestId,
  });

  final String clientId;
  final String requestId;

  @override
  State<FinalReviewPage> createState() => _FinalReviewPageState();
}

class _FinalReviewPageState extends State<FinalReviewPage> {
  FormController? _form;
  ReadingSession? _reading;
  AppServices? _services;
  final Map<String, Future<DocumentBitmap?>> _bitmaps = {};
  ReviewController? _review;
  FileOpenController? _files;
  final FileUrlOpener _opener = platformFileUrlOpener();
  int? _changed;
  bool _done = false;
  ExportResult? _exportedLine;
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
    _files = FileOpenController(s.mediatorFileUrls, s.connectivity);
  }

  @override
  void dispose() {
    _files?.dispose();
    _form?.dispose();
    _review?.dispose();
    _services?.readingHub.release(widget.requestId);
    super.dispose();
  }

  Future<DocumentBitmap?> _bitmapFor(String fileId, int page, bool pdf) {
    return _bitmaps.putIfAbsent('$fileId|$page', () async {
      final s = _reading!;
      if (pdf) {
        final r = await s.pdfPage(fileId, page);
        return r == null ? null : DocumentBitmap.decode(r.jpeg);
      }
      final bytes = await s.fileBytes(fileId);
      return bytes == null
          ? null
          : DocumentBitmap.decode(bytes, upright: s.uprightAngle(fileId, page));
    });
  }

  bool _isPdf(String fileId) {
    for (final r in c.snapshot?.documents ?? const []) {
      for (final f in r.files) {
        if (f.fileId == fileId) return f.isPdf;
      }
    }
    return false;
  }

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

  /// "Ver" / "Ver o documento": folha lateral em médio e largo, ecrã seguinte
  /// em compacto (o mesmo destino do "Ver" da ficha).
  void _view(DocTarget t) {
    if (AppBreakpoints.fromContext(context) == Breakpoint.compacto) {
      goTo(
        context,
        AppRoutes.mediatorFormDocument(
          widget.clientId,
          widget.requestId,
          t.fileId,
          fieldKey: t.fieldKey,
        ),
      );
      return;
    }
    showSideSheet<void>(
      context,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) {
          final f = _responseFile(t.fileId);
          return SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpace.s24),
            child: DocumentView(
              session: _reading!,
              target: t,
              fileName: f?.name ?? c.fileName(t.fileId),
              fieldLabel: c.field(t.fieldKey)?.label ?? t.fieldKey,
              isPdf: DocumentView.isPdfFile(f),
              onOpenFile: () => _openFile(t.fileId),
              onClose: () => Navigator.of(ctx).pop(),
            ),
          );
        },
      ),
    );
  }

  void _toForm() =>
      goTo(context, AppRoutes.mediatorForm(widget.clientId, widget.requestId));
  void _toRequest() => goTo(
    context,
    AppRoutes.mediatorRequest(widget.clientId, widget.requestId),
  );
  void _toClients() => goTo(context, AppRoutes.mediator);

  Future<void> _confirmAll() async {
    final rows = c.bulkReadConfirmable;
    await showActionSheet(
      context,
      title: SheetCopy.confirmAllTitle(rows.length),
      message: SheetCopy.confirmAllBody,
      loadingLabel: 'A confirmar…',
      confirmLabel: SheetCopy.confirm,
      body: RuledList(
        children: [
          for (final f in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
              child: Wrap(
                spacing: AppSpace.s12,
                children: [
                  Text(f.label, style: AppType.corpoPequeno),
                  Text(
                    f.value ?? '',
                    style: AppType.corpoPequeno.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
      action: () async {
        final r = await c.confirmAllRead();
        final f = c.actionFailure;
        if (r == null && f != null) {
          return SheetCopy.failure(f, fallback: SheetCopy.bulkFailed);
        }
        if (r != null && mounted) {
          setState(() {
            _changed = r.changed > 0 ? r.changed : null;
            _done = r.changed == 0;
          });
        }
        return null;
      },
    );
  }

  Future<void> _export(ExportFormat format) async {
    setState(() {
      _exportError = null;
      _exportedLine = null;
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
        _exportedLine = r;
      } else {
        _exportError = r.error;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        c,
        _reading!,
        services.connectivity,
        services.session,
      ]),
      builder: (context, _) {
        final online = services.connectivity.online;
        final session = services.session;
        final d = c.detail;
        final ready = c.load == FormLoad.ready && d != null;
        return SheetFrame(
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: d == null
              ? SheetCopy.formTitle('')
              : SheetCopy.backToForm(d.typeName),
          onBack: _toForm,
          banner: OfflineBar(visible: !online, message: SheetCopy.offlineForm),
          columnWidth: AppSize.larguraLista,
          content: switch (c.load) {
            FormLoad.loading => const _FinalSkeleton(),
            FormLoad.error => InlineNotice(
              kind: NoticeKind.erro,
              message: SheetCopy.finalError,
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
          bottomBar: ready && c.hasFinalReview ? _bar(context) : null,
        );
      },
    );
  }

  Widget _content(BuildContext context, dynamic d) {
    final bp = AppBreakpoints.fromContext(context);
    final groups = c.finalReviewGroups;
    final progress = c.readProgress;
    final toConfirm = c.fields.where((f) => f.readUnconfirmed).length;
    final conflicts = c.readExcludedConflicts;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    Widget note(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpace.s8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4 / 2),
            child: Icon(
              icon,
              size: AppSize.iconePequeno,
              color: AppColors.tintaMedia,
            ),
          ),
          const SizedBox(width: AppSpace.s8),
          Expanded(child: Text(text, style: muted)),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Focus(
          autofocus: bp != Breakpoint.compacto,
          child: Semantics(
            header: true,
            child: Text(SheetCopy.finalTitle, style: AppType.tituloPara(bp)),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Text(
          SheetCopy.finalSubtitle(d.typeName as String, d.clientName as String),
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s8),
        ReadSummaryLine(
          text: SheetCopy.finalDocs(
            groups.where((g) => g.fileId != null).length,
          ),
          at: _reading!.lastReadAt,
        ),
        const SizedBox(height: AppSpace.s48),
        if (!c.hasFinalReview)
          const InlineNotice(message: SheetCopy.noReadFields)
        else ...[
          SectionHeader(
            title: SheetCopy.finalSection,
            count: SheetCopy.finalProgress(progress.confirmed, progress.total),
          ),
          const SizedBox(height: AppSpace.s12),
          Semantics(
            liveRegion: true,
            child: Text(
              SheetCopy.finalSentence(toConfirm, conflicts),
              style: AppType.corpoForte,
            ),
          ),
          note(Icons.visibility_outlined, SheetCopy.finalHelp1),
          note(Icons.info_outline, SheetCopy.finalHelp2),
          if (_done &&
              progress.total > 0 &&
              progress.confirmed == progress.total) ...[
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              message: SheetCopy.finalDone(progress.total),
              icon: Icons.check_circle_outline,
            ),
          ],
          if (_changed != null) ...[
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              kind: NoticeKind.aviso,
              message: SheetCopy.bulkChanged(_changed!),
            ),
          ],
          if (_exportedLine != null) ...[
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              message: SheetCopy.exportedAt(_exportedLine!.at!),
              detail: SheetCopy.exportedFile(_exportedLine!.fileName!),
              icon: Icons.check_circle_outline,
              actionLabel: SheetCopy.backToRequestAction,
              onAction: _toRequest,
            ),
          ],
          if (_exportError != null) ...[
            const SizedBox(height: AppSpace.s24),
            InlineNotice(kind: NoticeKind.erro, message: _exportError!),
          ],
          if (c.actionFailure != null) ...[
            const SizedBox(height: AppSpace.s24),
            InlineNotice(
              kind: NoticeKind.erro,
              message: SheetCopy.failure(
                c.actionFailure!,
                fallback: SheetCopy.bulkFailed,
              ),
            ),
          ],
          const SizedBox(height: AppSpace.s24),
          WorkSheet(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < groups.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpace.s32),
                  _group(groups[i]),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: AppSpace.s48),
      ],
    );
  }

  /// Documentos de origem dos valores do grupo (a frente do CC pode estar
  /// noutro ficheiro, num conflito).
  List<({String? fileId, String? docType})> _sources(FinalReviewGroup g) {
    final out = <({String? fileId, String? docType})>[
      (fileId: g.fileId, docType: g.docType),
    ];
    for (final f in g.fields) {
      for (final cand in f.conflictOptions) {
        final id = cand.sourceFileId;
        if (cand.origin == FieldOrigin.documento &&
            id != null &&
            !out.any((o) => o.fileId == id)) {
          out.add((fileId: id, docType: cand.sourceDocType));
        }
      }
    }
    return out;
  }

  String _groupFiles(FinalReviewGroup g) => [
    for (final s in _sources(g))
      if (c.fileName(s.fileId) != null) c.fileName(s.fileId)!,
  ].join(' · ');

  /// "Cartão de Cidadão (verso e frente)" quando o grupo tem os dois lados.
  String _groupTitle(FinalReviewGroup g) {
    final base = SheetCopy.docTypeName(g.docType);
    final types = _sources(g).map((s) => s.docType).toSet();
    final both = types.contains('cc_verso') && types.contains('cc_frente');
    if (!both) return base;
    final i = base.lastIndexOf(' (');
    return '${i < 0 ? base : base.substring(0, i)} (verso e frente)';
  }

  Widget _group(FinalReviewGroup g) {
    final hand = g.fileId == null;
    final title = hand ? SheetCopy.forHand : _groupTitle(g);
    final sub = hand
        ? SheetCopy.forHandSub
        : '${_groupFiles(g)} · ${_isPdf(g.fileId!) ? SheetCopy.pdfKind : SheetCopy.photoKind}';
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
            Text(sub, style: AppType.registo),
          ],
        ),
        const SizedBox(height: AppSpace.s8),
        const AppRule(),
        for (final f in g.fields) ...[
          FinalReviewRow(
            key: ValueKey('final-${f.fieldKey}'),
            field: f,
            form: c,
            hand: hand,
            bitmapFor: _bitmapFor,
            isPdf: _isPdf,
            onView: _view,
          ),
          const AppRule(),
        ],
      ],
    );
  }

  Widget _bar(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final progress = c.readProgress;
    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            SheetCopy.finalProgress(progress.confirmed, progress.total),
            style: AppType.corpoForte,
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        ItemProgress(
          total: progress.total,
          done: progress.confirmed,
          width: AppSize.colunaEtapa,
        ),
      ],
    );
    final n = c.bulkReadConfirmable.length;
    final allDone = c.exportBlock == ExportBlock.none && n == 0;
    final excluded = c.readExcludedConflicts + c.readExcludedOcrPhoto;
    final Widget action = allDone
        ? ExportActions(
            form: c,
            principal: compact,
            row: true,
            showReason: false,
            onReview: _toForm,
            onExport: _export,
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              PrimaryButton(
                label: SheetCopy.confirmAllRead(n),
                icon: Icons.done_all,
                expand: true,
                principal: true,
                loading: c.bulkBusy,
                loadingLabel: 'A confirmar…',
                onPressed: n > 0 && c.canConfirm ? _confirmAll : null,
              ),
              if (excluded > 0) ...[
                const SizedBox(height: AppSpace.s8),
                Text(
                  SheetCopy.leftOut(
                    c.readExcludedConflicts,
                    c.readExcludedOcrPhoto,
                  ),
                  textAlign: compact ? TextAlign.start : TextAlign.end,
                  style: AppType.corpoPequeno.copyWith(
                    color: AppColors.tintaMedia,
                  ),
                ),
              ],
            ],
          );
    if (compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          left,
          const SizedBox(height: AppSpace.s12),
          action,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: left),
        const SizedBox(width: AppSpace.s16),
        SizedBox(width: AppSize.larguraFormulario, child: action),
      ],
    );
  }
}

/// Linha da revisão final: estado | rótulo + **valor com fundo `realce`** +
/// origem | recorte | "Confirmar" e "Corrigir". Empilha por `textoMinimo`.
class FinalReviewRow extends StatefulWidget {
  const FinalReviewRow({
    super.key,
    required this.field,
    required this.form,
    required this.hand,
    required this.bitmapFor,
    required this.isPdf,
    required this.onView,
  });

  final ViewDocument onView;
  final FormFieldRow field;
  final FormController form;

  /// Grupo "Para completar à mão" (valor lido inválido).
  final bool hand;
  final Future<DocumentBitmap?> Function(String fileId, int page, bool pdf)
  bitmapFor;
  final bool Function(String fileId) isPdf;

  @override
  State<FinalReviewRow> createState() => _FinalReviewRowState();
}

class _FinalReviewRowState extends State<FinalReviewRow> {
  bool _editing = false;
  late final TextEditingController _text = TextEditingController(
    text: widget.field.value ?? '',
  );

  FormFieldRow get f => widget.field;
  FormController get c => widget.form;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  List<({String fileId, int page, FieldBox? box, String? docType, String? tag})>
  get _crops {
    final out =
        <
          ({
            String fileId,
            int page,
            FieldBox? box,
            String? docType,
            String? tag,
          })
        >[];
    if (f.inConflict) {
      for (final cand in f.conflictOptions) {
        if (cand.sourceFileId != null && cand.origin == FieldOrigin.documento) {
          out.add((
            fileId: cand.sourceFileId!,
            page: cand.page ?? 1,
            box: cand.box,
            docType: cand.sourceDocType,
            tag: cand.value,
          ));
        }
      }
    } else if (f.sourceFileId != null) {
      out.add((
        fileId: f.sourceFileId!,
        page: f.sourcePage ?? 1,
        box: f.box,
        docType: f.sourceDocType,
        tag: null,
      ));
    } else if (f.invalidCandidates.isNotEmpty) {
      final bad = f.invalidCandidates.first;
      if (bad.sourceFileId != null) {
        out.add((
          fileId: bad.sourceFileId!,
          page: bad.page ?? 1,
          box: bad.box,
          docType: bad.sourceDocType,
          tag: null,
        ));
      }
    }
    return out;
  }

  String get _methodNote {
    switch (f.sourceMethod) {
      case SourceMethod.ocrMrz:
        return 'Faixa de baixo do verso; dígitos de controlo certos';
      case SourceMethod.ocrPhoto:
        return 'Lido por OCR numa foto';
      case SourceMethod.pdfText:
        return f.sourcePage == null ? 'Texto do PDF' : 'Página ${f.sourcePage}';
      default:
        return SheetCopy.docTypeName(f.sourceDocType);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final large = MediaQuery.textScalerOf(context).scale(10) > 11.5;
    final state = f.state;
    final (icon, iconColor) = fieldStateIcon(state);
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final strong = AppType.corpoPequeno.copyWith(
      fontWeight: FontWeight.w600,
      color: AppColors.tinta,
    );
    final dur = AppMotion.resolve(context, AppMotion.base);
    final confirmed = f.isConfirmed && f.hasValue;
    final busy = c.isBusy(f.fieldKey);
    final failure = c.failureOf(f.fieldKey);

    // Valor e estado.
    final Widget valueBlock;
    if (f.inConflict) {
      valueBlock = ConflictChooser(field: f, form: c, onView: widget.onView);
    } else if (widget.hand) {
      valueBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          AppTextBox(
            controller: _text,
            semanticsLabel: f.label,
            onChanged: (t) => c.edit(f.fieldKey, t),
          ),
          if (f.invalidCandidates.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline,
                    size: AppSize.iconePequeno,
                    color: AppColors.erro,
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(
                      SheetCopy.invalidRead(
                        f.invalidCandidates.first.value,
                        '',
                      ).trim().replaceAll(RegExp(r'\.\s*$'), '.'),
                      style: AppType.corpoPequeno.copyWith(
                        color: AppColors.erro,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4),
            child: Text(SheetCopy.writeNif, style: muted),
          ),
        ],
      );
    } else if (_editing) {
      valueBlock = AppTextBox(
        controller: _text,
        semanticsLabel: f.label,
        onChanged: (t) => c.edit(f.fieldKey, t),
      );
    } else {
      valueBlock = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: AppMotion.resolve(context, AppMotion.realce),
            curve: AppMotion.mudar,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s8,
              vertical: AppSpace.s4,
            ),
            decoration: BoxDecoration(
              color: confirmed ? AppColors.nenhuma : AppColors.realce,
              borderRadius: AppRadius.carimboBorda,
            ),
            child: Text(f.value ?? '', style: AppType.corpoForte),
          ),
          const SizedBox(height: AppSpace.s4),
          Text.rich(
            TextSpan(
              style: muted,
              children: [
                if (confirmed)
                  TextSpan(
                    text: f.confirmedAt == null
                        ? SheetCopy.confirmed
                        : SheetCopy.confirmedAt(f.confirmedAt!),
                    style: strong,
                  )
                else
                  TextSpan(text: SheetCopy.toConfirm, style: strong),
                TextSpan(text: ' · $_methodNote'),
              ],
            ),
          ),
          if (f.withoutValidation && !confirmed)
            Padding(
              padding: const EdgeInsets.only(top: AppSpace.s4),
              child: Row(
                children: [
                  const Icon(
                    Icons.warning_amber,
                    size: AppSize.iconePequeno,
                    color: AppColors.estadoPendente,
                  ),
                  const SizedBox(width: AppSpace.s8),
                  Expanded(
                    child: Text(SheetCopy.noValidationLong, style: muted),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    final crops = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _crops.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpace.s8),
          _CropBox(
            crop: _crops[i],
            label: f.label,
            bitmapFor: widget.bitmapFor,
            isPdf: widget.isPdf,
            onView: () => widget.onView(
              DocTarget(
                fileId: _crops[i].fileId,
                fieldKey: f.fieldKey,
                page: _crops[i].page,
                box: _crops[i].box,
                docType: _crops[i].docType,
                valueText: _crops[i].tag ?? f.value,
              ),
            ),
          ),
        ],
      ],
    );

    final canAct = c.canConfirm && !busy;
    final confirmButton = confirmed
        ? null
        : SecondaryButton(
            label: SheetCopy.confirm,
            icon: Icons.check,
            expand: true,
            loading: busy,
            loadingLabel: SheetCopy.confirm,
            onPressed: canAct && f.hasValue && !_editing
                ? () => c.confirm(f.fieldKey)
                : null,
          );
    final correctAction = TextAction(
      label: _editing ? SheetCopy.saveCorrection : SheetCopy.correct,
      icon: _editing ? Icons.check : Icons.edit_outlined,
      semanticsLabel:
          '${_editing ? SheetCopy.saveCorrection : SheetCopy.correct} ${f.label}',
      onPressed: c.editable
          ? () async {
              if (_editing) {
                await c.flush(f.fieldKey);
                if (mounted) setState(() => _editing = false);
              } else {
                _text.text = f.value ?? '';
                setState(() => _editing = true);
              }
            }
          : null,
    );
    Widget actionsFor({required bool sameLine, bool fixed = false}) =>
        f.inConflict
        ? Text(
            f.candidates.any((x) => x.sourceMethod == SourceMethod.ocrPhoto)
                ? SheetCopy.notInConfirmAllOcr
                : SheetCopy.notInConfirmAll,
            style: muted,
          )
        : widget.hand
        ? const SizedBox.shrink()
        : sameLine
        ? Row(
            children: [
              if (confirmButton != null) ...[
                if (fixed)
                  SizedBox(width: AppSize.colunaAcao, child: confirmButton)
                else
                  Expanded(child: confirmButton),
                const SizedBox(width: AppSpace.s16),
              ],
              correctAction,
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              ?confirmButton,
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: correctAction,
              ),
            ],
          );

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          f.label,
          style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s4),
        valueBlock,
        if (failure != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s8),
            child: Text(
              SheetCopy.failure(failure, fallback: SheetCopy.confirmFailed),
              style: AppType.corpoPequeno.copyWith(
                color: AppColors.erro,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
    final lead = AnimatedSwitcher(
      duration: dur,
      switchInCurve: AppMotion.mudar,
      child: Icon(
        icon,
        key: ValueKey(state),
        size: AppSize.icone,
        color: iconColor,
      ),
    );

    final Widget row = LayoutBuilder(
      builder: (context, box) {
        final cropWidth = bp == Breakpoint.largo
            ? AppSize.larguraFormulario
            : AppSize.colunaData;
        const lead0 = AppSize.icone + AppSpace.s12;
        // Largura que sobra ao valor: se ficar abaixo de `textoMinimo`
        // (escala, zoom), empilha como em compacto.
        final valueWidth = bp == Breakpoint.largo
            ? box.maxWidth -
                  lead0 -
                  (_crops.isEmpty ? 0 : AppSpace.s16 + cropWidth) -
                  AppSpace.s16 -
                  AppSize.colunaAcao
            : box.maxWidth -
                  lead0 -
                  (_crops.isEmpty ? 0 : AppSpace.s16 + cropWidth);
        final stacked =
            bp == Breakpoint.compacto ||
            large ||
            valueWidth < AppSize.textoMinimo;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  lead,
                  const SizedBox(width: AppSpace.s12),
                  Expanded(child: head),
                ],
              ),
              if (_crops.isNotEmpty) ...[
                const SizedBox(height: AppSpace.s12),
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: lead0),
                  child: crops,
                ),
              ],
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: lead0,
                  top: AppSpace.s12,
                ),
                child: actionsFor(sameLine: true),
              ),
            ],
          );
        }
        if (bp == Breakpoint.largo) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              lead,
              const SizedBox(width: AppSpace.s12),
              Expanded(child: head),
              if (_crops.isNotEmpty) ...[
                const SizedBox(width: AppSpace.s16),
                SizedBox(width: cropWidth, child: crops),
              ],
              const SizedBox(width: AppSpace.s16),
              SizedBox(
                width: AppSize.colunaAcao,
                child: actionsFor(sameLine: false),
              ),
            ],
          );
        }
        // Médio: duas colunas (valor com as ações por baixo | recorte).
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            lead,
            const SizedBox(width: AppSpace.s12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  head,
                  const SizedBox(height: AppSpace.s12),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: actionsFor(sameLine: true, fixed: true),
                  ),
                ],
              ),
            ),
            if (_crops.isNotEmpty) ...[
              const SizedBox(width: AppSpace.s16),
              SizedBox(width: cropWidth, child: crops),
            ],
          ],
        );
      },
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label:
          '${f.label}, ${confirmed ? 'confirmado' : (f.inConflict ? 'em conflito' : 'a confirmar')}',
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: row,
      ),
    );
  }
}

class _CropBox extends StatelessWidget {
  const _CropBox({
    required this.crop,
    required this.label,
    required this.bitmapFor,
    required this.isPdf,
    required this.onView,
  });

  final VoidCallback onView;
  final ({String fileId, int page, FieldBox? box, String? docType, String? tag})
  crop;
  final String label;
  final Future<DocumentBitmap?> Function(String fileId, int page, bool pdf)
  bitmapFor;
  final bool Function(String fileId) isPdf;

  @override
  Widget build(BuildContext context) {
    final doc = SheetCopy.docTypeName(crop.docType);
    if (crop.box == null) {
      return DocumentCropMissing(
        message: SheetCopy.noCrop,
        actionLabel: SheetCopy.viewDocument,
        onView: onView,
      );
    }
    return FutureBuilder<DocumentBitmap?>(
      future: bitmapFor(crop.fileId, crop.page, isPdf(crop.fileId)),
      builder: (context, snap) {
        final b = snap.data;
        final box = crop.box;
        if (b != null && box != null) {
          return DocumentCrop(
            bitmap: b,
            box: Rect.fromLTWH(box.x, box.y, box.w, box.h),
            caption: SheetCopy.cropCaption(doc, crop.page),
            semanticsLabel: 'Recorte de $doc, $label',
          );
        }
        return Container(
          height: AppSize.recorte,
          alignment: Alignment.center,
          padding: const EdgeInsets.all(AppSpace.s8),
          decoration: BoxDecoration(
            color: AppColors.esqueleto,
            borderRadius: AppRadius.controloBorda,
          ),
          child: Text(
            snap.connectionState == ConnectionState.done
                ? SheetCopy.documentUnavailable
                : SheetCopy.documentLoading,
            textAlign: TextAlign.center,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        );
      },
    );
  }
}

class _FinalSkeleton extends StatelessWidget {
  const _FinalSkeleton();

  @override
  Widget build(BuildContext context) {
    return LoadingPulse(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const LoadingBlock(widthFactor: 0.3, height: AppSpace.s32),
          const SizedBox(height: AppSpace.s12),
          const LoadingBlock(widthFactor: 0.5, height: AppSpace.s16),
          const SizedBox(height: AppSpace.s48),
          for (var i = 0; i < 4; i++) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: AppSpace.s16),
              child: Row(
                children: [
                  LoadingBlock(width: AppSize.icone, height: AppSize.icone),
                  SizedBox(width: AppSpace.s12),
                  Expanded(
                    child: LoadingBlock(widthFactor: 0.5, height: AppSpace.s24),
                  ),
                  SizedBox(width: AppSpace.s16),
                  Expanded(child: LoadingBlock(height: AppSize.recorte)),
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
