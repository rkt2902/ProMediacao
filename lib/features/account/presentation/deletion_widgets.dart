import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/format/dates.dart';

/// "13 dez 2026" com espaços não separáveis (a data não parte).
String nbDate(DateTime d) => AppDates.date(d).replaceAll(' ', '\u00A0');

/// Data em `registo` dentro de uma frase, sem partir.
TextSpan registoDate(DateTime d) =>
    TextSpan(text: nbDate(d), style: AppType.registo);

/// A data por extenso para a leitura de ecrã ("13 de dezembro de 2026").
String spokenDate(DateTime d) {
  const months = [
    'janeiro',
    'fevereiro',
    'março',
    'abril',
    'maio',
    'junho',
    'julho',
    'agosto',
    'setembro',
    'outubro',
    'novembro',
    'dezembro',
  ];
  final l = d.toLocal();
  return '${l.day} de ${months[l.month - 1]} de ${l.year}';
}

/// Hora em `registo` ("10:12").
TextSpan registoTime(DateTime d) =>
    TextSpan(text: AppDates.time(d), style: AppType.registo);

/// Largura do rótulo das listas de definição (DESIGN.md, "Listas de
/// definição").
enum DefinitionLabelWidth {
  /// `colunaNatureza` (120): "Quando".
  nature,

  /// `colunaData` (248; 200 em médio): "O que é apagado" e "O que fica
  /// conservado".
  field,
}

/// Linha rótulo | valor (com o porquê por baixo do valor). Em compacto o
/// rótulo vai por cima, a `s4`. Lida como "rótulo. valor. porquê".
class DeletionDefinitionRow extends StatelessWidget {
  const DeletionDefinitionRow({
    super.key,
    required this.label,
    required this.value,
    required this.semanticsValue,
    this.why,
    this.width = DefinitionLabelWidth.field,
  });

  final String label;
  final InlineSpan value;

  /// O valor lido pela leitura de ecrã (datas por extenso).
  final String semanticsValue;
  final String? why;
  final DefinitionLabelWidth width;

  @override
  Widget build(BuildContext context) {
    final bp = AppBreakpoints.fromContext(context);
    final labelStyle = width == DefinitionLabelWidth.nature
        ? AppType.rotulo.copyWith(color: AppColors.tintaMedia)
        : AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia);
    final l = Text(label, style: labelStyle);
    final v = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text.rich(TextSpan(style: AppType.corpo, children: [value])),
        if (why != null) ...[
          const SizedBox(height: AppSpace.s4),
          Text(
            why!,
            style: AppType.corpoPequeno.copyWith(color: AppColors.tintaMedia),
          ),
        ],
      ],
    );
    final double labelWidth = switch ((width, bp)) {
      (DefinitionLabelWidth.nature, _) => AppSize.colunaNatureza,
      // Médio: 200, a mesma medida da coluna de etapa.
      (DefinitionLabelWidth.field, Breakpoint.medio) => AppSize.colunaEtapa,
      (DefinitionLabelWidth.field, _) => AppSize.colunaData,
    };
    return Semantics(
      container: true,
      label: [label, semanticsValue, ?why].join('. '),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
        child: bp == Breakpoint.compacto
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  l,
                  const SizedBox(height: AppSpace.s4),
                  v,
                ],
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: labelWidth,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(
                        end: AppSpace.s12,
                        top: AppSpace.s4,
                      ),
                      child: l,
                    ),
                  ),
                  Expanded(child: v),
                ],
              ),
      ),
    );
  }
}

/// Linha de uma frase com ícone à esquerda (e apoio por baixo).
class DeletionIconRow extends StatelessWidget {
  const DeletionIconRow({
    super.key,
    required this.icon,
    required this.text,
    this.detail,
    this.iconColor = AppColors.tintaMedia,
    this.iconSize = AppSize.iconePequeno,
  });

  final IconData icon;
  final String text;
  final String? detail;
  final Color iconColor;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s4),
            child: ExcludeSemantics(
              child: Icon(icon, size: iconSize, color: iconColor),
            ),
          ),
          const SizedBox(width: AppSpace.s12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(text, style: AppType.corpo),
                if (detail != null) ...[
                  const SizedBox(height: AppSpace.s4),
                  Text(
                    detail!,
                    style: AppType.corpoPequeno.copyWith(
                      color: AppColors.tintaMedia,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
