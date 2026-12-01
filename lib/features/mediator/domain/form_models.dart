/// Ficha do pedido, leituras, coberturas, exportação e métricas (004a).
/// Espelham o contrato no topo de
/// `supabase/migrations/20261201120000_004a_review_sheet.sql` (e 004a2).
library;

import 'model_parsing.dart';

/// Origem de um valor ("Lido de …", "Escrito pelo cliente", "Editado pelo
/// mediador"); `ia` é da 004b e o servidor recusa-a.
enum FieldOrigin {
  documento('documento'),
  cliente('cliente'),
  mediador('mediador'),
  ia('ia');

  const FieldOrigin(this.code);
  final String code;

  static FieldOrigin? parse(Object? v) {
    for (final o in values) {
      if (o.code == v) return o;
    }
    return null;
  }
}

/// Como o valor chegou. `ocrPhoto` (carta e DUA em foto, 4.25) nunca entra
/// em "Confirmar todos os lidos".
enum SourceMethod {
  pdfText('pdf_text'),
  ocrMrz('ocr_mrz'),
  ocrPhoto('ocr_photo'),
  client('client'),
  mediator('mediator');

  const SourceMethod(this.code);
  final String code;

  static SourceMethod? parse(Object? v) {
    for (final m in values) {
      if (m.code == v) return m;
    }
    return null;
  }
}

enum FieldStatus {
  aConfirmar('a_confirmar'),
  confirmado('confirmado');

  const FieldStatus(this.code);
  final String code;

  static FieldStatus parse(Object? v) =>
      v == 'confirmado' ? confirmado : aConfirmar;
}

/// Bloco da ficha (Tomador, Seguro, Específicos do tipo).
enum FormBlock {
  tomador('tomador'),
  seguro('seguro'),
  especificos('especificos');

  const FormBlock(this.code);
  final String code;

  static FormBlock parse(Object? v) => switch (v) {
    'tomador' => tomador,
    'seguro' => seguro,
    _ => especificos,
  };
}

/// Caixa do valor na página, em fração (0..1), para redesenhar o recorte
/// (4.22: nada de recortes guardados).
class FieldBox {
  const FieldBox(this.x, this.y, this.w, this.h);

  final double x;
  final double y;
  final double w;
  final double h;

  static FieldBox? fromJson(Object? v) {
    if (v is! Map) return null;
    final x = parseDouble(v['x']);
    final y = parseDouble(v['y']);
    final w = parseDouble(v['w']);
    final h = parseDouble(v['h']);
    if (x == null || y == null || w == null || h == null) return null;
    return FieldBox(x, y, w, h);
  }

  static FieldBox? fromColumns(Map<String, dynamic> row) {
    final x = parseDouble(row['box_x']);
    final y = parseDouble(row['box_y']);
    final w = parseDouble(row['box_w']);
    final h = parseDouble(row['box_h']);
    if (x == null || y == null || w == null || h == null) return null;
    return FieldBox(x, y, w, h);
  }

  @override
  bool operator ==(Object other) =>
      other is FieldBox &&
      other.x == x &&
      other.y == y &&
      other.w == w &&
      other.h == h;

  @override
  int get hashCode => Object.hash(x, y, w, h);
}

/// Valor alternativo de um campo (conflito, valor lido inválido, 3.8, 4.3).
class FormCandidate {
  const FormCandidate({
    required this.id,
    required this.value,
    required this.origin,
    required this.isValid,
    this.sourceMethod,
    this.sourceDocType,
    this.sourceFileId,
    this.sourceItemId,
    this.page,
    this.box,
    this.label,
  });

  final String id;
  final String value;
  final FieldOrigin origin;
  final SourceMethod? sourceMethod;
  final String? sourceDocType;
  final String? sourceFileId;
  final String? sourceItemId;
  final int? page;
  final FieldBox? box;

  /// Rótulo lido no documento ("Prémio Comercial").
  final String? label;

  /// "Valor lido: {x} (inválido)" quando false.
  final bool isValid;

