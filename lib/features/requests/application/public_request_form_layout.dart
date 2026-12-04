import '../domain/public_request_models.dart';

/// Secções do formulário do pedido público (03-design, ecrã 3). A secção 1
/// é sempre "Tipo de seguro"; as outras dependem do tipo. Os títulos são da
/// apresentação.
enum PublicFormSection {
  /// Automóvel 2: "Onde e quem".
  whereAndWho,

  /// Automóvel 3: "O carro".
  car,

  /// Automóvel 4: "O seguro".
  insurance,

  /// Multirriscos 2: "A casa".
  home,

  /// Multirriscos 3: "Quem faz o seguro".
  policyholder,

  /// Multirriscos 4: "Capitais".
  capitals,

  /// Tipo sem arrumação conhecida (aberto depois por dados): todos os
  /// campos pela ordem do resumo.
  other,
}

/// Uma secção com os campos que existem com as respostas atuais.
class PublicFormSectionFields {
  const PublicFormSectionFields(this.section, this.fields);

  final PublicFormSection section;
  final List<PublicRequestField> fields;
}

/// A ordem do formulário agrupa por assunto; a folha do resumo segue a
/// ordem da spec (A1 a A11, M1 a M11).
const Map<String, List<(PublicFormSection, List<String>)>> _layouts = {
  'automovel': [
    (PublicFormSection.whereAndWho, ['district', 'age', 'licence_years']),
    (PublicFormSection.car, ['vehicle', 'plate_year', 'fuel', 'use', 'garage']),
    (PublicFormSection.insurance, ['claims', 'cover', 'renewal_month']),
  ],
  'multirriscos_habitacao': [
    (
      PublicFormSection.home,
      [
        'district',
        'zone',
        'property_type',
        'area',
        'build_year',
        'works',
        'alarm',
      ],
    ),
    (PublicFormSection.policyholder, ['tenure', 'age']),
    (PublicFormSection.capitals, ['building_capital', 'contents_capital']),
  ],
};

/// As secções de [type] com os campos que existem com [answers] (M7 sai com
/// "Arrendatário"). Campos do catálogo que a arrumação não conhece vão para
/// o fim da última secção (o catálogo manda; nunca se perde um campo).
List<PublicFormSectionFields> publicFormSections(
  PublicRequestType type,
  Map<String, String> answers,
) {
  final active = {for (final f in type.activeFields(answers)) f.key: f};
  final layout = _layouts[type.code];
  if (layout == null) {
    return [
      PublicFormSectionFields(PublicFormSection.other, active.values.toList()),
    ];
  }
  final placed = <String>{};
  final out = <PublicFormSectionFields>[];
  for (final (section, keys) in layout) {
    out.add(
      PublicFormSectionFields(section, [for (final k in keys) ?active[k]]),
    );
    placed.addAll(keys);
  }
  final rest = [
    for (final f in active.values)
      if (!placed.contains(f.key)) f,
  ];
  if (rest.isNotEmpty) {
    final last = out.removeLast();
    out.add(PublicFormSectionFields(last.section, [...last.fields, ...rest]));
  }
  return out;
}

/// Os campos pela ordem do formulário (para os erros "Faltam n respostas" e
/// o scroll até à primeira em falta).
List<PublicRequestField> publicFormOrder(
  PublicRequestType type,
  Map<String, String> answers,
) => [for (final s in publicFormSections(type, answers)) ...s.fields];
