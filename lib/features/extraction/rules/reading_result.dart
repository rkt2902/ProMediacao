// Saída do motor de regras. O formato de `toPayload()` é o `p_reading` do RPC
// `save_document_reading` (contrato no cabeçalho da migração 004a).

import 'text_model.dart';
import 'validators.dart';

enum ReadingStatus {
  lido('lido'),
  falhou('falhou'),
  ilegivel('ilegivel'),
  saude('saude'),
  semLeitura('sem_leitura');

  const ReadingStatus(this.code);
  final String code;
}

enum ReadMethod {
  pdfText('pdf_text'),
  ocrMrz('ocr_mrz'),
  ocrPhoto('ocr_photo');

  const ReadMethod(this.code);
  final String code;
}

/// Um campo da ficha lido de um documento.
class ExtractedField {
  const ExtractedField({
    required this.key,
    required this.value,
    required this.method,
    this.page = 1,
    this.box,
    this.label,
    this.valid = true,
    this.validator,
  });

  /// Chave estável (`form_field_defs.field_key`), ex.: `tomador.nif`.
  final String key;

  /// Valor no formato canónico do servidor.
  final String value;
  final ReadMethod method;
  final int page;
  final BoxRect? box;

  /// Rótulo lido no documento (<= 100), se existir.
  final String? label;

  /// Passa as validações do motor (checksum, plausibilidade, formato).
  final bool valid;

  /// Validador do servidor para este campo (`form_field_defs.validator`).
  final String? validator;

  /// O servidor aceita o valor (então preenche o campo).
  bool get serverAccepts => Validators.serverAccepts(validator, value);

  /// Vai no `p_reading`? Valores inválidos para o servidor vão (ficam como
  /// candidato inválido, 4.3); valores que o servidor aceitaria mas o motor
  /// recusa (implausíveis) não vão, para não preencherem o campo.
  bool get sendable => valid || !serverAccepts;

  ExtractedField copyWith({String? value, ReadMethod? method}) =>
      ExtractedField(
        key: key,
        value: value ?? this.value,
        method: method ?? this.method,
        page: page,
        box: box,
        label: label,
        valid: valid,
        validator: validator,
      );

  Map<String, Object?> toJson() => {
    'key': key,
    'value': value,
    'page': page,
    if (box != null) 'box': box!.toJson(),
    if (label != null)
      'label': label!.length > 100 ? label!.substring(0, 100) : label,
    'method': method.code,
  };

  @override
  String toString() =>
      '$key=$value (${method.code}${valid ? '' : ', inválido'})';
}

/// Uma linha da tabela de coberturas.
class ExtractedCoverage {
  const ExtractedCoverage({
    required this.readLabel,
    this.canonicalKey,
    this.capital,
    this.franchise,
    this.page = 1,
    this.box,
  });

  /// Chave canónica (a-z0-9_) ou null = "Não reconhecida, associar".
  final String? canonicalKey;
  final String readLabel;

  /// Euro canónico ('185000,00'), ou null.
  final String? capital;

  /// Texto livre até 60 ('150 €', '10%', 'Sem franquia'), ou null.
  final String? franchise;
  final int page;
  final BoxRect? box;

  Map<String, Object?> toJson() => {
    'canonical_key': canonicalKey,
    'read_label': readLabel.length > 100
        ? readLabel.substring(0, 100)
        : readLabel,
    'capital': capital,
    'franchise': franchise,
    'page': page,
    if (box != null) 'box': box!.toJson(),
  };

  @override
  String toString() =>
      '${canonicalKey ?? '?'}[$readLabel] cap=$capital fr=$franchise';
}

/// Par rótulo-valor lido num documento (condições particulares) que não
/// ficou atribuído a nenhum campo nem cobertura ("Lido sem campo", D3).
/// Só em memória: nunca vai em `toPayload()` nem para o servidor.
class UnassignedPair {
  const UnassignedPair({
    required this.label,
    required this.value,
    this.page = 1,
    this.box,
  });

