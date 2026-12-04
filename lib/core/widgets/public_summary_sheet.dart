import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'folder_tab.dart';

/// Uma linha da folha pública: rótulo | valor. [simplifiedFrom] é o que o
/// cliente escolheu antes de o servidor simplificar (só do lado do cliente).
class SummarySheetRow {
  const SummarySheetRow({
    required this.label,
    required this.value,
    this.simplifiedFrom,
  });

  final String label;
  final String value;

  /// "Simplificámos isto para não ser reconhecido. Escolheu {simplifiedFrom}."
  final String? simplifiedFrom;
}

/// A folha do resumo público (006a): o mesmo objeto na pré-visualização, no
/// pedido do cliente e no resumo do mediador (`folha` sobre `papel`, régua
/// `fino`, raio `superficie`, sem sombra). Tipo em `subtitulo`, "Pedido
/// público em {distrito}", referência em `registo`, lista de definição
/// rótulo | valor e um pé em `registo`.
///
/// - [showSimplifications]: as marcas "Simplificámos isto…" (só o cliente;
///   o mediador nunca sabe o que foi simplificado, por isso nunca as mostra
///   mesmo que a linha as tenha).
/// - [selectable]: o texto pode ser selecionado (o cliente sim; o mediador
///   não, spec 5.3).
/// - [reference]: "7KQ-4M2"; nula mostra "Ref. atribuída ao publicar".
/// - [footer]: partes do pé ("Publicado hoje", "Ofertas: 0 de 3"…).
///
/// Largura de rótulo `colunaData`; em compacto (ou se a folha for estreita)
/// o rótulo fica por cima do valor. Semântica: cada linha é lida de uma vez
/// (rótulo, valor e a marca de simplificação).
class PublicSummarySheet extends StatelessWidget {
  const PublicSummarySheet({
    super.key,
    required this.title,
    required this.subtitle,
    required this.rows,
    this.reference,
    this.referenceFallback,
    this.footer = const [],
    this.showSimplifications = false,
    this.selectable = true,
  });

  final String title;
  final String subtitle;
  final List<SummarySheetRow> rows;
  final String? reference;

  /// Texto quando ainda não há referência ("Ref. atribuída ao publicar").
  final String? referenceFallback;
  final List<String> footer;
  final bool showSimplifications;
  final bool selectable;

  /// Largura mínima do interior para rótulo e valor lado a lado.
  static const double _sideBySide = 520;

  @override
  Widget build(BuildContext context) {
    final compact = AppBreakpoints.fromContext(context) == Breakpoint.compacto;
    final muted = AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final refText = reference != null ? 'Ref. $reference' : referenceFallback;

    final head = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          spacing: AppSpace.s16,
          runSpacing: AppSpace.s4,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: AppType.subtitulo),
            ),
            if (refText != null)
              Text(
                refText,
                style: AppType.registo.copyWith(color: AppColors.tintaMedia),
              ),
          ],
        ),
        const SizedBox(height: AppSpace.s4),
        Text(
          subtitle,
          style: AppType.corpo.copyWith(color: AppColors.tintaMedia),
        ),
      ],
    );

    final body = LayoutBuilder(
      builder: (context, c) {
        final side = c.maxWidth >= _sideBySide;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: AppSpace.s16),
            const AppRule(),
            for (final r in rows) ...[
              _Row(
                row: r,
                sideBySide: side,
                showMark: showSimplifications,
                markStyle: muted,
              ),
              const AppRule(),
            ],
            if (footer.isNotEmpty) ...[
              const SizedBox(height: AppSpace.s16),
              Wrap(
                spacing: AppSpace.s16,
                runSpacing: AppSpace.s4,
                children: [
                  for (final f in footer)
                    Text(
                      f,
                      style: AppType.registo.copyWith(
                        color: AppColors.tintaMedia,
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );

    final sheet = Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? AppSpace.s16 : AppSpace.s24),
      decoration: BoxDecoration(
        color: AppColors.folha,
        borderRadius: AppRadius.superficieBorda,
        border: Border.all(color: AppColors.regua, width: AppStroke.fino),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [head, body],
      ),
    );
    return Semantics(
      container: true,
      child: selectable ? SelectionArea(child: sheet) : sheet,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.row,
    required this.sideBySide,
    required this.showMark,
    required this.markStyle,
  });

  final SummarySheetRow row;
  final bool sideBySide;
  final bool showMark;
  final TextStyle markStyle;

  @override
  Widget build(BuildContext context) {
    final from = showMark ? row.simplifiedFrom : null;
    final label = Text(
      row.label,
      style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
    );
    final value = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(row.value, style: AppType.corpo),
        if (from != null) ...[
          const SizedBox(height: AppSpace.s8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ExcludeSemantics(
                child: Icon(
                  Icons.visibility_off,
                  size: AppSize.iconePequeno,
                  color: AppColors.tintaMedia,
                ),
              ),
              const SizedBox(width: AppSpace.s8),
              Expanded(
                child: Text(
                  'Simplificámos isto para não ser reconhecido. '
                  'Escolheu $from.',
                  style: markStyle,
                ),
              ),
            ],
          ),
        ],
      ],
    );
    final spoken = [
      row.label,
      row.value,
      if (from != null)
        'Simplificámos isto para não ser reconhecido. Escolheu $from.',
    ].join('. ');
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s12),
        child: sideBySide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: AppSize.colunaData,
                    child: Padding(
                      padding: const EdgeInsets.only(
                        top: AppSpace.s4 / 2,
                        right: AppSpace.s16,
                      ),
                      child: label,
                    ),
                  ),
                  Expanded(child: value),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  label,
                  const SizedBox(height: AppSpace.s4),
                  value,
                ],
              ),
      ),
    );
  }
}