  static FormCandidate? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    final value = j['value'];
    final origin = FieldOrigin.parse(j['origin']);
    if (id is! String || value is! String || origin == null) return null;
    return FormCandidate(
      id: id,
      value: value,
      origin: origin,
      isValid: j['is_valid'] != false,
      sourceMethod: SourceMethod.parse(j['source_method']),
      sourceDocType: parseText(j['source_doc_type']),
      sourceFileId: parseText(j['source_file_id']),
      sourceItemId: parseText(j['source_item_id']),
      page: parseInt(j['page']),
      box: FieldBox.fromJson(j['box']),
      label: parseText(j['label']),
    );
  }
}

/// Estado de um campo para o ecrã (03-design, `FieldRow`).
enum FieldState {
  /// Opcional sem valor: nada por baixo.
  empty,

  /// Obrigatório sem valor (ou com valor inválido): "Em falta".
  missing,

  /// Lido de um documento, por confirmar (só na revisão final).
  readToConfirm,

  /// Escrito pelo cliente, por confirmar ("Confirmar" na ficha).
  clientToConfirm,

  /// "Confirmado".
  confirmed,

  /// "Em conflito": os documentos não dizem o mesmo.
  conflict,

  /// Sem valor e com um valor lido inválido ("Valor lido: … (inválido)").
  invalidCandidate,
}

/// Linha de `get_form`: um campo do tipo (mesmo vazio).
class FormFieldRow {
  const FormFieldRow({
    required this.fieldKey,
    required this.block,
    required this.label,
    required this.required,
    required this.maxLen,
    required this.position,
    required this.status,
    required this.chosen,
    required this.inConflict,
    this.validator,
    this.value,
    this.valueValid,
    this.origin,
    this.sourceMethod,
    this.sourceDocType,
    this.sourceFileId,
    this.sourceItemId,
    this.sourcePage,
    this.box,
    this.sourceLabel,
    this.candidates = const [],
    this.confirmedByName,
    this.confirmedAt,
    this.updatedAt,
  });

  final String fieldKey;
  final FormBlock block;
  final String label;
  final bool required;

  /// `nif`, `date`, `euro`, `decimal`, `int`, `year`, `matricula`, `vin`,
  /// `sim_nao`, `email`, `phone` ou null.
  final String? validator;

  /// 500 (1000 nas observações).
  final int maxLen;
  final int position;
  final String? value;

  /// false = guardado mas conta como em falta (3.6).
  final bool? valueValid;
  final FieldOrigin? origin;
  final FieldStatus status;
  final SourceMethod? sourceMethod;
  final String? sourceDocType;
  final String? sourceFileId;
  final String? sourceItemId;
  final int? sourcePage;
  final FieldBox? box;
  final String? sourceLabel;

  /// Escolhido pelo mediador num conflito ("Escolhido pelo mediador").
  final bool chosen;
  final bool inConflict;
  final List<FormCandidate> candidates;
  final String? confirmedByName;
  final DateTime? confirmedAt;
  final DateTime? updatedAt;

  bool get hasValue => value != null && value!.isNotEmpty;
  bool get isConfirmed => status == FieldStatus.confirmado;
  bool get isRead => origin == FieldOrigin.documento;
  bool get isOcrPhoto => sourceMethod == SourceMethod.ocrPhoto;

  /// SS e utente: "Sem validação automática: confira dígito a dígito."
  bool get withoutValidation =>
      fieldKey == 'tomador.seguranca_social' ||
      fieldKey == 'tomador.utente_saude';

  /// Valores lidos inválidos (4.3).
  List<FormCandidate> get invalidCandidates => [
    for (final c in candidates)
      if (!c.isValid) c,
  ];

  /// Opções de um conflito: os valores válidos diferentes.
  List<FormCandidate> get conflictOptions => [
    for (final c in candidates)
      if (c.isValid) c,
  ];

  /// Lido de um documento e ainda por confirmar (bloqueia a exportação).
  bool get readUnconfirmed => isRead && hasValue && !isConfirmed;

  /// Entra em "Confirmar todos os lidos" (4.19): exclui conflitos, vazios e
  /// os valores de OCR da carta e do DUA em foto (4.25).
  bool get bulkConfirmableRead => readUnconfirmed && !inConflict && !isOcrPhoto;

  /// Entra em "Confirmar todos (n)" do bloco (3.3): escrito pelo cliente.
  bool get bulkConfirmableClient =>
      origin == FieldOrigin.cliente && hasValue && !isConfirmed && !inConflict;

