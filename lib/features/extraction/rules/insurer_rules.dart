// Regras de leitura do escritório: seguradora + tipo + rótulo -> campo ou
// cobertura. Só rótulos, nunca valores (4.15). O servidor recusa rótulos com
// forma de valor; `labelLooksLikeValue` espelha-o para a app avisar antes.

import 'field_reader.dart';
import 'validators.dart';

class InsurerRule {
  const InsurerRule({
    required this.insurerKey,
    required this.insuranceTypeCode,
    required this.sourceLabel,
    required this.targetKind,
    required this.targetKey,
  });

  final String insurerKey;
  final String insuranceTypeCode;
  final String sourceLabel;

  /// 'campo' (chave da ficha) ou 'cobertura' (chave canónica).
  final String targetKind;
  final String targetKey;

  bool get isField => targetKind == 'campo';
  bool get isCoverage => targetKind == 'cobertura';

  bool appliesTo(String? insurer, String? type) =>
      insurer == insurerKey && (type == null || type == insuranceTypeCode);
}

/// Espelho de `private.label_looks_like_value` da migração 004a.
bool labelLooksLikeValue(String label) {
  if (label.replaceAll(RegExp(r'[^0-9]'), '').length > 4) return true;
  if (RegExp(
    r'[0-9]{1,2}\s*[/.-]\s*[0-9]{1,2}\s*[/.-]\s*[0-9]{2,4}',
  ).hasMatch(label)) {
    return true;
  }
  if (label.contains('€')) return true;
  if (RegExp(r'[0-9]\s*eur', caseSensitive: false).hasMatch(label)) return true;
  if (RegExp(r'[0-9][.,][0-9]{2}([^0-9]|$)').hasMatch(label)) return true;
  if (RegExp(
        r'(^|[^a-z0-9])[a-z0-9]{2}-[a-z0-9]{2}-[a-z0-9]{2}([^a-z0-9]|$)',
        caseSensitive: false,
      ).hasMatch(label) &&
      RegExp(r'[0-9]').hasMatch(label)) {
    return true;
  }
  if (RegExp(r'(^|[^A-Za-z])[A-Z]{2}[0-9]{2}\s?[0-9A-Z]{4}').hasMatch(label)) {
    return true;
  }
  if (label.contains('@')) return true;
  return false;
}

/// Rótulo válido para uma regra: 2 a 100 caracteres, com letras, sem forma de
/// valor.
bool isValidRuleLabel(String label) {
  final l = label.trim().replaceAll(RegExp(r'\s+'), ' ');
  return l.length >= 2 &&
      l.length <= 100 &&
      RegExp(r'[A-Za-zÀ-ÿ]').hasMatch(l) &&
      !labelLooksLikeValue(l);
}

/// Especificações de campos acrescentadas pelas regras de campo que se
/// aplicam a esta seguradora e tipo.
List<FieldSpec> fieldSpecsFromRules(
  List<InsurerRule> rules,
  String? insurerKey,
  String? type,
) {
  return [
    for (final r in rules)
      if (r.isField &&
          r.appliesTo(insurerKey, type) &&
          isValidRuleLabel(r.sourceLabel))
        FieldSpec(
          r.targetKey,
          kindForKey(r.targetKey),
          [r.sourceLabel],
          multiLine:
              r.targetKey.endsWith('morada') ||
              r.targetKey.endsWith('morada_risco'),
        ),
  ];
}

/// Sinónimos acrescentados pelas regras de cobertura (rótulo dobrado -> chave).
Map<String, String> coverageSynonymsFromRules(
  List<InsurerRule> rules,
  String? insurerKey,
  String? type,
) {
  return {
    for (final r in rules)
      if (r.isCoverage &&
          r.appliesTo(insurerKey, type) &&
          isValidRuleLabel(r.sourceLabel))
        fold(r.sourceLabel).replaceAll(RegExp(r'\s+'), ' ').trim(): r.targetKey,
  };
}
