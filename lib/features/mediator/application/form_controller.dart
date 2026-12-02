// Ficha do pedido e revisão final (004a, US 3, 4.19, 5.2 e 5.6; 03-design
// ecrãs 2 a 5): campos com origem e estado, gravação automática com "Por
// guardar" sem ligação, conflitos, confirmar (campo, bloco, todos os lidos),
// coberturas, regras de leitura e o registo da exportação. A geração do PDF
// e do Excel é da tarefa 5 (usa [FormController.snapshot]).

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../extraction/extraction.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/requests_repository.dart';
import '../../requests/domain/response_models.dart';
import '../../requests/domain/responses_repository.dart';
import '../domain/form_models.dart';
import '../domain/review_failure.dart';
import '../domain/review_repository.dart';
import 'reading_payload.dart';
import 'reading_session.dart';

enum FormLoad { loading, ready, noAccess, error }

/// Estado de gravação de um campo (vocabulário "Feedback e estados").
enum FieldSavePhase {
  /// Nada por gravar.
  idle,

  /// Escrito, à espera de 1 s sem escrever.
  editing,

  /// "A guardar…".
  saving,

  /// "Guardado às {hora}".
  saved,

  /// "Por guardar" (sem ligação; grava quando voltar).
  pending,

  /// "Não guardado: a ligação falhou. O que escreveu continua no campo."
  failed,
}

class FieldSaveState {
  const FieldSaveState(this.phase, {this.savedAt, this.failure});

  static const idle = FieldSaveState(FieldSavePhase.idle);

  final FieldSavePhase phase;
  final DateTime? savedAt;
  final ReviewFailure? failure;
}

/// Uma linha de "O que falta" (3.7), por ordem de importância.
enum MissingKind {
  /// "n campos lidos por confirmar · revisão final" (agregada).
  readToConfirm,

  /// "m coberturas lidas por confirmar · coberturas" (agregada; a tabela de
  /// coberturas, não a revisão final).
  coverageReadToConfirm,
  conflict,
  invalidCandidate,
  invalidValue,
  missing,
  clientToConfirm,
  coverageUnassociated,
  itemNotAccepted,
}

class MissingPoint {
  const MissingPoint(this.kind, {this.fieldKey, this.count = 1});

  final MissingKind kind;

  /// Campo a que "O que falta" leva (null nas linhas agregadas).
  final String? fieldKey;
  final int count;
}

/// Grupo da revisão final: um por documento (ficheiro), mais "Para
/// completar à mão" (`fileId` null).
class FinalReviewGroup {
  const FinalReviewGroup({
    required this.fields,
    this.fileId,
    this.fileName,
    this.docType,
  });

  final String? fileId;
  final String? fileName;
  final String? docType;
  final List<FormFieldRow> fields;
}

/// Resultado de "Confirmar todos os lidos" / "Confirmar todos (n)".
class BulkConfirmSummary {
  const BulkConfirmSummary(this.results);

  final List<BulkConfirmResult> results;

  int get confirmed =>
      results.where((r) => r.outcome == BulkConfirmOutcome.confirmado).length;

  /// Mudaram entretanto (o mediador volta a ver).
  int get changed =>
      results.where((r) => r.outcome == BulkConfirmOutcome.alterado).length;
}

/// Exportação (5.1 a 5.6): o ecrã gera o ficheiro e chama [registerExport]
/// ANTES de o descarregar.
enum ExportBlock {
  /// Pode exportar (talvez com pontos por resolver, 5.3a).
  none,

  /// "Confirme os n campos lidos para poder exportar." (5.2).
  readUnconfirmed,

  /// Sem ligação / etapa 1 / a carregar.
  unavailable,
}

/// Dados para gerar o PDF e o Excel (tarefa 5): tudo o que a ficha mostra.
class FormSnapshot {
  const FormSnapshot({
    required this.detail,
    required this.fields,
    required this.coverages,
    required this.documents,
    required this.status,
  });

  final RequestDetail detail;
  final List<FormFieldRow> fields;
  final List<FormCoverage> coverages;

  /// Linhas das respostas ("Documentos recebidos").
  final List<ResponseRow> documents;
  final FormStatus? status;
}

