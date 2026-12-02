// Leitura dos documentos no navegador do mediador (004a, 4.1 a 4.25). Uma
// sessão por pedido aberto (pedido, ficha e revisão final partilham-na pelo
// [ReadingHub]); a memória (bytes, OCR, PDFs) liberta-se quando o último ecrã
// do pedido fecha (4.22). Grava cada leitura com `save_document_reading`.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../extraction/extraction.dart';
import '../../requests/data/file_bytes_loader.dart';
import '../../requests/domain/document_hints.dart';
import '../../requests/domain/request_models.dart';
import '../../requests/domain/requests_repository.dart';
import '../../requests/domain/response_models.dart';
import '../../requests/domain/responses_repository.dart';
import '../domain/form_models.dart';
import '../domain/review_failure.dart';
import '../domain/review_repository.dart';
import 'reading_payload.dart';

/// Estado da leitura de um ficheiro (linha de leitura do `FileRow`).
enum FileReadPhase {
  /// "À espera de ser lido".
  waiting,

  /// "A ler…" (descarregar, ler, gravar).
  reading,

  /// "Lido · n campos" (o servidor confirmou).
  read,

  /// "Não foi possível ler este documento. Preencha a ficha à mão." (4.5).
  failed,

  /// Ilegível (protegido, corrompido, em branco, escuro). Se
  /// [FileReadState.mrzUnreadable], "Foto ilegível: não se leu a faixa…".
  illegible,

  /// "Documento de saúde: não é lido pela app." (4.23).
  health,

  /// Tipo não reconhecido (4.24): sem leitura automática.
  noReading,

  /// Lido mas por gravar (sem ligação): grava quando a ligação voltar.
  pendingSave,
}

class FileReadState {
  FileReadState(this.fileId, this.phase);

  final String fileId;
  FileReadPhase phase;

  /// "Lido · n campos" (chaves distintas).
  int fieldCount = 0;
  String? docType;

  /// Quando a leitura ficou gravada (a mais recente alimenta "Lidos a …").
  DateTime? readAt;

  /// 4.20: CC sem a faixa MRZ lida ("Foto ilegível", motivo sugerido).
  bool mrzUnreadable = false;

  /// CP: seguradora reconhecida (4.13).
  String? insurerKey;
  String? insurerName;

  /// Leitura em memória (ângulos para endireitar, páginas). Sem texto.
  DocumentReading? reading;
  ReviewFailure? failure;
  Map<String, Object?>? _pendingPayload;
  ReadingResult? _lastResult;
}

class ReadingSession extends ChangeNotifier {
  ReadingSession({
    required this.requestId,
    required this._requests,
    required this._responses,
    required this._form,
    required this._rules,
    required this._loader,
    required this._engine,
    required this._connectivity,
    ExtractionQueue? queue,
  }) : _queue = queue ?? ExtractionQueue() {
    _connectivity.addListener(_onConnectivity);
  }

  final String requestId;
  final RequestsRepository _requests;
  final ResponsesRepository _responses;
  final FormRepository _form;
  final InsurerRulesRepository _rules;
  final FileBytesLoader _loader;
  final ExtractionEngine _engine;
  final AppConnectivity _connectivity;
  final ExtractionQueue _queue;

  final Map<String, FileReadState> _states = {};
  final Map<String, Uint8List> _bytes = {};
  final Map<String, ({ResponseFile file, ResponseRow row})> _files = {};
  final List<ReadingResult> _results = [];
  ReadingResult? _clientResult;
  RequestDetail? _detail;
  List<InsurerRule> _engineRules = const [];
  String? _birthDate;
  bool _started = false;
  bool _noAccess = false;
  bool _disposed = false;
  int _revision = 0;
  Future<void>? _starting;

  /// Aumenta sempre que uma leitura fica gravada (a ficha recarrega).
  int get revision => _revision;

  /// O pedido deixou de estar acessível ("Sem acesso").
  bool get noAccess => _noAccess;

  FileReadState? stateOf(String fileId) => _states[fileId];

  /// "A ler n documentos" (à espera, a ler ou por gravar).
  int get readingCount => _states.values
      .where(
        (s) =>
            s.phase == FileReadPhase.waiting ||
            s.phase == FileReadPhase.reading ||
            s.phase == FileReadPhase.pendingSave,
      )
      .length;

  bool get isReading => readingCount > 0;

