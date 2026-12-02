import 'package:material_ui/material_ui.dart';

import '../../../core/design/motion.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/widgets/widgets.dart';
import '../application/form_controller.dart';
import '../application/reading_session.dart';
import '../domain/form_models.dart';
import 'sheet_copy.dart';

/// Texto de um ponto de "O que falta": rótulo a 600 e o resto em `tintaMedia`.
(String, String) splitPoint(MissingPoint p, String Function(String) label) {
  switch (p.kind) {
    case MissingKind.readToConfirm:
      return (
        SheetCopy.missingReadToConfirm(p.count),
        SheetCopy.missingReadSuffix.replaceFirst(' · ', ' · '),
      );
    case MissingKind.coverageUnassociated:
      return (
        SheetCopy.coveragesGroup,
        ' · ${SheetCopy.missingCoverages(p.count)}',
      );
    case MissingKind.itemNotAccepted:
      return (SheetCopy.missingItems(p.count), '');
    default:
      final full = SheetCopy.missingText(p, label);
      final i = full.lastIndexOf(' · ');
      return i < 0 ? (full, '') : (full.substring(0, i), full.substring(i));
  }
}

/// "O que falta" (3.7): uma linha com régua por ponto; cada uma leva ao campo
/// e lhe dá foco.
class MissingList extends StatelessWidget {
  const MissingList({
    super.key,
    required this.points,
    required this.labelOf,
    required this.onGoTo,
  });

  final List<MissingPoint> points;
  final String Function(String key) labelOf;
  final ValueChanged<MissingPoint> onGoTo;

  @override
  Widget build(BuildContext context) {
    if (points.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: Row(
          children: [
            const Icon(Icons.check_circle, size: AppSize.icone),
            const SizedBox(width: AppSpace.s12),
            Text(SheetCopy.formComplete, style: AppType.corpoForte),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in points) ...[
          _MissingRow(point: p, labelOf: labelOf, onTap: () => onGoTo(p)),
          const AppRule(),
        ],
      ],
    );
  }
}

class _MissingRow extends StatelessWidget {
  const _MissingRow({
    required this.point,
    required this.labelOf,
    required this.onTap,
  });

  final MissingPoint point;
  final String Function(String) labelOf;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (strong, rest) = splitPoint(point, labelOf);
    return AppPressable(
      onPressed: onTap,
      borderRadius: BorderRadius.zero,
      semanticsLabel: '$strong$rest',
      builder: (context, s) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: AppSize.alvoMinimo),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: AppSpace.s4),
                child: Icon(Icons.chevron_right, size: AppSize.iconePequeno),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: strong,
                        style: AppType.corpoPequeno.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                          decorationThickness: s.hovered || s.focused
                              ? AppStroke.foco
                              : AppStroke.fino,
                        ),
                      ),
                      TextSpan(
                        text: rest,
                        style: AppType.corpoPequeno.copyWith(
                          color: AppColors.tintaMedia,
                          decoration: TextDecoration.underline,
                          decorationColor: AppColors.tintaMedia,
                          decorationThickness: AppStroke.fino,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Estado da ficha": "3 de 12" + "campos obrigatórios confirmados" +
/// `ItemProgress` de 12.
class FormStatusBlock extends StatelessWidget {
  const FormStatusBlock({super.key, required this.form});

  final FormController form;

  @override
  Widget build(BuildContext context) {
    final s = form.status;
    final total =
        s?.requiredTotal ?? form.fields.where((f) => f.required).length;
    final done = s?.requiredConfirmed ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            SheetCopy.formStatus,
            style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
          ),
        ),
        const SizedBox(height: AppSpace.s8),
        Semantics(
          liveRegion: true,
          child: Text(
            SheetCopy.ofTotal(done, total),
            style: AppType.titulo.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        Text(
          SheetCopy.requiredConfirmedLabel,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s12),
        ItemProgress(total: total, done: done),
      ],
    );
  }
}

/// Os ficheiros lidos, com "Lido · n campos" / "A ler…".
class ReadDocumentsList extends StatelessWidget {
  const ReadDocumentsList({
    super.key,
    required this.entries,
    required this.session,
  });

