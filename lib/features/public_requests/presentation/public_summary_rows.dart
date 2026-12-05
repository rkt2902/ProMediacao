import '../../../core/widgets/widgets.dart';
import '../../requests/domain/public_request_models.dart';

/// As linhas da folha pública a partir do resumo (o mesmo objeto nos três
/// sítios). As marcas de simplificação só passam se [PublicSummaryLine]
/// as tiver (só do lado do cliente) e a folha as mostrar.
List<SummarySheetRow> summaryRows(List<PublicSummaryLine> lines) => [
  for (final l in lines)
    SummarySheetRow(
      label: l.label,
      value: l.valueLabel,
      simplifiedFrom: l.simplified ? l.originalLabel : null,
    ),
];

/// "Braga" a partir da linha `district` do resumo (nula se não houver).
String? summaryDistrict(List<PublicSummaryLine> lines) {
  for (final l in lines) {
    if (l.key == 'district') return l.valueLabel;
  }
  return null;
}