  /// Ficheiros lidos com campos ("3 documentos lidos").
  int get readCount =>
      _states.values.where((s) => s.phase == FileReadPhase.read).length;

  /// A leitura mais recente com campos ("Lidos a …"); nula sem leituras.
  DateTime? get lastReadAt {
    DateTime? out;
    for (final s in _states.values) {
      final at = s.readAt;
      if (s.phase == FileReadPhase.read && at != null) {
        if (out == null || at.isAfter(out)) out = at;
      }
    }
    return out;
  }

  /// Começa (uma vez) a leitura dos ficheiros ainda não lidos (4.1, 4.7).
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    if (_started) return;
    _started = true;
    try {
      final detail = await _requests.request(requestId);
      if (detail == null) {
        _noAccess = true;
        _emit();
        return;
      }
      _detail = detail;
      final results = await Future.wait<Object?>([
        _responses.responses(requestId),
        _form.readings(requestId),
        _form.form(requestId),
        _optionalRules(),
      ]);
      final rows = results[0]! as List<ResponseRow>;
      final readings = results[1]! as List<FileReadingRow>;
      final fields = results[2]! as List<FormFieldRow>;
      _engineRules = results[3]! as List<InsurerRule>;
      _birthDate = _valueOf(fields, 'tomador.data_nascimento');
      _register(rows, readings);
      _emit();
      if (!_writable) return;
      await _copyClientAnswers(rows, fields);
      for (final s in List.of(_states.values)) {
        if (s.phase == FileReadPhase.waiting) unawaited(_read(s.fileId));
      }
    } on ReviewFailure catch (f) {
      _onFailure(f);
    } on ResponseFailure catch (f) {
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
        _started = false;
        _starting = null;
      }
    } on RequestFailure catch (f) {
      if (f.kind == RequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
        _started = false;
        _starting = null;
      } else {
        _noAccess = f.kind == RequestFailureKind.notFound;
      }
    }
    _emit();
  }

  bool get _writable =>
      _detail != null &&
      (_detail!.stage == RequestStage.documentsSent ||
          _detail!.stage == RequestStage.inReview);

  Future<List<InsurerRule>> _optionalRules() async {
    try {
      final rules = await _rules.list();
      return [
        for (final r in rules)
          InsurerRule(
            insurerKey: r.insurerKey,
            insuranceTypeCode: r.insuranceTypeCode,
            sourceLabel: r.sourceLabel,
            targetKind: r.targetKind,
            targetKey: r.targetKey,
          ),
      ];
    } on ReviewFailure {
      return const [];
    }
  }

  static String? _valueOf(List<FormFieldRow> fields, String key) {
    for (final f in fields) {
      if (f.fieldKey == key && f.hasValue && f.valueValid != false) {
        return f.value;
      }
    }
    return null;
  }

  void _register(List<ResponseRow> rows, List<FileReadingRow> readings) {
    final saved = {for (final r in readings) r.fileId: r};
    for (final row in rows) {
      if (row.state == ItemResponseState.covered) continue;
      if (!row.isConditions && row.itemKind != ItemKind.document) continue;
      for (final f in row.visibleFiles) {
        if (!isReadableFile(f)) continue;
        _files[f.fileId] = (file: f, row: row);
        if (_states.containsKey(f.fileId)) continue;
        final s = FileReadState(f.fileId, FileReadPhase.waiting);
        if (isHealthItem(row.label)) {
          s.phase = FileReadPhase.health;
        } else {
          final r = saved[f.fileId];
          if (r != null) {
            _applySaved(s, r.status, r.fieldCount, r.docType);
            s.readAt = r.readAt;
          }
        }
        _states[f.fileId] = s;
      }
    }
  }

  static void _applySaved(
    FileReadState s,
    ReadingOutcome status,
    int fieldCount,
    String? docType,
  ) {
    s
      ..fieldCount = fieldCount
      ..docType = docType ?? s.docType
      ..phase = switch (status) {
        ReadingOutcome.lido => FileReadPhase.read,
        ReadingOutcome.falhou => FileReadPhase.failed,
        ReadingOutcome.ilegivel => FileReadPhase.illegible,
        ReadingOutcome.saude => FileReadPhase.health,
        ReadingOutcome.semLeitura => FileReadPhase.noReading,
      };
  }

  /// 3.5: o servidor copia o texto dos itens Dado para os campos.
  Future<void> _copyClientAnswers(
    List<ResponseRow> rows,
    List<FormFieldRow> fields,
  ) async {
    var map = clientAnswerMappings(rows, fields);
    _clientResult = clientFieldsResult(clientValues(rows, map));
    for (var attempt = 0; attempt < 3 && map.isNotEmpty; attempt++) {
      try {
        await _form.copyClientAnswers(requestId, map);
        _revision++;
        return;
      } on ReviewFailure catch (f) {
        if (f.kind == ReviewFailureKind.invalidField && f.key != null) {
          map = [
            for (final m in map)
              if (m.fieldKey != f.key) m,
          ];
          continue;
        }
        if (f.kind == ReviewFailureKind.itemNotFound) return;
        _onFailure(f);
        return;
      }
    }
  }

  /// "Ler de novo" (4.7): ignora a cache e substitui o que o ficheiro deu.
  Future<void> readAgain(String fileId) async {
    final s = _states[fileId];
    if (s == null || s.phase == FileReadPhase.health || !_writable) return;
    if (s.phase == FileReadPhase.reading) return;
    s.phase = FileReadPhase.waiting;
    _emit();
    await _read(fileId, refresh: true);
  }

  Future<void> _read(String fileId, {bool refresh = false}) async {
    final s = _states[fileId];
    final entry = _files[fileId];
    if (s == null || entry == null || _disposed) return;
    try {
      final reading = await _queue.add(() async {
        if (_disposed) throw const ExtractionCancelled();
        s
          ..phase = FileReadPhase.reading
          ..failure = null;
        _emit();
        final bytes = await _bytesFor(fileId);
        return _engine.read(
          ExtractionInput(
            key: fileId,
            bytes: bytes,
            mimeType: entry.file.mimeType ?? FileMime.pdf,
            fileName: entry.file.name,
          ),
          options: ReadOptions(
            hint: docFamilyForItem(
              entry.row.label,
              isConditions: entry.row.isConditions,
            ),
            insuranceTypeCode: _detail?.typeCode,
            rules: _engineRules,
            birthDate: _birthDate,
            healthItem: isHealthItem(entry.row.label),
            refresh: refresh,
          ),
        );
      }, cost: entry.file.sizeBytes ?? 0);
      if (_disposed) return;
      s
        ..reading = reading
        ..docType = reading.result.docType
        ..insurerKey = reading.result.insurerKey
        ..insurerName = reading.result.insurerName
        ..mrzUnreadable = reading.result.warnings.contains('mrz_ilegivel');
      // Cruzamento com o que já se leu nesta sessão e o texto do cliente:
      // valores equivalentes ficam com o mesmo texto (nunca se escolhe).
      _results.removeWhere((r) => identical(r, s._lastResult));
      final all = [..._results, reading.result, ?_clientResult];
      final harmonized = crossCheck(all).harmonized;
      final mine = harmonized.length > _results.length
          ? harmonized[_results.length]
          : reading.result;
      _results.add(reading.result);
      s._lastResult = reading.result;
      await _save(s, readingPayload(mine));
    } on ExtractionCancelled {
      return;
    } on ResponseFailure catch (f) {
      // Descarregar falhou: sem ligação espera; senão não foi possível ler.
      if (f.kind == ResponseFailureKind.network) {
        _connectivity.reportNetworkFailure();
        s.phase = FileReadPhase.waiting;
      } else {
        s.phase = FileReadPhase.failed;
      }
      _emit();
    } on Object {
      s.phase = FileReadPhase.failed;
      _emit();
    }
  }

  Future<Uint8List> _bytesFor(String fileId) async =>
      _bytes[fileId] ??= await _loader.load(fileId);

  Future<void> _save(FileReadState s, Map<String, Object?> payload) async {
    var p = payload;
    for (var attempt = 0; attempt < 3; attempt++) {
      try {
        final saved = await _form.saveDocumentReading(requestId, s.fileId, p);
        _connectivity.reportReachable();
        s._pendingPayload = null;
        _applySaved(s, saved.status, saved.fieldCount, s.docType);
        s.readAt = DateTime.now();
        _revision++;
        _emit();
        return;
      } on ReviewFailure catch (f) {
        switch (f.kind) {
          case ReviewFailureKind.network:
            _connectivity.reportNetworkFailure();
            s
              ..phase = FileReadPhase.pendingSave
              .._pendingPayload = p;
            _emit();
            return;
          case ReviewFailureKind.invalidField:
            final fixed = withoutInvalidField(p, f.key);
            if (fixed == null) break;
            p = fixed;
            continue;
          case ReviewFailureKind.healthDocument:
            s.phase = FileReadPhase.health;
            _emit();
            return;
          default:
            break;
        }
        s
          ..failure = f
          ..phase = FileReadPhase.failed;
        _onFailure(f);
        _emit();
        return;
      }
    }
    s.phase = FileReadPhase.failed;
    _emit();
  }

  void _onFailure(ReviewFailure f) {
    if (f.kind == ReviewFailureKind.requestNotFound) {
      _noAccess = true;
      _queue.cancelPending();
    } else if (f.kind == ReviewFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    if (_disposed || !_connectivity.online) return;
    if (!_started) {
      unawaited(start());
      return;
    }
    for (final s in _states.values) {
      final p = s._pendingPayload;
      if (s.phase == FileReadPhase.pendingSave && p != null) {
        unawaited(_save(s, p));
      } else if (s.phase == FileReadPhase.waiting && _writable) {
        unawaited(_read(s.fileId));
      }
    }
  }

  /// Ficheiros novos (o cliente reenviou itens): lê os que faltam.
  Future<void> refreshFiles() async {
    if (!_started || !_writable) return;
    try {
      final rows = await _responses.responses(requestId);
      final readings = await _form.readings(requestId);
      final before = _states.keys.toSet();
      _register(rows, readings);
      for (final id in _states.keys.toSet().difference(before)) {
        if (_states[id]!.phase == FileReadPhase.waiting) unawaited(_read(id));
      }
      _emit();
    } on Object {
      // Fica para a próxima abertura.
    }
  }

  // ---- Documento ao lado (3.4) e revisão final (4.19) ----------------------

  /// Bytes do ficheiro (em memória até fechar a revisão).
  Future<Uint8List?> fileBytes(String fileId) async {
    try {
      return await _bytesFor(fileId);
    } on Object {
      return null;
    }
  }

  /// Página de um PDF para o recorte e a página reduzida (D2).
  Future<RenderedPage?> pdfPage(
    String fileId,
    int page, {
    int width = 1200,
  }) async {
    final entry = _files[fileId];
    final bytes = await fileBytes(fileId);
    if (entry == null || bytes == null) return null;
    try {
      return await _engine.renderPdfPage(
        ExtractionInput(
          key: fileId,
          bytes: bytes,
          mimeType: entry.file.mimeType ?? FileMime.pdf,
          fileName: entry.file.name,
        ),
        page,
        width: width,
      );
    } on Object {
      return null;
    }
  }

  /// Graus a rodar a página para ficar direita (4.20), se lida por OCR.
  double uprightAngle(String fileId, int page) =>
      _states[fileId]?.reading?.uprightAngles[page] ?? 0;

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_onConnectivity);
    _queue.cancelPending();
    _bytes.clear();
    _results.clear();
    _clientResult = null;
    for (final s in _states.values) {
      s.reading = null;
    }
    unawaited(_engine.dispose().catchError((Object _) {}));
    super.dispose();
  }
}