  /// Conta como em falta (obrigatório sem valor ou valor inválido).
  bool get isMissing =>
      !inConflict && required && (!hasValue || valueValid == false);

  FieldState get state {
    if (inConflict) return FieldState.conflict;
    if (!hasValue) {
      if (invalidCandidates.isNotEmpty) return FieldState.invalidCandidate;
      return required ? FieldState.missing : FieldState.empty;
    }
    if (isConfirmed) return FieldState.confirmed;
    if (origin == FieldOrigin.cliente) return FieldState.clientToConfirm;
    return FieldState.readToConfirm;
  }

  /// Copia com o estado confirmado pelo servidor (`confirm_form_field`).
  FormFieldRow withStatus(FieldStatus s, DateTime? at) => FormFieldRow(
    fieldKey: fieldKey,
    block: block,
    label: label,
    required: required,
    validator: validator,
    maxLen: maxLen,
    position: position,
    value: value,
    valueValid: valueValid,
    origin: origin,
    status: s,
    sourceMethod: sourceMethod,
    sourceDocType: sourceDocType,
    sourceFileId: sourceFileId,
    sourceItemId: sourceItemId,
    sourcePage: sourcePage,
    box: box,
    sourceLabel: sourceLabel,
    chosen: chosen,
    inConflict: inConflict,
    candidates: candidates,
    confirmedByName: confirmedByName,
    confirmedAt: at ?? confirmedAt,
    updatedAt: updatedAt,
  );

  /// Copia com o resultado de uma gravação do mediador.
  FormFieldRow withSaved(SavedField s) => FormFieldRow(
    fieldKey: fieldKey,
    block: block,
    label: label,
    required: required,
    validator: validator,
    maxLen: maxLen,
    position: position,
    value: s.value,
    valueValid: s.valueValid,
    origin: s.origin,
    status: s.status,
    sourceMethod: s.origin == FieldOrigin.mediador
        ? SourceMethod.mediator
        : sourceMethod,
    sourceDocType: s.origin == FieldOrigin.mediador ? null : sourceDocType,
    sourceFileId: s.origin == FieldOrigin.mediador ? null : sourceFileId,
    sourceItemId: s.origin == FieldOrigin.mediador ? null : sourceItemId,
    sourcePage: s.origin == FieldOrigin.mediador ? null : sourcePage,
    box: s.origin == FieldOrigin.mediador ? null : box,
    sourceLabel: s.origin == FieldOrigin.mediador ? null : sourceLabel,
    chosen: s.chosen ?? chosen,
    inConflict: false,
    candidates: candidates,
    confirmedByName: confirmedByName,
    confirmedAt: confirmedAt,
    updatedAt: s.updatedAt,
  );

  factory FormFieldRow.fromRow(Map<String, dynamic> row) {
    final key = row['field_key'];
    if (key is! String) throw const FormatException('Campo inválido');
    return FormFieldRow(
      fieldKey: key,
      block: FormBlock.parse(row['block']),
      label: parseText(row['label']) ?? key,
      required: row['required'] == true,
      validator: parseText(row['validator']),
      maxLen: parseInt(row['max_len']) ?? 500,
      position: parseInt(row['position']) ?? 0,
      value: row['value'] is String ? row['value'] as String : null,
      valueValid: row['value_valid'] is bool
          ? row['value_valid'] as bool
          : null,
      origin: FieldOrigin.parse(row['origin']),
      status: FieldStatus.parse(row['status']),
      sourceMethod: SourceMethod.parse(row['source_method']),
      sourceDocType: parseText(row['source_doc_type']),
      sourceFileId: parseText(row['source_file_id']),
      sourceItemId: parseText(row['source_item_id']),
      sourcePage: parseInt(row['source_page']),
      box: FieldBox.fromJson(row['box']),
      sourceLabel: parseText(row['source_label']),
      chosen: row['chosen'] == true,
      inConflict: row['in_conflict'] == true,
      candidates: [
        for (final c in parseList(row['candidates']))
          ?FormCandidate.fromJson(c),
      ],
      confirmedByName: parseText(row['confirmed_by_name']),
      confirmedAt: parseDate(row['confirmed_at']),
      updatedAt: parseDate(row['updated_at']),
    );
  }
}

