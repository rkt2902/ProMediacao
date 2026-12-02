import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/routes.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/presentation/session_colophon.dart';
import '../../requests/application/file_open_controller.dart';
import '../../requests/domain/response_models.dart';
import '../application/form_controller.dart';
import '../application/reading_session.dart';
import '../data/file_url_opener.dart';
import 'coverage_table.dart' show coverageLabel;
import 'document_view.dart';
import 'field_row.dart';
import 'request_copy.dart';
import 'request_parts.dart';
import 'sheet_copy.dart';
import 'sheet_frame.dart';

/// Documento ao lado da ficha no telemóvel (3.4): ecrã seguinte com o nome
/// do documento, o recorte, a página inteira e "Voltar à ficha". No tablet é
/// a folha lateral e no desktop a margem (sem rota).
class FormDocumentPage extends StatefulWidget {
  const FormDocumentPage({
    super.key,
    required this.clientId,
    required this.requestId,
    required this.fileId,
    this.fieldKey,
    this.opener,
    this.now,
  });

  final String clientId;
  final String requestId;
  final String fileId;
  final String? fieldKey;
  final FileUrlOpener? opener;
  final DateTime Function()? now;

  @override
  State<FormDocumentPage> createState() => _FormDocumentPageState();
}

class _FormDocumentPageState extends State<FormDocumentPage> {
  FormController? _form;
  ReadingSession? _reading;
  FileOpenController? _files;
  AppServices? _services;
  late final FileUrlOpener _opener = widget.opener ?? platformFileUrlOpener();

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
    _files = FileOpenController(
      s.mediatorFileUrls,
      s.connectivity,
      now: widget.now,
    );
  }

  @override
  void dispose() {
    _form?.dispose();
    _files?.dispose();
    _services?.readingHub.release(widget.requestId);
    super.dispose();
  }

  void _toForm() =>
      goTo(context, AppRoutes.mediatorForm(widget.clientId, widget.requestId));

  ResponseFile? get _file {
    for (final r in c.snapshot?.documents ?? const <ResponseRow>[]) {
      for (final f in r.files) {
        if (f.fileId == widget.fileId) return f;
      }
    }
    return null;
  }

  String _labelOf(String key) {
    for (final cv in c.coverages) {
      if ('cov:${cv.id}' == key) {
        return coverageLabel(c.detail?.typeCode ?? '', cv.canonicalKey);
      }
    }
    return c.field(key)?.label ?? key;
  }

  DocTarget _target() {
    final key = widget.fieldKey ?? '';
    if (key.startsWith('cov:')) {
      for (final cv in c.coverages) {
        if ('cov:${cv.id}' == key && cv.sourceFileId == widget.fileId) {
          return DocTarget(
            fileId: widget.fileId,
            fieldKey: key,
            page: cv.page,
            box: cv.box,
            docType: 'condicoes_particulares',
            valueText: cv.readLabel,
          );
        }
      }
    }
    final f = c.field(key);
    if (f != null) {
      if (f.sourceFileId == widget.fileId) {
        return DocTarget(
          fileId: widget.fileId,
          fieldKey: key,
          page: f.sourcePage,
          box: f.box,
          docType: f.sourceDocType,
          valueText: f.value,
        );
      }
      for (final cand in f.candidates) {
        if (cand.sourceFileId == widget.fileId) {
          return DocTarget(
            fileId: widget.fileId,
            fieldKey: key,
            page: cand.page,
            box: cand.box,
            docType: cand.sourceDocType,
            valueText: cand.value,
          );
        }
      }
    }
    return DocTarget(fileId: widget.fileId, fieldKey: key);
  }

  Future<void> _openFile() async {
    final f = _file;
    if (f == null) return;
    final target = _opener.prepare(download: false);
    final signed = await _files!.open(f);
    if (signed == null) {
      target.cancel();
    } else {
      target.go(signed.url);
    }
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
        final t = c.load == FormLoad.ready ? _target() : null;
        return SheetFrame(
          accountName: accountNameFor(session.session),
          onSignOut: session.signOut,
          backLabel: d == null
              ? RequestCopy.backFallback
              : SheetCopy.formTitle(d.typeName),
          onBack: _toForm,
          banner: OfflineBar(visible: !online),
          content: switch (c.load) {
            FormLoad.loading => const SkeletonRows(count: 3),
            FormLoad.error => InlineNotice(
              kind: NoticeKind.erro,
              message: SheetCopy.formOpenError,
              actionLabel: SheetCopy.retry,
              onAction: online ? c.start : null,
            ),
            FormLoad.noAccess => NoAccessBlock(
              title: SheetCopy.noAccessTitle,
              body: SheetCopy.noAccessBody,
              onBack: () => goTo(context, AppRoutes.mediator),
            ),
            FormLoad.ready => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    SheetCopy.docTypeName(t!.docType),
                    style: AppType.tituloCompacto,
                  ),
                ),
                const SizedBox(height: AppSpace.s16),
                DocumentView(
                  session: _reading!,
                  target: t,
                  fileName: _file?.name ?? c.fileName(widget.fileId),
                  fieldLabel: _labelOf(t.fieldKey),
                  isPdf: DocumentView.isPdfFile(_file),
                  onOpenFile: _openFile,
                ),
                const SizedBox(height: AppSpace.s24),
                SecondaryButton(
                  label: 'Voltar à ficha',
                  icon: Icons.arrow_back,
                  expand: true,
                  principal: true,
                  onPressed: _toForm,
                ),
                const SizedBox(height: AppSpace.s48),
              ],
            ),
          },
        );
      },
    );
  }
}
