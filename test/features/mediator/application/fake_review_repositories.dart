import 'dart:async';

import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/domain/review_models.dart';
import 'package:promediacao/features/mediator/domain/review_repository.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

/// Base dos fakes: regista as chamadas, [failNext] falha uma vez,
/// [gates] seguram uma chamada até `complete()`.
mixin _Steps {
  final List<String> calls = [];
  final Map<String, ReviewFailure> failNext = {};
  final Map<String, Completer<void>> gates = {};

  Future<void> step(String name) async {
    calls.add(name);
    final g = gates[name];
    if (g != null) await g.future;
    final f = failNext.remove(name);
    if (f != null) throw f;
  }

  int count(String name) => calls.where((c) => c == name).length;
}

ReviewItemRow reviewRow(
  String id,
  int position, {
  ReviewStatus status = ReviewStatus.porRever,
  bool answered = true,
  bool covered = false,
  String? note,
  DateTime? reopenedAt,
  ItemKind kind = ItemKind.document,
  String? label,
}) => ReviewItemRow(
  requestItemId: id,
  position: position,
  kind: kind,
  label: label ?? id,
  covered: covered,
  answered: answered,
  status: status,
  round: 0,
  note: note,
  reopenedAt: reopenedAt,
);

class FakeReviewRepository with _Steps implements ReviewRepository {
  FakeReviewRepository(this.items, {this.onStage});

  List<ReviewItemRow> items;

  /// O pedido mudou de etapa (o fake dos pedidos acompanha).
  void Function(RequestStage stage)? onStage;
  final DateTime clock = DateTime.utc(2026, 12, 1, 15, 21);
  List<String>? lastAccepted;
  int? lastExpected;

  @override
  Future<List<ReviewItemRow>> review(String requestId) async {
    await step('review');
    return items;
  }

  @override
  Future<ReviewDecision> reviewItem(
    String requestItemId,
    ReviewAction action, {
    String? note,
  }) async {
    await step('reviewItem:${action.code}');
    final status = switch (action) {
      ReviewAction.aceitar => ReviewStatus.aceite,
      ReviewAction.pedirDeNovo => ReviewStatus.pedidoDeNovo,
      _ => ReviewStatus.porRever,
    };
    final d = ReviewDecision(
      requestItemId: requestItemId,
      status: status,
      note: action == ReviewAction.pedirDeNovo ? note : null,
      decidedAt: clock,
    );
    items = [
      for (final i in items)
        i.requestItemId == requestItemId ? i.withDecision(d) : i,
    ];
    return d;
  }

  @override
  Future<List<String>> acceptPending(
    String requestId,
    List<String> itemIds,
  ) async {
    await step('acceptPending');
    lastAccepted = itemIds;
    for (final id in itemIds) {
      await reviewItem(id, ReviewAction.aceitar);
    }
    return itemIds;
  }

  @override
  Future<ReopenSent> sendReopenRequests(
    String requestId,
    int expectedCount,
  ) async {
    await step('sendReopen');
    lastExpected = expectedCount;
    final n = items.where((i) => i.reopenPending).length;
    if (n == 0) throw const ReviewFailure(ReviewFailureKind.nothingToSend);
    if (n != expectedCount) {
      throw ReviewFailure(ReviewFailureKind.reviewChanged, count: n);
    }
    items = [
      for (final i in items)
        i.reopenPending
            ? i.withDecision(
                ReviewDecision(
                  requestItemId: i.requestItemId,
                  status: ReviewStatus.pedidoDeNovo,
                  note: i.note,
                  reopenedAt: clock,
                  decidedAt: clock,
                ),
              )
            : i,
    ];
    return ReopenSent(reopenedCount: n, notified: true);
  }

  @override
  Future<StageChange> startReview(String requestId) async {
    await step('startReview');
    final pending = items
        .where((i) => !i.covered && i.status != ReviewStatus.aceite)
        .length;
    if (pending > 0) {
      throw ReviewFailure(ReviewFailureKind.itemsPending, count: pending);
    }
    onStage?.call(RequestStage.inReview);
    return StageChange(
      requestId: requestId,
      stage: RequestStage.inReview,
      at: clock,
    );
  }

  @override
  Future<StageChange> markSentToInsurers(String requestId) async {
    await step('markSent');
    onStage?.call(RequestStage.sentToInsurers);
    return StageChange(
      requestId: requestId,
      stage: RequestStage.sentToInsurers,
      at: clock,
    );
  }
}