/// Resposta de `save_form_field` e `choose_form_candidate`.
class SavedField {
  const SavedField({
    required this.fieldKey,
    required this.origin,
    required this.status,
    this.value,
    this.valueValid,
    this.updatedAt,
    this.chosen,
  });

  final String fieldKey;
  final String? value;
  final bool? valueValid;
  final FieldOrigin? origin;
  final FieldStatus status;
  final DateTime? updatedAt;
  final bool? chosen;

  factory SavedField.fromRow(Map<String, dynamic> row) {
    final key = row['field_key'];
    if (key is! String) throw const FormatException('Campo inválido');
    return SavedField(
      fieldKey: key,
      value: row['value'] is String ? row['value'] as String : null,
      valueValid: row['value_valid'] is bool
          ? row['value_valid'] as bool
          : null,
      origin: FieldOrigin.parse(row['origin']),
      status: FieldStatus.parse(row['status']),
      updatedAt: parseDate(row['updated_at']),
      chosen: row['chosen'] is bool ? row['chosen'] as bool : null,
    );
  }
}

/// Resposta de `confirm_form_field`.
class ConfirmedField {
  const ConfirmedField({
    required this.fieldKey,
    required this.status,
    this.confirmedAt,
  });

  final String fieldKey;
  final FieldStatus status;
  final DateTime? confirmedAt;

  factory ConfirmedField.fromRow(Map<String, dynamic> row) => ConfirmedField(
    fieldKey: '${row['field_key'] ?? ''}',
    status: FieldStatus.parse(row['status']),
    confirmedAt: parseDate(row['confirmed_at']),
  );
}

/// Resultado por campo de `confirm_form_fields_bulk`.
enum BulkConfirmOutcome {
  confirmado('confirmado'),
  jaConfirmado('ja_confirmado'),
  vazio('vazio'),
  emConflito('em_conflito'),
  alterado('alterado'),
  ocrFoto('ocr_foto'),
  inexistente('inexistente');

  const BulkConfirmOutcome(this.code);
  final String code;

  static BulkConfirmOutcome parse(Object? v) {
    for (final o in values) {
      if (o.code == v) return o;
    }
    return inexistente;
  }
}

class BulkConfirmResult {
  const BulkConfirmResult(this.fieldKey, this.outcome);

  final String fieldKey;
  final BulkConfirmOutcome outcome;

  factory BulkConfirmResult.fromRow(Map<String, dynamic> row) =>
      BulkConfirmResult(
        '${row['field_key'] ?? ''}',
        BulkConfirmOutcome.parse(row['result']),
      );
}

enum CoverageStatus {
  aConfirmar('a_confirmar'),
  confirmado('confirmado'),
  ignorada('ignorada');

  const CoverageStatus(this.code);
  final String code;

  static CoverageStatus parse(Object? v) => switch (v) {
    'confirmado' => confirmado,
    'ignorada' => ignorada,
    _ => aConfirmar,
  };
}

/// `save_form_coverage.p_action`.
enum CoverageAction {
  /// Confirma (e associa, com chave canónica).
  confirmar('confirmar'),
  ignorar('ignorar'),

  /// Nova cobertura escrita pelo mediador.
  acrescentar('acrescentar');

  const CoverageAction(this.code);
  final String code;
}

/// Linha de `form_coverages` (leitura direta).
class FormCoverage {
  const FormCoverage({
    required this.id,
    required this.origin,
    required this.status,
    this.canonicalKey,
    this.readLabel,
    this.capital,
    this.franchise,
    this.sourceMethod,
    this.sourceFileId,
    this.page,
    this.box,
    this.confirmedAt,
    this.createdAt,
  });

  static const columns =
      'id, canonical_key, read_label, capital, franchise, origin, '
      'source_method, source_file_id, source_page, box_x, box_y, box_w, '
      'box_h, status, confirmed_at, created_at';

  final String id;

  /// Null = "Não reconhecida, associar".
  final String? canonicalKey;
  final String? readLabel;