class FormController extends ChangeNotifier {
  FormController({
    required this.requestId,
    required this._requests,
    required this._responses,
    required this._form,
    required this._rules,
    required this._connectivity,
    this.reading,
    this.saveDelay = const Duration(seconds: 1),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _connectivity.addListener(_onConnectivity);
    reading?.addListener(_onReading);
  }

  final String requestId;
  final RequestsRepository _requests;
  final ResponsesRepository _responses;
  final FormRepository _form;
  final InsurerRulesRepository _rules;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;

  /// Leitura dos documentos (aviso "A ler n documentos", documento ao lado).
  final ReadingSession? reading;

  /// "1 s sem escrever" (3.2).
  final Duration saveDelay;

  FormLoad _load = FormLoad.loading;
  RequestDetail? _detail;
  List<FormFieldRow> _fields = const [];
  List<FormCoverage> _coverages = const [];
  List<ResponseRow> _rows = const [];
  FormStatus? _status;
  List<ExportRow> _exports = const [];
  final Map<String, String> _drafts = {};
  final Map<String, FieldSaveState> _save = {};
  final Map<String, Timer> _timers = {};
  final Set<String> _blurred = {};
  final Set<String> _busy = {};
  final Map<String, ReviewFailure> _failures = {};
  bool _bulkBusy = false;
  ReviewFailure? _actionFailure;
  ExportFormat? _exporting;
  ExportRecord? _lastExport;
  List<OfficeRule> _officeRules = const [];
  int _seenRevision = 0;
  bool _disposed = false;

  FormLoad get load => _load;
  RequestDetail? get detail => _detail;
  RequestStage? get stage => _detail?.stage;
  List<FormFieldRow> get fields => _fields;
  List<FormCoverage> get coverages => _coverages;
  FormStatus? get status => _status;
  List<ExportRow> get exports => _exports;
  ReviewFailure? get actionFailure => _actionFailure;
  bool get bulkBusy => _bulkBusy;
  bool get online => _connectivity.online;

  /// Escrever: etapa 2 ou 3 (etapa 4: só leitura e exportar, 6.3).
  bool get editable =>
      _load == FormLoad.ready &&
      (stage == RequestStage.documentsSent || stage == RequestStage.inReview);

  /// Confirmar, escolher, coberturas, regras: também com ligação.
  bool get canConfirm => editable && online;

  FormFieldRow? field(String key) {
    for (final f in _fields) {
      if (f.fieldKey == key) return f;
    }
    return null;
  }

  List<FormFieldRow> fieldsOf(FormBlock block) => [
    for (final f in _fields)
      if (f.block == block) f,
  ];

  /// "0 de 4 obrigatórios" do bloco.
  ({int confirmed, int total}) requiredOf(FormBlock block) {
    final req = fieldsOf(block).where((f) => f.required).toList();
    return (
      confirmed: req
          .where((f) => f.isConfirmed && f.hasValue && f.valueValid != false)
          .length,
      total: req.length,
    );
  }

  /// "Confirmar todos (n)" do bloco: só os escritos pelo cliente (3.3).
  List<FormFieldRow> clientConfirmable(FormBlock block) => [
    for (final f in fieldsOf(block))
      if (f.bulkConfirmableClient && !_drafts.containsKey(f.fieldKey)) f,
  ];

  /// Texto do campo (o que está a ser escrito, ou o valor do servidor).
  String textOf(String key) => _drafts[key] ?? field(key)?.value ?? '';

  FieldSaveState saveStateOf(String key) => _save[key] ?? FieldSaveState.idle;

  ReviewFailure? failureOf(String key) => _failures[key];
  bool isBusy(String key) => _busy.contains(key);

  /// Erro de formato ao sair do campo (3.6: "O NIF não é válido"); o valor
  /// guarda-se na mesma.
  bool formatError(String key) {
    if (!_blurred.contains(key)) return false;
    final f = field(key);
    final text = textOf(key).trim();
    if (f == null || text.isEmpty || f.validator == null) return false;
    return !Validators.serverAccepts(f.validator, text);
  }

  // ---- "O que falta" (3.7) e exportação ------------------------------------

  /// Campos lidos por confirmar (fora os que estão a ser escritos).
  List<FormFieldRow> get readUnconfirmed => [
    for (final f in _fields)
      if (f.readUnconfirmed && !_drafts.containsKey(f.fieldKey)) f,
  ];

  /// Coberturas lidas e reconhecidas por confirmar (a revisão final não as
  /// mostra: confirmam-se por linha na tabela).
  int get coveragesToConfirm =>
      _coverages.where((c) => c.readUnconfirmed).length;

  /// Campos lidos por confirmar, sem as coberturas (o servidor junta os dois
  /// em `read_unconfirmed`).
  int get readFieldsToConfirm {
    final total = _status?.readUnconfirmed;
    if (total == null) return readUnconfirmed.length;
    final n = total - coveragesToConfirm;
    return n < 0 ? 0 : n;
  }

  List<MissingPoint> get whatsMissing {
    final out = <MissingPoint>[];
    final read = readFieldsToConfirm;
    if (read > 0) out.add(MissingPoint(MissingKind.readToConfirm, count: read));
    final cov = coveragesToConfirm;
    if (cov > 0) {
      out.add(MissingPoint(MissingKind.coverageReadToConfirm, count: cov));
    }
    for (final f in _fields) {
      switch (f.state) {
        case FieldState.conflict:
          out.add(MissingPoint(MissingKind.conflict, fieldKey: f.fieldKey));
        case FieldState.invalidCandidate:
          out.add(
            MissingPoint(MissingKind.invalidCandidate, fieldKey: f.fieldKey),
          );
        case FieldState.missing:
          out.add(MissingPoint(MissingKind.missing, fieldKey: f.fieldKey));
        case FieldState.clientToConfirm:
          out.add(
            MissingPoint(MissingKind.clientToConfirm, fieldKey: f.fieldKey),
          );
        case FieldState.confirmed:
        case FieldState.readToConfirm:
          if (f.hasValue && f.valueValid == false) {
            out.add(
              MissingPoint(MissingKind.invalidValue, fieldKey: f.fieldKey),
            );
          }
        case FieldState.empty:
          break;
      }
    }
    final unassociated = _coverages.where((c) => c.unassociated).length;
    if (unassociated > 0) {
      out.add(
        MissingPoint(MissingKind.coverageUnassociated, count: unassociated),
      );
    }
    final notAccepted =
        (_status?.itemsTotal ?? 0) - (_status?.itemsAccepted ?? 0);
    if (notAccepted > 0) {
      out.add(MissingPoint(MissingKind.itemNotAccepted, count: notAccepted));
    }
    return out;
  }

  /// "Ficha completa".
  bool get complete => _status?.complete ?? whatsMissing.isEmpty;

  ExportBlock get exportBlock {
    if (_load != FormLoad.ready ||
        !online ||
        stage == null ||
        stage == RequestStage.created) {
      return ExportBlock.unavailable;
    }
    return (_status?.readUnconfirmed ?? readUnconfirmed.length) > 0
        ? ExportBlock.readUnconfirmed
        : ExportBlock.none;
  }

  /// Pontos por resolver para "Exportar mesmo assim?" (5.3a).
  int get unresolvedCount => _status?.unresolvedCount ?? 0;

  /// Formato a gerar ("A gerar PDF…").
  ExportFormat? get exporting => _exporting;
  ExportRecord? get lastExport => _lastExport;

  FormSnapshot? get snapshot => _detail == null
      ? null
      : FormSnapshot(
          detail: _detail!,
          fields: _fields,
          coverages: _coverages,
          documents: _rows,
          status: _status,
        );

  /// Nome do ficheiro (para "Lido de …").
  String? fileName(String? fileId) {
    if (fileId == null) return null;
    for (final r in _rows) {
      for (final f in r.files) {
        if (f.fileId == fileId) return f.name;
      }
    }
    return null;
  }

  // ---- Revisão final (4.19) ------------------------------------------------

  /// Grupos por documento com os campos lidos (por confirmar, confirmados
  /// lidos e conflitos), e no fim "Para completar à mão".
  List<FinalReviewGroup> get finalReviewGroups {
    final byFile = <String, List<FormFieldRow>>{};
    final order = <String>[];
    final byHand = <FormFieldRow>[];
    for (final f in _fields) {
      final docCandidates = [
        for (final c in f.candidates)
          if (c.origin == FieldOrigin.documento) c,
      ];
      String? file;
      if (f.isRead) {
        file = f.sourceFileId;
      } else if (f.inConflict && docCandidates.isNotEmpty) {
        file = docCandidates.first.sourceFileId;
      } else if (!f.hasValue && f.invalidCandidates.isNotEmpty) {
        byHand.add(f);
        continue;
      }
      if (file == null) continue;
      if (!byFile.containsKey(file)) order.add(file);
      (byFile[file] ??= []).add(f);
    }
    return [
      for (final id in order)
        FinalReviewGroup(
          fileId: id,
          fileName: fileName(id),
          docType: byFile[id]!.first.sourceDocType,
          fields: byFile[id]!,
        ),
      if (byHand.isNotEmpty) FinalReviewGroup(fields: byHand),
    ];
  }

  /// Há revisão final (sem campos lidos não se abre).
  bool get hasFinalReview => _fields.any(
    (f) =>
        f.isRead || f.candidates.any((c) => c.origin == FieldOrigin.documento),
  );

  /// "Confirmar todos os lidos (n)": exclui conflitos, vazios e OCR da
  /// carta e do DUA em foto (4.25).
  List<FormFieldRow> get bulkReadConfirmable => [
    for (final f in _fields)
      if (f.bulkConfirmableRead && !_drafts.containsKey(f.fieldKey)) f,
  ];

  /// "Fica de fora 1 campo em conflito." (e os de OCR a confirmar um a um).
  int get readExcludedConflicts =>
      _fields.where((f) => f.inConflict && _hasDocCandidates(f)).length;
  int get readExcludedOcrPhoto =>
      _fields.where((f) => f.readUnconfirmed && f.isOcrPhoto).length;

  /// "3 de 10 confirmados" (campos lidos).
  ({int confirmed, int total}) get readProgress {
    final read = [
      for (final f in _fields)
        if (f.isRead || (f.inConflict && _hasDocCandidates(f))) f,
    ];
    return (
      confirmed: read.where((f) => f.isConfirmed && f.hasValue).length,
      total: read.length,
    );
  }

  static bool _hasDocCandidates(FormFieldRow f) =>
      f.candidates.any((c) => c.origin == FieldOrigin.documento);

  // ---- Carga ----------------------------------------------------------------

  Future<void> start() async {
    if (_detail == null) {
      _load = FormLoad.loading;
      _emit();
    }
    try {
      final d = await _requests.request(requestId);
      if (d == null) {
        _load = FormLoad.noAccess;
        _emit();
        return;
      }
      _detail = d;
      if (d.stage == RequestStage.created) {
        // Etapa 1: sem ficha (1.4).
        _load = FormLoad.noAccess;
        _emit();
        return;
      }
      await _reload();
      _connectivity.reportReachable();
      _load = FormLoad.ready;
      unawaited(reading?.start());
      unawaited(_loadRules());
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_fields.isEmpty) {
        _load = f.kind == RequestFailureKind.notFound
            ? FormLoad.noAccess
            : FormLoad.error;
      }
    } on ReviewFailure catch (f) {
      _report(f);
      if (_load != FormLoad.noAccess && _fields.isEmpty) _load = FormLoad.error;
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_fields.isEmpty) _load = FormLoad.error;
    }
    _emit();
  }

  Future<void> _reload() async {
    final results = await Future.wait<Object?>([
      _form.form(requestId),
      _form.status(requestId),
      _form.coverages(requestId),
      _responses.responses(requestId),
      _form.exports(requestId),
    ]);
    final fields = results[0]! as List<FormFieldRow>;
    if (fields.isEmpty) {
      // Sem acesso (a retirada esconde a ficha de imediato, 3.9).
      throw const ReviewFailure(ReviewFailureKind.requestNotFound);
    }
    _fields = fields;
    _status = results[1] as FormStatus?;
    _coverages = results[2]! as List<FormCoverage>;
    _rows = results[3]! as List<ResponseRow>;
    _exports = results[4]! as List<ExportRow>;
  }

  /// Volta a ler a ficha (o que está a ser escrito fica no campo).
  Future<void> refresh() async {
    try {
      await _reload();
      _connectivity.reportReachable();
    } on ReviewFailure catch (f) {
      _report(f);
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    _emit();
  }

  Future<void> _refreshStatus() async {
    try {
      _status = await _form.status(requestId) ?? _status;
    } on ReviewFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  void _onReading() {
    final r = reading;
    if (r == null || _disposed) return;
    if (r.noAccess) {
      _load = FormLoad.noAccess;
    } else if (r.revision != _seenRevision && _load == FormLoad.ready) {
      _seenRevision = r.revision;
      unawaited(refresh());
    }
    _emit();
  }

  // ---- Escrever (3.2) -------------------------------------------------------

  /// O mediador escreve: guarda-se sozinho depois de [saveDelay].
  void edit(String key, String text) {
    final f = field(key);
    if (f == null || !editable) return;
    _drafts[key] = text;
    _failures.remove(key);
    _timers[key]?.cancel();
    if (text.length > f.maxLen) {
      _save[key] = FieldSaveState(
        FieldSavePhase.failed,
        failure: ReviewFailure(ReviewFailureKind.valueTooLong, limit: f.maxLen),
      );
      _emit();
      return;
    }
    _save[key] = const FieldSaveState(FieldSavePhase.editing);
    _timers[key] = Timer(saveDelay, () => unawaited(flush(key)));
    _emit();
  }

  /// Saiu do campo: valida o formato (3.6) e grava já.
  Future<void> blur(String key) async {
    _blurred.add(key);
    _emit();
    if (_drafts.containsKey(key)) await flush(key);
  }

  /// Grava o que estiver por gravar no campo. `true` = gravado (ou nada a
  /// gravar).
  Future<bool> flush(String key) async {
    _timers.remove(key)?.cancel();
    final text = _drafts[key];
    final f = field(key);
    if (text == null || f == null) return true;
    if (text.length > f.maxLen) return false;
    if (!online) {
      _save[key] = const FieldSaveState(FieldSavePhase.pending);
      _emit();
      return false;
    }
    _save[key] = const FieldSaveState(FieldSavePhase.saving);
    _emit();
    try {
      final saved = await _form.saveField(requestId, key, text);
      _connectivity.reportReachable();
      // Só sai do rascunho se ninguém escreveu entretanto.
      if (_drafts[key] == text) _drafts.remove(key);
      _replace(f.withSaved(saved));
      _save[key] = FieldSaveState(
        FieldSavePhase.saved,
        savedAt: saved.updatedAt ?? _now(),
      );
      unawaited(_refreshStatus());
      return true;
    } on ReviewFailure catch (e) {
      _report(e);
      // Sem rede: "Por guardar" e grava quando a ligação voltar.
      _save[key] = FieldSaveState(
        e.kind == ReviewFailureKind.network
            ? FieldSavePhase.pending
            : FieldSavePhase.failed,
        failure: e,
      );
      return false;
    } finally {
      _emit();
    }
  }

  /// Há alterações por guardar (sair do ecrã avisa).
  bool get hasUnsaved => _drafts.isNotEmpty;

  void _onConnectivity() {
    if (_disposed) return;
    if (online) {
      for (final e in _save.entries.toList()) {
        if (e.value.phase == FieldSavePhase.pending) unawaited(flush(e.key));
      }
    }
    _emit();
  }

  void _replace(FormFieldRow row) {
    _fields = [
      for (final f in _fields)
        if (f.fieldKey == row.fieldKey) row else f,
    ];
  }

  // ---- Confirmar e escolher (3.3, 3.8, 4.19) -------------------------------

  /// "Confirmar" num campo (cliente na ficha; lido na revisão final).
  Future<ReviewFailure?> confirm(String key) async {
    final f = field(key);
    if (f == null || !f.hasValue) {
      return const ReviewFailure(ReviewFailureKind.fieldEmpty);
    }
    return _fieldAction(key, () async {
      final c = await _form.confirmField(requestId, key, f.value!);
      _replace(f.withStatus(c.status, c.confirmedAt));
    });
  }

  /// Escolher um valor num conflito ("Escolhido pelo mediador").
  Future<ReviewFailure?> choose(String key, String candidateId) {
    final f = field(key);
    if (f == null) {
      return Future.value(
        const ReviewFailure(ReviewFailureKind.candidateNotFound),
      );
    }
    return _fieldAction(key, () async {
      final saved = await _form.chooseCandidate(candidateId);
      _replace(f.withSaved(saved));
    });
  }

  Future<ReviewFailure?> _fieldAction(
    String key,
    Future<void> Function() body,
  ) async {
    if (!canConfirm) return const ReviewFailure(ReviewFailureKind.network);
    if (_busy.contains(key)) return null;
    _busy.add(key);
    _failures.remove(key);
    _emit();
    try {
      await body();
      _connectivity.reportReachable();
      unawaited(_refreshStatus());
      return null;
    } on ReviewFailure catch (e) {
      _failures[key] = e;
      _report(e);
      if (e.kind == ReviewFailureKind.fieldChanged ||
          e.kind == ReviewFailureKind.fieldEmpty ||
          e.kind == ReviewFailureKind.candidateNotFound ||
          e.kind == ReviewFailureKind.wrongStage) {
        await refresh();
      }
      return e;
    } finally {
      _busy.remove(key);
      _emit();
    }
  }

  /// "Confirmar todos (n)" do bloco (só escritos pelo cliente, 3.3).
  Future<BulkConfirmSummary?> confirmBlock(FormBlock block) =>
      _bulk(clientConfirmable(block));

  /// "Confirmar todos os lidos (n)" da revisão final (4.19).
  Future<BulkConfirmSummary?> confirmAllRead() => _bulk(bulkReadConfirmable);

  Future<BulkConfirmSummary?> _bulk(List<FormFieldRow> rows) async {
    if (rows.isEmpty || _bulkBusy) return null;
    if (!canConfirm) {
      _actionFailure = const ReviewFailure(ReviewFailureKind.network);
      _emit();
      return null;
    }
    _bulkBusy = true;
    _actionFailure = null;
    _emit();
    try {
      final results = await _form.confirmFields(requestId, {
        for (final f in rows) f.fieldKey: f.value!,
      });
      _connectivity.reportReachable();
      await _reload();
      return BulkConfirmSummary(results);
    } on ReviewFailure catch (e) {
      _actionFailure = e;
      _report(e);
      return null;
    } finally {
      _bulkBusy = false;
      _emit();
    }
  }

  // ---- Coberturas (4.14) ----------------------------------------------------

  /// Confirmar (e associar a uma cobertura canónica).
  Future<ReviewFailure?> confirmCoverage(
    String coverageId, {
    String? canonicalKey,
    String? capital,
    String? franchise,
  }) => _coverageAction(
    'cov:$coverageId',
    () => _form.saveCoverage(
      requestId,
      action: CoverageAction.confirmar,
      coverageId: coverageId,
      canonicalKey: canonicalKey,
      capital: capital,
      franchise: franchise,
    ),
  );

  /// "Ignorar" / "Ignorar esta linha".
  Future<ReviewFailure?> ignoreCoverage(String coverageId) => _coverageAction(
    'cov:$coverageId',
    () => _form.saveCoverage(
      requestId,
      action: CoverageAction.ignorar,
      coverageId: coverageId,
    ),
  );

  /// "Acrescentar cobertura".
  Future<ReviewFailure?> addCoverage({
    required String canonicalKey,
    String? capital,
    String? franchise,
  }) => _coverageAction(
    'cov:new',
    () => _form.saveCoverage(
      requestId,
      action: CoverageAction.acrescentar,
      canonicalKey: canonicalKey,
      capital: capital,
      franchise: franchise,
    ),
  );

  Future<ReviewFailure?> _coverageAction(
    String busyKey,
    Future<SavedCoverage> Function() call,
  ) => _fieldAction(busyKey, () async {
    await call();
    _coverages = await _form.coverages(requestId);
  });

  // ---- Regras de leitura (4.15, D5) ----------------------------------------

  /// Regras do escritório (para "Foram usadas 2 regras…").
  List<OfficeRule> get officeRules => _officeRules;

  /// Seguradora do pedido pelo campo "Seguradora" (D5): ativa "Guardar
  /// para esta seguradora".
  String? get insurerKey => insurerKeyFor(field('apolice.seguradora')?.value);

  /// Regras desta seguradora e deste tipo.
  List<OfficeRule> get rulesInUse {
    final k = insurerKey;
    final t = _detail?.typeCode;
    return [
      for (final r in _officeRules)
        if (r.insurerKey == k && r.insuranceTypeCode == t) r,
    ];
  }

  Future<void> _loadRules() async {
    try {
      _officeRules = await _rules.list();
      _emit();
    } on ReviewFailure {
      // As regras só ajudam; a ficha funciona sem elas.
    }
  }

  /// "Guardar para esta seguradora" (só o rótulo, nunca o valor).
  Future<ReviewFailure?> saveRule({
    required String sourceLabel,
    required String targetKind,
    required String targetKey,
  }) {
    final insurer = insurerKey;
    final type = _detail?.typeCode;
    if (insurer == null || type == null) {
      return Future.value(const ReviewFailure(ReviewFailureKind.invalidInput));
    }
    if (labelLooksLikeValue(sourceLabel) || !isValidRuleLabel(sourceLabel)) {
      return Future.value(
        const ReviewFailure(ReviewFailureKind.labelLooksLikeValue),
      );
    }
    return _fieldAction('rule:$targetKey', () async {
      final r = await _rules.create(
        insurerKey: insurer,
        insuranceTypeCode: type,
        sourceLabel: sourceLabel,
        targetKind: targetKind,
        targetKey: targetKey,
      );
      _officeRules = [
        for (final x in _officeRules)
          if (x.ruleId != r.ruleId) x,
        r,
      ];
    });
  }

  /// "Apagar regra".
  Future<ReviewFailure?> deleteRule(String ruleId) =>
      _fieldAction('rule-del:$ruleId', () async {
        await _rules.delete(ruleId);
        _officeRules = [
          for (final x in _officeRules)
            if (x.ruleId != ruleId) x,
        ];
      });

  // ---- Exportação (5.1 a 5.6) ----------------------------------------------

  /// "A gerar PDF…": o ecrã chama isto ao carregar no botão.
  void beginExport(ExportFormat format) {
    _exporting = format;
    _actionFailure = null;
    _emit();
  }

  /// Regista a exportação ANTES de descarregar o ficheiro gerado (o servidor
  /// recalcula e recusa com lidos por confirmar). `null` = registado.
  Future<ReviewFailure?> registerExport(ExportFormat format) async {
    if (exportBlock == ExportBlock.readUnconfirmed) {
      _exporting = null;
      _actionFailure = ReviewFailure(
        ReviewFailureKind.unconfirmedReadFields,
        count: _status?.readUnconfirmed,
      );
      _emit();
      return _actionFailure;
    }
    if (!online) {
      _exporting = null;
      _emit();
      return const ReviewFailure(ReviewFailureKind.network);
    }
    _exporting = format;
    _emit();
    try {
      final r = await _form.registerExport(requestId, format, unresolvedCount);
      _connectivity.reportReachable();
      _lastExport = r;
      await refresh();
      return null;
    } on ReviewFailure catch (e) {
      _actionFailure = e;
      _report(e);
      if (e.kind == ReviewFailureKind.formChanged ||
          e.kind == ReviewFailureKind.unconfirmedReadFields) {
        // "A ficha mudou entretanto. Reveja os campos lidos e exporte de
        // novo."
        await refresh();
      }
      return e;
    } finally {
      _exporting = null;
      _emit();
    }
  }

  /// A geração falhou no aparelho: nada foi descarregado nem registado.
  void exportFailed() {
    _exporting = null;
    _actionFailure = const ReviewFailure(ReviewFailureKind.unknown);
    _emit();
  }

  /// Contagens da métrica do pedido (4.10).
  Future<List<FormMetric>> metrics() => _form.metrics(requestId);

  void _report(ReviewFailure f) {
    if (f.kind == ReviewFailureKind.network) {
      _connectivity.reportNetworkFailure();
    } else if (f.kind == ReviewFailureKind.requestNotFound) {
      // Concessão retirada a meio: o que não foi gravado perde-se (3.9).
      _load = FormLoad.noAccess;
      _drafts.clear();
      for (final t in _timers.values) {
        t.cancel();
      }
      _timers.clear();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_onConnectivity);
    reading?.removeListener(_onReading);
    for (final t in _timers.values) {
      t.cancel();
    }
    // Sair do ecrã com campos por guardar: tenta gravar (como na 003).
    for (final key in _drafts.keys.toList()) {
      final text = _drafts[key]!;
      if (online) {
        unawaited(
          _form.saveField(requestId, key, text).then((_) {}, onError: (_) {}),
        );
      }
    }
    super.dispose();
  }
}