FormFieldRow formField(
  String key, {
  FormBlock block = FormBlock.tomador,
  int position = 100,
  bool required = false,
  String? validator,
  String? value,
  bool? valueValid,
  FieldOrigin? origin,
  FieldStatus status = FieldStatus.aConfirmar,
  SourceMethod? method,
  String? fileId,
  String? docType,
  bool inConflict = false,
  List<FormCandidate> candidates = const [],
  String? label,
}) => FormFieldRow(
  fieldKey: key,
  block: block,
  label: label ?? key,
  required: required,
  validator: validator,
  maxLen: key == 'seguro.observacoes' ? 1000 : 500,
  position: position,
  value: value,
  valueValid: valueValid ?? (value == null ? null : true),
  origin: origin,
  status: status,
  sourceMethod: method,
  sourceFileId: fileId,
  sourceDocType: docType,
  chosen: false,
  inConflict: inConflict,
  candidates: candidates,
);

class FakeFormRepository with _Steps implements FormRepository {
  FakeFormRepository({List<FormFieldRow>? fields, this.statusRow})
    : fields = fields ?? [];

  List<FormFieldRow> fields;
  FormStatus? statusRow;
  List<FormCoverage> coverageRows = [];
  List<FileReadingRow> readingRows = [];
  List<ExportRow> exportRows = [];
  final Map<String, Map<String, Object?>> savedReadings = {};
  final List<List<ClientAnswerMapping>> copied = [];
  final Map<String, String> savedFields = {};
  Map<String, String>? lastBulk;
  final List<ExportFormat> registered = [];
  final DateTime clock = DateTime.utc(2026, 12, 1, 15, 24);

  /// Leitura gravada: o servidor devolve este número de campos.
  int Function(Map<String, Object?> reading)? fieldCountOf;

  FormFieldRow? _f(String key) {
    for (final f in fields) {
      if (f.fieldKey == key) return f;
    }
    return null;
  }

  void _put(FormFieldRow row) => fields = [
    for (final f in fields)
      if (f.fieldKey == row.fieldKey) row else f,
  ];

  @override
  Future<List<FormFieldRow>> form(String requestId) async {
    await step('form');
    return fields;
  }

  @override
  Future<FormStatus?> status(String requestId) async {
    await step('status');
    return statusRow;
  }

  @override
  Future<List<FormCoverage>> coverages(String requestId) async {
    await step('coverages');
    return coverageRows;
  }

  @override
  Future<List<FileReadingRow>> readings(String requestId) async {
    await step('readings');
    return readingRows;
  }

  @override
  Future<List<ExportRow>> exports(String requestId) async {
    await step('exports');
    return exportRows;
  }

  @override
  Future<SavedReading> saveDocumentReading(
    String requestId,
    String fileId,
    Map<String, Object?> reading,
  ) async {
    await step('saveDocumentReading');
    savedReadings[fileId] = reading;
    final fs = reading['fields'] as List? ?? const [];
    final keys = {for (final f in fs) (f as Map)['key']};
    return SavedReading(
      fileId: fileId,
      status:
          ReadingOutcome.parse(reading['status']) ?? ReadingOutcome.falhou,
      fieldCount: fieldCountOf?.call(reading) ?? keys.length,
    );
  }

  @override
  Future<List<CopiedAnswer>> copyClientAnswers(
    String requestId,
    List<ClientAnswerMapping> map,
  ) async {
    await step('copyClientAnswers');
    copied.add(map);
    return [
      for (final m in map) CopiedAnswer(fieldKey: m.fieldKey, inConflict: false),
    ];
  }

  @override
  Future<SavedField> saveField(
    String requestId,
    String fieldKey,
    String value,
  ) async {
    await step('saveField');
    savedFields[fieldKey] = value;
    final f = _f(fieldKey);
    if (f == null) throw const ReviewFailure(ReviewFailureKind.invalidField);
    final saved = SavedField(
      fieldKey: fieldKey,
      value: value.isEmpty ? null : value,
      valueValid: value.isEmpty ? null : true,
      origin: FieldOrigin.mediador,
      status: FieldStatus.confirmado,
      updatedAt: clock,
    );
    _put(f.withSaved(saved));
    return saved;
  }

  @override
  Future<SavedField> chooseCandidate(String candidateId) async {
    await step('chooseCandidate');
    for (final f in fields) {
      for (final c in f.candidates) {
        if (c.id == candidateId) {
          if (!c.isValid) {
            throw const ReviewFailure(ReviewFailureKind.invalidCandidate);
          }
          final saved = SavedField(
            fieldKey: f.fieldKey,
            value: c.value,
            valueValid: true,
            origin: c.origin,
            status: FieldStatus.confirmado,
            chosen: true,
          );
          _put(f.withSaved(saved));
          return saved;
        }
      }
    }
    throw const ReviewFailure(ReviewFailureKind.candidateNotFound);
  }