  /// Euro canónico ('185000,00').
  final String? capital;
  final String? franchise;
  final FieldOrigin origin;
  final SourceMethod? sourceMethod;
  final String? sourceFileId;
  final int? page;
  final FieldBox? box;
  final CoverageStatus status;
  final DateTime? confirmedAt;
  final DateTime? createdAt;

  bool get unassociated =>
      canonicalKey == null && status != CoverageStatus.ignorada;

  /// Bloqueia a exportação (coberturas lidas reconhecidas por confirmar).
  bool get readUnconfirmed =>
      origin == FieldOrigin.documento &&
      canonicalKey != null &&
      status == CoverageStatus.aConfirmar;

  factory FormCoverage.fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    if (id is! String) throw const FormatException('Cobertura inválida');
    return FormCoverage(
      id: id,
      canonicalKey: parseText(row['canonical_key']),
      readLabel: parseText(row['read_label']),
      capital: parseText(row['capital']),
      franchise: parseText(row['franchise']),
      origin: FieldOrigin.parse(row['origin']) ?? FieldOrigin.documento,
      sourceMethod: SourceMethod.parse(row['source_method']),
      sourceFileId: parseText(row['source_file_id']),
      page: parseInt(row['source_page']),
      box: FieldBox.fromColumns(row),
      status: CoverageStatus.parse(row['status']),
      confirmedAt: parseDate(row['confirmed_at']),
      createdAt: parseDate(row['created_at']),
    );
  }
}

/// Resposta de `save_form_coverage`.
class SavedCoverage {
  const SavedCoverage({
    required this.coverageId,
    required this.origin,
    required this.status,
    this.canonicalKey,
    this.capital,
    this.franchise,
  });

  final String coverageId;
  final String? canonicalKey;
  final String? capital;
  final String? franchise;
  final FieldOrigin origin;
  final CoverageStatus status;

  factory SavedCoverage.fromRow(Map<String, dynamic> row) {
    final id = row['coverage_id'];
    if (id is! String) throw const FormatException('Cobertura inválida');
    return SavedCoverage(
      coverageId: id,
      canonicalKey: parseText(row['canonical_key']),
      capital: parseText(row['capital']),
      franchise: parseText(row['franchise']),
      origin: FieldOrigin.parse(row['origin']) ?? FieldOrigin.mediador,
      status: CoverageStatus.parse(row['status']),
    );
  }
}

/// Resposta de `get_form_status` ("O que falta", 3.7; bloqueio 5.2).
class FormStatus {
  const FormStatus({
    required this.stage,
    this.itemsTotal = 0,
    this.itemsAccepted = 0,
    this.itemsPorRever = 0,
    this.itemsPedidoDeNovo = 0,
    this.requiredTotal = 0,
    this.requiredConfirmed = 0,
    this.missingOrInvalid = 0,
    this.conflicts = 0,
    this.readUnconfirmed = 0,
    this.readUnconfirmedOcrPhoto = 0,
    this.clientUnconfirmed = 0,
    this.coveragesUnassociated = 0,
    this.unresolvedCount = 0,
    this.exportCount = 0,
    this.lastExportAt,
  });

  /// 1 a 4.
  final int stage;
  final int itemsTotal;
  final int itemsAccepted;
  final int itemsPorRever;
  final int itemsPedidoDeNovo;
  final int requiredTotal;
  final int requiredConfirmed;
  final int missingOrInvalid;
  final int conflicts;

  /// Lidos por confirmar (campos + coberturas): bloqueia a exportação.
  final int readUnconfirmed;
  final int readUnconfirmedOcrPhoto;
  final int clientUnconfirmed;
  final int coveragesUnassociated;

  /// Pontos por resolver (5.3a).
  final int unresolvedCount;
  final int exportCount;
  final DateTime? lastExportAt;

  bool get exportBlocked => readUnconfirmed > 0;
  bool get exported => exportCount > 0;

  /// "Ficha completa".
  bool get complete => unresolvedCount == 0 && readUnconfirmed == 0;