  /// (nome do ficheiro, id do ficheiro).
  final List<(String name, String fileId)> entries;
  final ReadingSession? session;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (final (name, id) in entries) {
      final s = session?.stateOf(id);
      if (s == null || s.phase == FileReadPhase.noReading) continue;
      final text = switch (s.phase) {
        FileReadPhase.waiting => SheetCopy.waitingToRead,
        FileReadPhase.reading => SheetCopy.reading,
        FileReadPhase.read => SheetCopy.readFields(s.fieldCount),
        FileReadPhase.health => SheetCopy.readHealth,
        FileReadPhase.pendingSave => SheetCopy.readPendingSave,
        _ => SheetCopy.readFailed,
      };
      rows.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpace.s8),
          child: Wrap(
            spacing: AppSpace.s8,
            children: [
              Text(name, style: AppType.corpoPequeno),
              Text(text, style: AppType.registo),
            ],
          ),
        ),
      );
      rows.add(const AppRule());
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          SheetCopy.docsReadHeader,
          style: AppType.rotulo.copyWith(color: AppColors.tintaMedia),
        ),
        const SizedBox(height: AppSpace.s4),
        const AppRule(),
        ...rows,
      ],
    );
  }
}

/// Ações de exportação (5.2): com lidos por confirmar, "Rever os n campos
/// lidos" e os dois botões desativados com a razão; sem eles, "Exportar PDF"
/// (principal) e "Exportar Excel".
class ExportActions extends StatelessWidget {
  const ExportActions({
    super.key,
    required this.form,
    required this.onReview,
    required this.onExport,
    this.principal = false,
    this.row = true,
    this.showReason = true,
    this.barMode = false,
  });

  final FormController form;
  final VoidCallback onReview;
  final ValueChanged<ExportFormat> onExport;

  /// Alvo de 56 (compacto).
  final bool principal;

  /// PDF e Excel lado a lado.
  final bool row;
  final bool showReason;

  /// Barra fixa (compacto e médio): com lidos por confirmar só mostra
  /// "Rever os n campos lidos".
  final bool barMode;

  @override
  Widget build(BuildContext context) {
    final block = form.exportBlock;
    final blocked = block == ExportBlock.readUnconfirmed;
    final n = form.status?.readUnconfirmed ?? form.readUnconfirmed.length;
    final exporting = form.exporting;
    final enabled = block == ExportBlock.none && exporting == null;
    final dur = AppMotion.resolve(context, AppMotion.rapido);
    if (barMode && blocked) {
      return PrimaryButton(
        label: SheetCopy.reviewReadFields(n),
        expand: true,
        principal: principal,
        onPressed: onReview,
      );
    }

    final pdf = blocked || block == ExportBlock.unavailable
        ? SecondaryButton(
            label: SheetCopy.exportPdf,
            icon: Icons.picture_as_pdf_outlined,
            expand: true,
            principal: principal,
            onPressed: null,
          )
        : PrimaryButton(
            label: SheetCopy.exportPdf,
            loading: exporting == ExportFormat.pdf,
            loadingLabel: SheetCopy.generatingPdf,
            expand: true,
            principal: principal,
            onPressed: enabled ? () => onExport(ExportFormat.pdf) : null,
          );
    final xlsx = SecondaryButton(
      label: SheetCopy.exportXlsx,
      icon: Icons.table_chart_outlined,
      loading: exporting == ExportFormat.xlsx,
      loadingLabel: SheetCopy.generatingXlsx,
      expand: true,
      principal: principal,
      onPressed: enabled ? () => onExport(ExportFormat.xlsx) : null,
    );
    return AnimatedSize(
      duration: dur,
      curve: AppMotion.entrar,
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (blocked) ...[
            PrimaryButton(
              label: SheetCopy.reviewReadFields(n),
              expand: true,
              principal: principal,
              onPressed: onReview,
            ),
            const SizedBox(height: AppSpace.s12),
          ],
          row
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: pdf),
                    const SizedBox(width: AppSpace.s12),
                    Expanded(child: xlsx),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    pdf,
                    const SizedBox(height: AppSpace.s12),
                    xlsx,
                  ],
                ),
          if (showReason && blocked) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              SheetCopy.confirmToExport(n),
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
          if (showReason &&
              block == ExportBlock.unavailable &&
              !form.online) ...[
            const SizedBox(height: AppSpace.s8),
            Text(
              SheetCopy.exportOffline,
              style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
            ),
          ],
        ],
      ),
    );
  }
}
