import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../extraction/extraction.dart' show RenderedPage;
import '../application/reading_session.dart';
import '../../requests/domain/response_models.dart';
import 'field_row.dart';
import 'sheet_copy.dart';

/// O documento de onde veio um valor (3.4): nome do ficheiro, o valor lido,
/// o **recorte** ampliado e a página inteira com o resto velado. Redesenha-se
/// a partir da caixa guardada; nada fica guardado (4.22). Serve a margem do
/// largo, a folha lateral do médio e o ecrã do compacto.
class DocumentView extends StatefulWidget {
  const DocumentView({
    super.key,
    required this.session,
    required this.target,
    required this.fileName,
    required this.fieldLabel,
    required this.isPdf,
    required this.onOpenFile,
    this.onClose,
    this.showHeader = true,
  });

  final ReadingSession session;
  final DocTarget target;
  final String? fileName;
  final String fieldLabel;
  final bool isPdf;
  final VoidCallback onOpenFile;
  final VoidCallback? onClose;
  final bool showHeader;

  /// Ficheiro como PDF? (por tipo MIME)
  static bool isPdfFile(ResponseFile? f) => f?.mimeType == FileMime.pdf;

  @override
  State<DocumentView> createState() => _DocumentViewState();
}

class _DocumentViewState extends State<DocumentView> {
  DocumentBitmap? _bitmap;
  int _pages = 1;
  bool _failed = false;
  bool _loading = true;
  Object? _token;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(DocumentView old) {
    super.didUpdateWidget(old);
    if (old.target.fileId != widget.target.fileId ||
        old.target.page != widget.target.page) {
      _load();
    }
  }

  Future<void> _load() async {
    final token = _token = Object();
    setState(() {
      _loading = true;
      _failed = false;
    });
    final page = widget.target.page ?? 1;
    final s = widget.session;
    DocumentBitmap? bitmap;
    var pages = 1;
    if (widget.isPdf) {
      final RenderedPage? r = await s.pdfPage(widget.target.fileId, page);
      if (r != null) {
        pages = r.pages;
        bitmap = await DocumentBitmap.decode(r.jpeg);
      }
    } else {
      final bytes = await s.fileBytes(widget.target.fileId);
      if (bytes != null) {
        bitmap = await DocumentBitmap.decode(
          bytes,
          upright: s.uprightAngle(widget.target.fileId, page),
        );
      }
    }
    if (!mounted || token != _token) return;
    setState(() {
      _bitmap = bitmap;
      _pages = pages;
      _failed = bitmap == null;
      _loading = false;
    });
  }

  Rect? get _box {
    final b = widget.target.box;
    return b == null ? null : Rect.fromLTWH(b.x, b.y, b.w, b.h);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.target;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final doc = SheetCopy.docTypeName(t.docType);
    final kind = widget.isPdf ? SheetCopy.pdfKind : SheetCopy.photoKind;
    final page = t.page ?? 1;
    final dur = AppMotion.resolve(context, AppMotion.base);
    final b = _bitmap;
    final box = _box;
    final Widget visual;
    if (_loading) {
      visual = Padding(
        key: const ValueKey('loading'),
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s24),
        child: Text(SheetCopy.documentLoading, style: AppType.registo),
      );
    } else if (b == null || _failed) {
      visual = Padding(
        key: const ValueKey('failed'),
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: Text(SheetCopy.documentUnavailable, style: muted),
      );
    } else {
      visual = Column(
        key: const ValueKey('ready'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (box != null) ...[
            DocumentCrop(
              bitmap: b,
              box: box,
              semanticsLabel: 'Recorte de $doc, ${widget.fieldLabel}',
            ),
            const SizedBox(height: AppSpace.s24),
          ],
          Text(SheetCopy.documentWhole, style: AppType.corpoForte),
          const SizedBox(height: AppSpace.s8),
          DocumentPage(
            bitmap: b,
            box: box,
            semanticsLabel: 'Página $page de $doc',
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showHeader)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        widget.fileName ?? doc,
                        style: AppType.corpoForte,
                      ),
                    ),
                    Text('$doc · $kind', style: AppType.registo),
                  ],
                ),
              ),
              if (widget.onClose != null)
                TextAction(
                  label: SheetCopy.close,
                  icon: Icons.close,
                  onPressed: widget.onClose,
                ),
            ],
          ),
        if (widget.showHeader) const SizedBox(height: AppSpace.s16),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: widget.fieldLabel,
                style: AppType.corpoPequeno.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (t.valueText != null)
                TextSpan(
                  text: ' · valor lido ${t.valueText}',
                  style: AppType.registo,
                ),
            ],
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        AnimatedSize(
          duration: dur,
          curve: AppMotion.entrar,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: dur,
            switchInCurve: AppMotion.mudar,
            child: visual,
          ),
        ),
        const SizedBox(height: AppSpace.s12),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(SheetCopy.pageOf(page, _pages), style: AppType.registo),
            TextAction(
              label: SheetCopy.openFile,
              icon: Icons.open_in_new,
              onPressed: widget.onOpenFile,
            ),
          ],
        ),
      ],
    );
  }
}