  @override
  Future<ConfirmedField> confirmField(
    String requestId,
    String fieldKey,
    String seenValue,
  ) async {
    await step('confirmField');
    final f = _f(fieldKey);
    if (f == null || !f.hasValue || f.inConflict) {
      throw const ReviewFailure(ReviewFailureKind.fieldEmpty);
    }
    if (f.value != seenValue) {
      throw const ReviewFailure(ReviewFailureKind.fieldChanged);
    }
    _put(f.withStatus(FieldStatus.confirmado, clock));
    return ConfirmedField(
      fieldKey: fieldKey,
      status: FieldStatus.confirmado,
      confirmedAt: clock,
    );
  }

  @override
  Future<List<BulkConfirmResult>> confirmFields(
    String requestId,
    Map<String, String> seen,
  ) async {
    await step('confirmFields');
    lastBulk = seen;
    final out = <BulkConfirmResult>[];
    for (final e in seen.entries) {
      final f = _f(e.key);
      final BulkConfirmOutcome r;
      if (f == null) {
        r = BulkConfirmOutcome.inexistente;
      } else if (f.inConflict) {
        r = BulkConfirmOutcome.emConflito;
      } else if (f.isOcrPhoto) {
        r = BulkConfirmOutcome.ocrFoto;
      } else if (f.value != e.value) {
        r = BulkConfirmOutcome.alterado;
      } else {
        r = BulkConfirmOutcome.confirmado;
        _put(f.withStatus(FieldStatus.confirmado, clock));
      }
      out.add(BulkConfirmResult(e.key, r));
    }
    return out;
  }

  @override
  Future<SavedCoverage> saveCoverage(
    String requestId, {
    required CoverageAction action,
    String? coverageId,
    String? canonicalKey,
    String? capital,
    String? franchise,
  }) async {
    await step('saveCoverage:${action.code}');
    return SavedCoverage(
      coverageId: coverageId ?? 'cov-new',
      canonicalKey: canonicalKey,
      origin: FieldOrigin.mediador,
      status: action == CoverageAction.ignorar
          ? CoverageStatus.ignorada
          : CoverageStatus.confirmado,
    );
  }

  @override
  Future<ExportRecord> registerExport(
    String requestId,
    ExportFormat format,
    int expectedUnresolved,
  ) async {
    await step('registerExport');
    final read = statusRow?.readUnconfirmed ?? 0;
    if (read > 0) {
      throw ReviewFailure(ReviewFailureKind.unconfirmedReadFields, count: read);
    }
    final unresolved = statusRow?.unresolvedCount ?? 0;
    if (unresolved != expectedUnresolved) {
      throw ReviewFailure(ReviewFailureKind.formChanged, count: unresolved);
    }
    registered.add(format);
    exportRows = [
      ExportRow(
        id: 'e${registered.length}',
        format: format,
        exportedAt: clock,
        unresolvedCount: unresolved,
      ),
      ...exportRows,
    ];
    return ExportRecord(
      exportId: 'e${registered.length}',
      exportedAt: clock,
      unresolvedCount: unresolved,
    );
  }

  @override
  Future<List<FormMetric>> metrics(String requestId) async {
    await step('metrics');
    return const [];
  }
}

class FakeInsurerRulesRepository with _Steps implements InsurerRulesRepository {
  List<OfficeRule> rules = [];

  @override
  Future<List<OfficeRule>> list() async {
    await step('list');
    return rules;
  }

  @override
  Future<OfficeRule> create({
    required String insurerKey,
    required String insuranceTypeCode,
    required String sourceLabel,
    required String targetKind,
    required String targetKey,
  }) async {
    await step('create');
    final r = OfficeRule(
      ruleId: 'rule${rules.length + 1}',
      insurerKey: insurerKey,
      insuranceTypeCode: insuranceTypeCode,
      sourceLabel: sourceLabel,
      targetKind: targetKind,
      targetKey: targetKey,
    );
    rules = [...rules, r];
    return r;
  }

  @override
  Future<bool> delete(String ruleId) async {
    await step('delete');
    if (!rules.any((r) => r.ruleId == ruleId)) {
      throw const ReviewFailure(ReviewFailureKind.ruleNotFound);
    }
    rules = [
      for (final r in rules)
        if (r.ruleId != ruleId) r,
    ];
    return true;
  }
}

class FakeMediatorProfileRepository
    with _Steps
    implements MediatorProfileRepository {
  String? phone;

  @override
  Future<String?> myPhone() async {
    await step('myPhone');
    return phone;
  }

  @override
  Future<String?> setMyPhone(String value) async {
    await step('setMyPhone');
    if (value.isNotEmpty && !RegExp(r'^\+?[0-9]{9,15}$').hasMatch(value)) {
      throw const ReviewFailure(ReviewFailureKind.invalidPhone);
    }
    phone = value.isEmpty ? null : value;
    return phone;
  }
}