  factory FormStatus.fromRow(Map<String, dynamic> row) => FormStatus(
    stage: parseInt(row['stage']) ?? 0,
    itemsTotal: parseInt(row['items_total']) ?? 0,
    itemsAccepted: parseInt(row['items_accepted']) ?? 0,
    itemsPorRever: parseInt(row['items_por_rever']) ?? 0,
    itemsPedidoDeNovo: parseInt(row['items_pedido_de_novo']) ?? 0,
    requiredTotal: parseInt(row['required_total']) ?? 0,
    requiredConfirmed: parseInt(row['required_confirmed']) ?? 0,
    missingOrInvalid: parseInt(row['missing_or_invalid']) ?? 0,
    conflicts: parseInt(row['conflicts']) ?? 0,
    readUnconfirmed: parseInt(row['read_unconfirmed']) ?? 0,
    readUnconfirmedOcrPhoto: parseInt(row['read_unconfirmed_ocr_photo']) ?? 0,
    clientUnconfirmed: parseInt(row['client_unconfirmed']) ?? 0,
    coveragesUnassociated: parseInt(row['coverages_unassociated']) ?? 0,
    unresolvedCount: parseInt(row['unresolved_count']) ?? 0,
    exportCount: parseInt(row['export_count']) ?? 0,
    lastExportAt: parseDate(row['last_export_at']),
  );
}

enum ExportFormat {
  pdf('pdf'),
  xlsx('xlsx');

  const ExportFormat(this.code);
  final String code;

  static ExportFormat? parse(Object? v) => switch (v) {
    'pdf' => pdf,
    'xlsx' => xlsx,
    _ => null,
  };
}

/// Resposta de `register_form_export`.
class ExportRecord {
  const ExportRecord({
    required this.exportId,
    required this.exportedAt,
    required this.unresolvedCount,
  });

  final String exportId;
  final DateTime exportedAt;
  final int unresolvedCount;

  factory ExportRecord.fromRow(Map<String, dynamic> row) {
    final id = row['export_id'];
    final at = parseDate(row['exported_at']);
    if (id is! String || at == null) {
      throw const FormatException('Exportação inválida');
    }
    return ExportRecord(
      exportId: id,
      exportedAt: at,
      unresolvedCount: parseInt(row['unresolved_count']) ?? 0,
    );
  }
}

/// Linha de `form_exports` ("Exportado em …").
class ExportRow {
  const ExportRow({
    required this.id,
    required this.format,
    required this.exportedAt,
    required this.unresolvedCount,
  });

  static const columns = 'id, format, unresolved_count, exported_at';

  final String id;
  final ExportFormat format;
  final DateTime exportedAt;
  final int unresolvedCount;

  static ExportRow? fromRow(Map<String, dynamic> row) {
    final id = row['id'];
    final format = ExportFormat.parse(row['format']);
    final at = parseDate(row['exported_at']);
    if (id is! String || format == null || at == null) return null;
    return ExportRow(
      id: id,
      format: format,
      exportedAt: at,
      unresolvedCount: parseInt(row['unresolved_count']) ?? 0,
    );
  }
}

/// Estado da leitura de um ficheiro guardado no servidor (`file_readings`).
enum ReadingOutcome {
  lido('lido'),
  falhou('falhou'),
  ilegivel('ilegivel'),
  saude('saude'),
  semLeitura('sem_leitura');

  const ReadingOutcome(this.code);
  final String code;

  static ReadingOutcome? parse(Object? v) {
    for (final o in values) {
      if (o.code == v) return o;
    }
    return null;
  }
}

/// Linha de `file_readings` (sem valores).
class FileReadingRow {
  const FileReadingRow({
    required this.fileId,
    required this.status,
    required this.fieldCount,
    this.docType,
    this.method,
    this.readAt,
  });

  static const columns =
      'file_id, status, doc_type, method, field_count, read_at';

  final String fileId;
  final ReadingOutcome status;
  final String? docType;
  final SourceMethod? method;
  final int fieldCount;
  final DateTime? readAt;

  static FileReadingRow? fromRow(Map<String, dynamic> row) {
    final id = row['file_id'];
    final status = ReadingOutcome.parse(row['status']);
    if (id is! String || status == null) return null;
    return FileReadingRow(
      fileId: id,
      status: status,
      docType: parseText(row['doc_type']),
      method: SourceMethod.parse(row['method']),
      fieldCount: parseInt(row['field_count']) ?? 0,
      readAt: parseDate(row['read_at']),
    );
  }
}