  /// Rótulo tal como está no documento.
  final String label;

  /// Valor lido (texto por normalizar).
  final String value;
  final int page;
  final BoxRect? box;

  @override
  String toString() => '$label=$value (p. $page)';
}

/// Provas da leitura de um CC, para saber que lado falta (cc_sides.dart).
class CcEvidence {
  const CcEvidence({
    this.mrzSeen = false,
    this.mrzValid = false,
    this.mrzExpired = false,
    this.nif = false,
    this.frontName = false,
    this.frontBirth = false,
    this.frontDocNumber = false,
    this.frontWords = 0,
  });

  /// Viram-se linhas com forma de MRZ.
  final bool mrzSeen;

  /// MRZ validada pelos dígitos de controlo.
  final bool mrzValid;

  /// MRZ validada e validade passada (bloqueio do cliente).
  final bool mrzExpired;

  /// NIF (válido) lido do verso.
  final bool nif;

  /// Campos lidos do texto da frente (não da MRZ).
  final bool frontName;
  final bool frontBirth;
  final bool frontDocNumber;

  /// Palavras típicas da frente reconhecidas.
  final int frontWords;

  int get frontFields =>
      (frontName ? 1 : 0) + (frontBirth ? 1 : 0) + (frontDocNumber ? 1 : 0);
}

/// Resultado da leitura de UM ficheiro.
class ReadingResult {
  ReadingResult({
    required this.docType,
    required this.status,
    this.method,
    List<ExtractedField> fields = const [],
    List<ExtractedCoverage> coverages = const [],
    this.insurerKey,
    this.insurerName,
    this.ccEvidence,
    List<String> warnings = const [],
    List<UnassignedPair> unassigned = const [],
  }) : fields = List.unmodifiable(fields),
       coverages = List.unmodifiable(coverages),
       unassigned = List.unmodifiable(unassigned),
       warnings = List.unmodifiable(warnings);

  factory ReadingResult.empty(String docType) =>
      ReadingResult(docType: docType, status: ReadingStatus.semLeitura);

  /// `a-z0-9_`: cc_verso, cc_frente, cc, caderneta_predial, dua,
  /// carta_frente, carta_verso, condicoes_particulares, sinistralidade,
  /// domicilio_fiscal, desconhecido.
  final String docType;
  final ReadingStatus status;
  final ReadMethod? method;
  final List<ExtractedField> fields;
  final List<ExtractedCoverage> coverages;

  /// Pares rótulo-valor sem campo nem cobertura (só CP). Só em memória: não
  /// entra em `toPayload()`.
  final List<UnassignedPair> unassigned;

  /// CP: seguradora reconhecida (`fidelidade`) ou null.
  final String? insurerKey;
  final String? insurerName;
  final CcEvidence? ccEvidence;

  /// Códigos de aviso (ex.: `cc_expirado`, `seguradora_nao_reconhecida`).
  final List<String> warnings;

  ExtractedField? field(String key) {
    for (final f in fields) {
      if (f.key == key) return f;
    }
    return null;
  }

  /// Valor do primeiro campo com a chave (ou null).
  String? valueOf(String key) => field(key)?.value;

  ReadingResult copyWith({List<ExtractedField>? fields}) => ReadingResult(
    docType: docType,
    status: status,
    method: method,
    fields: fields ?? this.fields,
    coverages: coverages,
    insurerKey: insurerKey,
    insurerName: insurerName,
    ccEvidence: ccEvidence,
    warnings: warnings,
    unassigned: unassigned,
  );

  /// `p_reading` de `save_document_reading` (máx. 200 campos e 100 coberturas).
  Map<String, Object?> toPayload() {
    final sendFields = fields.where((f) => f.sendable).take(200).toList();
    return {
      'status': status.code,
      'doc_type': docType,
      if (method != null) 'method': method!.code,
      'fields': [for (final f in sendFields) f.toJson()],
      'coverages': [for (final c in coverages.take(100)) c.toJson()],
    };
  }
}