/// Uma [ReadingSession] por pedido, partilhada pelos ecrãs do pedido (pedido,
/// ficha, revisão final). Liberta-se [grace] depois de o último ecrã a
/// largar (mudar de ecrã dentro do pedido não repete a leitura).
class ReadingHub {
  ReadingHub(this._create, {this.grace = const Duration(seconds: 5)});

  final ReadingSession Function(String requestId) _create;
  final Duration grace;
  final Map<String, _HubEntry> _entries = {};

  ReadingSession acquire(String requestId) {
    final e = _entries[requestId] ??= _HubEntry(_create(requestId));
    e
      ..refs += 1
      ..timer?.cancel()
      ..timer = null;
    return e.session;
  }

  void release(String requestId) {
    final e = _entries[requestId];
    if (e == null) return;
    e.refs -= 1;
    if (e.refs > 0) return;
    e.timer?.cancel();
    e.timer = Timer(grace, () {
      if (e.refs > 0) return;
      _entries.remove(requestId);
      e.session.dispose();
    });
  }

  void dispose() {
    for (final e in _entries.values) {
      e.timer?.cancel();
      e.session.dispose();
    }
    _entries.clear();
  }
}

class _HubEntry {
  _HubEntry(this.session);

  final ReadingSession session;
  int refs = 0;
  Timer? timer;
}