/// Resposta de `save_document_reading`.
class SavedReading {
  const SavedReading({
    required this.fileId,
    required this.status,
    this.fieldCount = 0,
    this.filledCount = 0,
    this.conflictCount = 0,
    this.invalidCount = 0,
    this.coverageCount = 0,
  });

  final String fileId;
  final ReadingOutcome status;

  /// Chaves distintas lidas ("Lido · n campos").
  final int fieldCount;
  final int filledCount;
  final int conflictCount;
  final int invalidCount;
  final int coverageCount;

  factory SavedReading.fromRow(Map<String, dynamic> row) {
    final id = row['file_id'];
    final status = ReadingOutcome.parse(row['status']);
    if (id is! String || status == null) {
      throw const FormatException('Leitura inválida');
    }
    return SavedReading(
      fileId: id,
      status: status,
      fieldCount: parseInt(row['field_count']) ?? 0,
      filledCount: parseInt(row['filled_count']) ?? 0,
      conflictCount: parseInt(row['conflict_count']) ?? 0,
      invalidCount: parseInt(row['invalid_count']) ?? 0,
      coverageCount: parseInt(row['coverage_count']) ?? 0,
    );
  }
}

/// Item Dado → campo da ficha (`copy_client_answers`, 3.5).
class ClientAnswerMapping {
  const ClientAnswerMapping(this.itemId, this.fieldKey);

  final String itemId;
  final String fieldKey;

  Map<String, String> toJson() => {'item_id': itemId, 'key': fieldKey};
}

/// Resposta de `copy_client_answers`.
class CopiedAnswer {
  const CopiedAnswer({
    required this.fieldKey,
    required this.inConflict,
    this.value,
  });

  final String fieldKey;
  final String? value;
  final bool inConflict;

  factory CopiedAnswer.fromRow(Map<String, dynamic> row) => CopiedAnswer(
    fieldKey: '${row['field_key'] ?? ''}',
    value: row['value'] is String ? row['value'] as String : null,
    inConflict: row['in_conflict'] == true,
  );
}

/// Linha de `get_form_metrics` (só contagens).
class FormMetric {
  const FormMetric({
    required this.docType,
    required this.method,
    required this.autoFilled,
    required this.confirmedUnchanged,
    required this.corrected,
  });

  final String docType;
  final String method;
  final int autoFilled;
  final int confirmedUnchanged;
  final int corrected;

  factory FormMetric.fromRow(Map<String, dynamic> row) => FormMetric(
    docType: '${row['doc_type'] ?? ''}',
    method: '${row['method'] ?? ''}',
    autoFilled: parseInt(row['auto_filled']) ?? 0,
    confirmedUnchanged: parseInt(row['confirmed_unchanged']) ?? 0,
    corrected: parseInt(row['corrected']) ?? 0,
  );
}

/// Regra de leitura do escritório (só rótulos, 4.15; `list_insurer_rules`).
class OfficeRule {
  const OfficeRule({
    required this.ruleId,
    required this.insurerKey,
    required this.insuranceTypeCode,
    required this.sourceLabel,
    required this.targetKind,
    required this.targetKey,
    this.createdByName,
    this.createdAt,
  });

  final String ruleId;
  final String insurerKey;
  final String insuranceTypeCode;

  /// «Prémio Total».
  final String sourceLabel;

  /// 'campo' ou 'cobertura'.
  final String targetKind;
  final String targetKey;
  final String? createdByName;
  final DateTime? createdAt;

  bool get isField => targetKind == 'campo';

  factory OfficeRule.fromRow(Map<String, dynamic> row) {
    final id = row['rule_id'];
    final insurer = row['insurer_key'];
    final type = row['insurance_type_code'];
    final label = row['source_label'];
    final kind = row['target_kind'];
    final key = row['target_key'];
    if (id is! String ||
        insurer is! String ||
        type is! String ||
        label is! String ||
        kind is! String ||
        key is! String) {
      throw const FormatException('Regra inválida');
    }
    return OfficeRule(
      ruleId: id,
      insurerKey: insurer,
      insuranceTypeCode: type,
      sourceLabel: label,
      targetKind: kind,
      targetKey: key,
      createdByName: parseText(row['created_by_name']),
      createdAt: parseDate(row['created_at']),
    );
  }
}
