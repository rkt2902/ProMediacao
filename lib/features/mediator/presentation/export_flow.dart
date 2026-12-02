import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../../export/export.dart';
import '../application/form_controller.dart';
import '../domain/form_models.dart';
import '../domain/review_models.dart';
import 'sheet_copy.dart';

/// Resultado de uma exportação (5.1 a 5.6).
class ExportResult {
  const ExportResult.cancelled() : error = null, at = null, fileName = null;
  const ExportResult.failed(String this.error) : at = null, fileName = null;
  const ExportResult.done(DateTime this.at, String this.fileName)
    : error = null;

  /// Mensagem de erro (nada foi descarregado nem registado, ou o servidor
  /// recusou).
  final String? error;
  final DateTime? at;
  final String? fileName;

  bool get ok => at != null;
}

/// Pontos por resolver para "Exportar mesmo assim?" (5.3a).
List<String> unresolvedLines(FormController form) {
  String label(String? k) => form.field(k ?? '')?.label ?? (k ?? '');
  final out = <String>[];
  for (final p in form.whatsMissing) {
    switch (p.kind) {
      case MissingKind.conflict:
        out.add('${label(p.fieldKey)} · em conflito');
      case MissingKind.missing || MissingKind.invalidCandidate:
        out.add('${label(p.fieldKey)} · obrigatório · em falta');
      case MissingKind.invalidValue:
        out.add('${label(p.fieldKey)} · valor inválido');
      case MissingKind.coverageUnassociated:
        out.add(SheetCopy.missingCoverages(p.count));
      default:
        break;
    }
  }
  return out;
}

/// Exportar: confirma se há pontos por resolver, gera o ficheiro no aparelho,
/// **regista** a exportação no servidor e só então a descarrega (a geração
/// falhar não regista nada). Nunca otimista.
Future<ExportResult> runExport(
  BuildContext context, {
  required FormController form,
  required ExportFormat format,
  List<ReviewItemRow> reviews = const [],
  String? exportedBy,
}) async {
  if (form.exporting != null) return const ExportResult.cancelled();
  if (form.unresolvedCount > 0) {
    final lines = unresolvedLines(form);
    final go = await showConfirmSheet<bool>(
      context,
      builder: (ctx) => ConfirmSheet(
        title: SheetCopy.exportUnresolvedTitle(form.unresolvedCount),
        message: SheetCopy.exportUnresolvedBody,
        body: lines.isEmpty
            ? null
            : RuledList(
                children: [
                  for (final l in lines)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpace.s12,
                      ),
                      child: Text(l, style: AppType.corpoPequeno),
                    ),
                ],
              ),
        confirmLabel: SheetCopy.exportAnyway,
        cancelLabel: SheetCopy.resolveFirst,
        destructive: false,
        onConfirm: () => Navigator.of(ctx).pop(true),
        onCancel: () => Navigator.of(ctx).pop(false),
      ),
    );
    if (go != true) return const ExportResult.cancelled();
  }
  form.beginExport(format);
  final snapshot = form.snapshot;
  final ExportFile file;
  try {
    if (snapshot == null) throw StateError('sem ficha');
    final map = {
      for (final i in reviews)
        i.requestItemId: switch (i.status) {
          ReviewStatus.aceite => ExportReview.accepted,
          ReviewStatus.pedidoDeNovo => ExportReview.reopened,
          ReviewStatus.porRever => ExportReview.toReview,
        },
    };
    file = format == ExportFormat.pdf
        ? await buildFormPdf(
            snapshot,
            exportedBy: exportedBy,
            reviews: map.isEmpty ? null : map,
          )
        : await buildFormXlsx(
            snapshot,
            exportedBy: exportedBy,
            reviews: map.isEmpty ? null : map,
          );
  } on Object {
    form.exportFailed();
    return const ExportResult.failed(SheetCopy.exportFailed);
  }
  final f = await form.registerExport(format);
  if (f != null) {
    return ExportResult.failed(
      SheetCopy.failure(f, fallback: SheetCopy.exportFailed),
    );
  }
  try {
    await deliverExport(file);
  } on Object {
    return const ExportResult.failed(SheetCopy.exportFailed);
  }
  return ExportResult.done(
    form.lastExport?.exportedAt ?? DateTime.now(),
    file.fileName,
  );
}
