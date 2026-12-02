// Orquestração do motor de leitura (tarefa 2b). Decide a ordem das passagens,
// os pré-filtros, os limites de tempo, a cache e a libertação de memória; o
// trabalho de pixels, OCR e PDF é do backend (navegador). Nunca guarda texto
// bruto: só os valores lidos (`ReadingResult`) ficam na cache, em memória.

import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import '../extraction.dart';
import 'backend.dart';
import 'docx.dart';
import 'geometry.dart';
import 'ocr_text.dart';
import 'quality.dart';

/// Lista de caracteres da passagem da MRZ.
const mrzWhitelist = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789<';

/// O OCR excedeu o tempo que restava ao trabalho.
class OcrTimeout implements Exception {
  const OcrTimeout();

  @override
  String toString() => 'OcrTimeout';
}

/// Tempo de trabalho próprio de uma tarefa. Para enquanto espera pela vez no
/// OCR (outra tarefa da fila a usar o worker).
class WorkBudget {
  WorkBudget(this.limit) {
    _sw.start();
  }

  final Duration limit;
  final Stopwatch _sw = Stopwatch();

  Duration get used => _sw.elapsed;
  Duration get remaining => limit - _sw.elapsed;
  bool get exhausted => remaining <= Duration.zero;
  void pause() => _sw.stop();
  void resume() => _sw.start();
}

/// Um só worker de OCR (cerca de 70 MB): as passagens de tarefas diferentes
/// fazem fila. Ao expirar, o worker é terminado (não há forma de cancelar
/// uma passagem a meio) e o próximo pedido cria outro.
class _OcrGate {
  Future<void> _tail = Future<void>.value();

  Future<T> run<T>(
    WorkBudget budget,
    Future<T> Function() task,
    Future<void> Function() onTimeout,
  ) async {
    final previous = _tail;
    final done = Completer<void>();
    _tail = done.future;
    budget.pause();
    try {
      await previous;
    } finally {
      budget.resume();
    }
    try {
      final left = budget.remaining;
      if (left <= Duration.zero) throw const OcrTimeout();
      return await task().timeout(
        left,
        onTimeout: () async {
          await onTimeout();
          throw const OcrTimeout();
        },
      );
    } finally {
      done.complete();
    }
  }
}

/// Uma página lida por OCR, no referencial da vista direita (`geometry`).
class _OcrPage {
  _OcrPage(this.number, this.geometry, this.textLines, this.mrzLines);

  final int number;
  final ViewGeometry geometry;
  final List<TextLine> textLines;
  final List<TextLine> mrzLines;
  bool textDone = false;
  bool mrzDone = false;
  bool mrzValid = false;

  PageText get page => PageText(number, [...textLines, ...mrzLines]);
}

class ExtractionEngineImpl implements ExtractionEngine {
  ExtractionEngineImpl(
    this._backend, {
    this.limits = const ExtractionLimits(),
    this.thresholds = const QualityThresholds(),
    DateTime Function()? clock,
    this.cacheSize = 64,
  }) : _clock = clock ?? DateTime.now;

  final ExtractionBackend _backend;
  final ExtractionLimits limits;
  final QualityThresholds thresholds;
  final DateTime Function() _clock;
  final int cacheSize;

  final _gate = _OcrGate();
  final LinkedHashMap<String, Future<Object>> _cache = LinkedHashMap();
  var _disposed = false;

  // ------------------------------------------------------------------ cache

  Future<T> _cached<T extends Object>(
    String key,
    Future<T> Function() compute, {
    required bool Function(T) keep,
    bool refresh = false,
  }) {
    if (refresh) _cache.remove(key);
    final hit = _cache.remove(key);
    if (hit != null) {
      _cache[key] = hit; // mais recente no fim
      return hit.then((v) => v as T);
    }
    final f = compute();
    _cache[key] = f;
    while (_cache.length > cacheSize) {
      _cache.remove(_cache.keys.first);
    }
    f.then(
      (v) {
        if (!keep(v) && identical(_cache[key], f)) _cache.remove(key);
      },
      onError: (Object _) {
        if (identical(_cache[key], f)) _cache.remove(key);
      },
    );
    return f;
  }

  @override
  void forget(String key) {
    _cache.removeWhere((k, _) => k.contains('|$key#'));
  }

  // ----------------------------------------------------------- verificações

  @override
  Future<FileCheck> quickCheck(ExtractionInput input, {DocFamily? expected}) {
    if (_disposed) return Future.value(const FileCheck.notRun());
    return _cached(
      'quick|${input.cacheKey}|${expected?.name}',
      () => _guard(() => _quick(input, expected), const FileCheck.notRun()),
      keep: (c) => c.completed,
    );
  }

  Future<FileCheck> _quick(ExtractionInput input, DocFamily? expected) async {
    final sw = Stopwatch()..start();
    FileCheck done(FileCheck c) => FileCheck(
      issues: c.issues,
      completed: c.completed,
      heavy: c.heavy,
      recognized: c.recognized,
      reading: c.reading,
      sidesReliable: c.sidesReliable,
      elapsed: sw.elapsed,
    );
    switch (input.kind) {
      case FileKind.legacyWord:
        return done(const FileCheck(issues: [CheckIssue.docAntigo]));
      case FileKind.word:
        return done(const FileCheck(heavy: HeavyKind.word));
      case FileKind.other:
        return done(const FileCheck.notRun());
      case FileKind.image:
        if (!await _backend.imagesSupported) {
          return done(const FileCheck.notRun());
        }
        final h = await _backend.openImage(
          input.bytes,
          input.mimeType,
          maxSide: 1600,
        );
        try {
          final v = judgeQuality(await _backend.quality(h), t: thresholds);
          final ocr =
              expected == DocFamily.cc &&
              !v.skipOcr &&
              await _backend.ocrSupported;
          return done(
            FileCheck(
              issues: _qualityIssues(v),
              heavy: ocr ? HeavyKind.ocrPhoto : null,
            ),
          );
        } finally {
          await _backend.closeImage(h);
        }
      case FileKind.pdf:
        return done(await _quickPdf(input, expected));
    }
  }

  List<CheckIssue> _qualityIssues(QualityVerdict v) => [
    if (v.blank) CheckIssue.emBranco,
    if (v.lowResolution) CheckIssue.resolucao,
    if (v.blurry) CheckIssue.desfocada,
    if (v.dark) CheckIssue.escura,
  ];

  Future<FileCheck> _quickPdf(
    ExtractionInput input,
    DocFamily? expected,
  ) async {
    final PdfHandle pdf;
    try {
      pdf = await _backend.openPdf(input.bytes);
    } on PdfOpenException catch (e) {
      return FileCheck(
        issues: [
          e.failure == PdfOpenFailure.protected
              ? CheckIssue.protegido
              : CheckIssue.corrompido,
        ],
      );
    }
    try {
      final first = math.min(pdf.pages, 3);
      final pages = <PageText>[];
      var chars = 0;
      for (var p = 1; p <= first; p++) {
        final t = await _backend.pdfPageText(pdf, p);
        chars += t.chars;
        pages.add(pdfItemsToPage(p, t.strings, t.boxes));
      }
      if (chars > 40) {
        final doc = DocText(pages);
        final guess = recognizeDocType(doc, now: _clock());
        if (expected != null && guess.contradicts(expected)) {
          return FileCheck(
            issues: const [CheckIssue.outroDocumento],
            recognized: guess.family,
          );
        }
        if (expected == DocFamily.cc) {
          final r = readDocument(doc, hint: DocFamily.cc, now: _clock());
          final e = r.ccEvidence;
          final issues = <CheckIssue>[
            if (e != null && e.mrzValid && e.mrzExpired)
              CheckIssue.ccForaValidade,
            if (e == null && guess.family == DocFamily.unknown)
              CheckIssue.tipoIncerto,
          ];
          return FileCheck(issues: issues, reading: r, sidesReliable: true);
        }
        return const FileCheck();
      }
      // Sem texto: digitalizado. Em branco só bloqueia se nenhuma das
      // primeiras páginas tem conteúdo.
      QualityVerdict? content;
      final probe = math.min(pdf.pages, 2);
      for (var p = 1; p <= probe && content == null; p++) {
        final h = await _backend.pdfRenderToImage(
          pdf,
          p,
          width: 1000,
          maxSide: 1000,
        );
        try {
          final v = judgeQuality(
            await _backend.quality(h),
            t: thresholds,
            checkResolution: false,
          );
          if (!v.blank) content = v;
        } finally {
          await _backend.closeImage(h);
        }
      }
      if (content == null) {
        return const FileCheck(issues: [CheckIssue.emBranco]);
      }
      final ocr = expected == DocFamily.cc && await _backend.ocrSupported;
      // Desfoque não se avalia numa página renderizada (quase toda branca:
      // dava falsos avisos nos digitalizados bons); só a escura.
      return FileCheck(
        issues: [
          CheckIssue.pdfDigitalizado,
          if (content.dark) CheckIssue.escura,
        ],
        heavy: ocr ? HeavyKind.scannedPdf : null,
      );
    } finally {
      await _backend.closePdf(pdf);
    }
  }

  @override
  Future<FileCheck> deepCheck(ExtractionInput input, {DocFamily? expected}) {
    if (_disposed) return Future.value(const FileCheck.notRun());
    return _cached(
      'deep|${input.cacheKey}|${expected?.name}',
      () => _guard(() => _deep(input, expected), const FileCheck.notRun()),
      keep: (c) => c.completed,
    );
  }

  Future<FileCheck> _deep(ExtractionInput input, DocFamily? expected) async {
    final sw = Stopwatch()..start();
    // Só o CC tem verificação pesada no cliente (2.13: OCR só no CC).
    if (expected != DocFamily.cc || !await _backend.ocrSupported) {
      return FileCheck(
        completed: expected != DocFamily.cc,
        elapsed: sw.elapsed,
      );
    }
    final budget = WorkBudget(limits.clientCheck);
    final pages = <_OcrPage>[];
    var timedOut = false;
    if (input.kind == FileKind.image) {
      final h = await _backend.openImage(
        input.bytes,
        input.mimeType,
        maxSide: 1600,
      );
      try {
        final v = judgeQuality(await _backend.quality(h), t: thresholds);
        if (v.skipOcr) return FileCheck(elapsed: sw.elapsed);
        timedOut = await _collect(
          pages,
          () => _ccPage(h, 1, budget, strip: true, mrzScale: 1, textScale: 1),
        );
      } finally {
        await _backend.closeImage(h);
      }
    } else if (input.kind == FileKind.pdf) {
      final PdfHandle pdf;
      try {
        pdf = await _backend.openPdf(input.bytes);
      } on PdfOpenException {
        return FileCheck(elapsed: sw.elapsed);
      }
      try {
        final n = math.min(pdf.pages, limits.clientScannedPages);
        for (var p = 1; p <= n && !timedOut && !budget.exhausted; p++) {
          final h = await _backend.pdfRenderToImage(
            pdf,
            p,
            width: 1700,
            maxSide: 2000,
          );
          try {
            final v = judgeQuality(
              await _backend.quality(h),
              t: thresholds,
              checkResolution: false,
            );
            if (v.blank) continue;
            timedOut = await _collect(
              pages,
              () => _ccPage(
                h,
                p,
                budget,
                strip: false,
                mrzScale: 1,
                textScale: 1,
              ),
            );
          } finally {
            await _backend.closeImage(h);
          }
        }
      } finally {
        await _backend.closePdf(pdf);
      }
    } else {
      return FileCheck(elapsed: sw.elapsed);
    }
    final usable = pages.where((p) => p.mrzDone || p.textDone).toList();
    if (usable.isEmpty) {
      return FileCheck.notRun(elapsed: sw.elapsed);
    }
    final reading = readDocument(
      DocText([for (final p in usable) p.page], source: TextSource.ocr),
      hint: DocFamily.cc,
      now: _clock(),
    );
    final e = reading.ccEvidence;
    final textDone = usable.every((p) => p.textDone);
    final mrzDone = usable.every((p) => p.mrzDone);
    final nothing =
        e == null ||
        (!e.mrzSeen &&
            !e.mrzValid &&
            !e.nif &&
            e.frontFields == 0 &&
            e.frontWords < 3);
    return FileCheck(
      issues: [
        // Defeito certo: MRZ validada pelos dígitos de controlo e fora de prazo.
        if (e != null && e.mrzValid && e.mrzExpired) CheckIssue.ccForaValidade,
        if (textDone && mrzDone && nothing) CheckIssue.tipoIncerto,
      ],
      // Expirar a meio só conta como "não correu" se nada ficou concluído.
      completed: !timedOut || (e != null && e.mrzValid),
      reading: _sourceBoxes(reading, {for (final p in usable) p.number: p}),
      sidesReliable: textDone && mrzDone && !timedOut,
      elapsed: sw.elapsed,
    );
  }

  /// Junta a página (mesmo incompleta) e diz se o tempo acabou.
  Future<bool> _collect(
    List<_OcrPage> pages,
    Future<_OcrPage> Function() run,
  ) async {
    try {
      pages.add(await run());
      return false;
    } on _PartialPage catch (p) {
      pages.add(p.page);
      return true;
    }
  }

  // --------------------------------------------------------------- OCR do CC

  /// Uma passagem do OCR; linhas com caixas em fração da vista direita
  /// completa (independente da escala e do recorte).
  Future<List<TextLine>> _pass(
    ImageHandle h,
    WorkBudget budget, {
    required double angle,
    required double scale,
    required int psm,
    String whitelist = '',
    double top = 0,
  }) async {
    if (budget.exhausted) throw const OcrTimeout();
    late ViewGeometry g;
    // A vista prepara-se já com a vez no OCR: se o tempo acabar à espera,
    // não fica nenhuma vista por ler no worker de imagem.
    final lines = await _gate.run(budget, () async {
      final v = await _backend.view(h, angle: angle, scale: scale, top: top);
      g = ViewGeometry(
        srcWidth: h.width,
        srcHeight: h.height,
        angle: angle,
        scale: scale,
        outWidth: v.outWidth,
        outHeight: v.outHeight,
        top: v.top,
        height: v.height,
      );
      return _backend.recognize(v, psm: psm, whitelist: whitelist);
    }, _backend.terminateOcr);
    return ocrToTextLines(lines, g);
  }

  /// Passagem da MRZ (0° e, se não validar, 180°: endireitar pela MRZ, 4.20)
  /// e passagem de texto (frente e NIF) no ângulo final. No cliente a MRZ
  /// procura-se na faixa de baixo e a passagem de texto só corre se restar
  /// tempo; no mediador lê-se a imagem inteira e reaproveita-se o texto já
  /// lido no ângulo de partida.
  Future<_OcrPage> _ccPage(
    ImageHandle h,
    int number,
    WorkBudget budget, {
    required bool strip,
    required double mrzScale,
    required double textScale,
    double? angle0,
    List<TextLine>? textAtAngle0,
  }) async {
    final double base;
    if (angle0 != null) {
      base = angle0;
    } else {
      final o = await _backend.orientation(h);
      base = uprightAngle(rot90: o.rot90, skew: o.skew);
    }
    _OcrPage at(double a, List<TextLine> text, List<TextLine> mrz) =>
        _OcrPage(number, _identity(h, a), text, mrz);

    MrzResult? best;
    var bestAngle = base;
    var mrzLines = const <TextLine>[];
    try {
      for (final extra in const [0.0, 180.0]) {
        final a = normalizeAngle(base + extra);
        final lines = await _pass(
          h,
          budget,
          angle: a,
          scale: mrzScale,
          psm: 6,
          whitelist: mrzWhitelist,
          top: strip ? 0.45 : 0,
        );
        final m = parseTd1([for (final l in lines) l.text], now: _clock());
        if (m != null && (best == null || _mrzScore(m) > _mrzScore(best))) {
          best = m;
          bestAngle = a;
          mrzLines = lines;
        }
        if (m != null && m.valid) break;
      }
    } on OcrTimeout {
      throw _PartialPage(
        textAtAngle0 == null
            ? at(base, const [], const [])
            : (at(base, textAtAngle0, const [])..textDone = true),
      );
    }
    final valid = best?.valid ?? false;
    final angle = valid ? bestAngle : base;
    // MRZ vista mas não validada só conta se foi lida no mesmo ângulo.
    final mrz = bestAngle == angle ? mrzLines : const <TextLine>[];

    if (textAtAngle0 != null && angle == base) {
      return at(angle, textAtAngle0, mrz)
        ..mrzDone = true
        ..textDone = true
        ..mrzValid = valid;
    }
    final mrzOnly = at(angle, const [], mrz)
      ..mrzDone = true
      ..mrzValid = valid;
    if (strip && budget.remaining < limits.clientTextPassMin) return mrzOnly;
    try {
      final text = await _pass(
        h,
        budget,
        angle: angle,
        scale: textScale,
        psm: 3,
      );
      return at(angle, text, mrz)
        ..mrzDone = true
        ..textDone = true
        ..mrzValid = valid;
    } on OcrTimeout {
      throw _PartialPage(mrzOnly);
    }
  }

  int _mrzScore(MrzResult m) =>
      2 * ((m.docOk ? 1 : 0) + (m.dobOk ? 1 : 0) + (m.expiryOk ? 1 : 0)) +
      (m.compositeOk ? 1 : 0);

  ViewGeometry _identity(ImageHandle h, double angle) {
    final a = angle * math.pi / 180;
    final c = math.cos(a).abs();
    final s = math.sin(a).abs();
    return ViewGeometry(
      srcWidth: h.width,
      srcHeight: h.height,
      angle: angle,
      scale: 1,
      outWidth: (h.width * c + h.height * s).round(),
      outHeight: (h.width * s + h.height * c).round(),
    );
  }

  ReadingResult _sourceBoxes(ReadingResult r, Map<int, _OcrPage> pages) =>
      mapResultBoxes(r, (page, box) => pages[page]?.geometry.toSource(box));

  // ------------------------------------------------------ leitura do mediador

  @override
  Future<DocumentReading> read(
    ExtractionInput input, {
    ReadOptions options = const ReadOptions(),
  }) {
    if (options.healthItem) {
      // 4.23: saúde nunca é lida, nem chega ao backend.
      return Future.value(
        DocumentReading(
          result: ReadingResult(
            docType: 'desconhecido',
            status: ReadingStatus.saude,
          ),
          kind: input.kind,
        ),
      );
    }
    if (_disposed) return Future.value(_failed(input.kind, 'motor_fechado'));
    final key = 'read|${input.cacheKey}|${options.fingerprint}';
    final hit = !options.refresh && _cache.containsKey(key);
    final f = _cached(
      key,
      () => _guard(
        () => _read(input, options),
        _failed(input.kind, 'erro_interno'),
      ),
      keep: (r) => r.result.status != ReadingStatus.falhou,
      refresh: options.refresh,
    );
    return hit ? f.then((r) => r.cached()) : f;
  }

  DocumentReading _failed(FileKind kind, String why, [Duration? t]) =>
      DocumentReading(
        result: ReadingResult(
          docType: 'desconhecido',
          status: ReadingStatus.falhou,
          warnings: [why],
        ),
        kind: kind,
        elapsed: t ?? Duration.zero,
      );

  DocumentReading _unreadable(FileKind kind, String why, Duration t) =>
      DocumentReading(
        result: ReadingResult(
          docType: 'desconhecido',
          status: ReadingStatus.ilegivel,
          warnings: [why],
        ),
        kind: kind,
        elapsed: t,
      );

  Future<DocumentReading> _read(ExtractionInput input, ReadOptions o) async {
    final sw = Stopwatch()..start();
    final kind = input.kind;
    switch (kind) {
      case FileKind.pdf:
        return _readPdf(input, o, sw);
      case FileKind.image:
        if (!await _backend.ocrSupported) {
          return _failed(kind, 'motor_indisponivel', sw.elapsed);
        }
        return _readImage(input, o, sw);
      case FileKind.word:
      case FileKind.legacyWord:
      case FileKind.other:
        return _unreadable(kind, 'formato', sw.elapsed);
    }
  }

  ReadingResult _rules(DocText doc, ReadOptions o, {DocFamily? hint}) =>
      readDocument(
        doc,
        hint: hint ?? o.hint,
        insuranceTypeCode: o.insuranceTypeCode,
        rules: o.rules,
        birthDate: o.birthDate,
        now: _clock(),
      );

  Future<DocumentReading> _readPdf(
    ExtractionInput input,
    ReadOptions o,
    Stopwatch sw,
  ) async {
    if (!await _backend.imagesSupported) {
      return _failed(FileKind.pdf, 'motor_indisponivel', sw.elapsed);
    }
    final PdfHandle pdf;
    try {
      pdf = await _backend.openPdf(input.bytes);
    } on PdfOpenException catch (e) {
      return _unreadable(
        FileKind.pdf,
        e.failure == PdfOpenFailure.protected ? 'protegido' : 'corrompido',
        sw.elapsed,
      );
    }
    try {
      final n = math.min(pdf.pages, limits.maxTextPages);
      final pages = <PageText>[];
      var textPages = 0;
      for (var p = 1; p <= n; p++) {
        final t = await _backend.pdfPageText(pdf, p);
        if (t.chars > 40) textPages++;
        pages.add(pdfItemsToPage(p, t.strings, t.boxes));
      }
      if (textPages > 0) {
        // As regras correm na thread da interface (~0,12 ms por linha): só
        // as primeiras `maxTextPages` páginas, para não a bloquear.
        final r = _withWarning(
          _rules(DocText(pages), o),
          pdf.pages > n ? 'paginas_nao_lidas' : null,
        );
        return DocumentReading(
          result: r,
          kind: FileKind.pdf,
          pages: pdf.pages,
          elapsed: sw.elapsed,
        );
      }
      // Digitalizado: renderiza e lê por OCR, página a página, no tempo dado.
      if (!await _backend.ocrSupported) {
        return _failed(FileKind.pdf, 'motor_indisponivel', sw.elapsed);
      }
      final budget = WorkBudget(limits.mediatorRead);
      final read = <_OcrPage>[];
      var timedOut = false;
      var blank = 0;
      final m = math.min(pdf.pages, limits.mediatorScannedPages);
      for (var p = 1; p <= m && !timedOut && !budget.exhausted; p++) {
        final h = await _backend.pdfRenderToImage(
          pdf,
          p,
          width: 1700,
          maxSide: 2000,
        );
        try {
          final v = judgeQuality(
            await _backend.quality(h),
            t: thresholds,
            checkResolution: false,
          );
          if (v.blank) {
            blank++;
            continue;
          }
          timedOut = await _collect(read, () => _genericPage(h, p, budget, o));
        } finally {
          await _backend.closeImage(h);
        }
      }
      if (read.isEmpty) {
        return blank == m
            ? _unreadable(FileKind.pdf, 'em_branco', sw.elapsed)
            : _failed(FileKind.pdf, 'tempo_esgotado', sw.elapsed);
      }
      final usable = read.where((p) => p.textDone || p.mrzDone).toList();
      if (usable.isEmpty) {
        return _failed(FileKind.pdf, 'tempo_esgotado', sw.elapsed);
      }
      final r = _rules(
        DocText([for (final p in usable) p.page], source: TextSource.ocr),
        o,
      );
      return DocumentReading(
        result: _withWarning(
          _sourceBoxes(r, {for (final p in usable) p.number: p}),
          timedOut ? 'leitura_incompleta' : null,
        ),
        kind: FileKind.pdf,
        pages: pdf.pages,
        uprightAngles: {for (final p in usable) p.number: p.geometry.angle},
        elapsed: sw.elapsed,
      );
    } finally {
      await _backend.closePdf(pdf);
    }
  }

  ReadingResult _withWarning(ReadingResult r, String? w) {
    if (w == null) return r;
    return ReadingResult(
      docType: r.docType,
      status: r.status,
      method: r.method,
      fields: r.fields,
      coverages: r.coverages,
      insurerKey: r.insurerKey,
      insurerName: r.insurerName,
      ccEvidence: r.ccEvidence,
      warnings: [...r.warnings, w],
    );
  }

  /// Página de tipo ainda desconhecido: passagem de texto; se parecer um CC
  /// (pelo texto, por linhas de MRZ ou pelo item), passagens da MRZ.
  Future<_OcrPage> _genericPage(
    ImageHandle h,
    int number,
    WorkBudget budget,
    ReadOptions o,
  ) async {
    final or = await _backend.orientation(h);
    final base = uprightAngle(rot90: or.rot90, skew: or.skew);
    final List<TextLine> text;
    try {
      text = await _pass(h, budget, angle: base, scale: 1, psm: 3);
    } on OcrTimeout {
      throw _PartialPage(
        _OcrPage(number, _identity(h, base), const [], const []),
      );
    }
    final first = _OcrPage(number, _identity(h, base), text, const [])
      ..textDone = true;
    final guess = recognizeDocType(
      DocText([first.page], source: TextSource.ocr),
      now: _clock(),
    );
    final cc =
        guess.family == DocFamily.cc ||
        (guess.family == DocFamily.unknown && o.hint == DocFamily.cc) ||
        hasMrzHint(text.map((l) => l.text));
    if (!cc) return first;
    return _ccPage(
      h,
      number,
      budget,
      strip: false,
      mrzScale: _scaleTo(h, 1600),
      textScale: 1,
      angle0: base,
      textAtAngle0: text,
    );
  }

  double _scaleTo(ImageHandle h, int side) =>
      math.min(1.0, side / math.max(h.width, h.height));

  Future<DocumentReading> _readImage(
    ExtractionInput input,
    ReadOptions o,
    Stopwatch sw,
  ) async {
    final h = await _backend.openImage(
      input.bytes,
      input.mimeType,
      maxSide: 2000,
    );
    try {
      final v = judgeQuality(await _backend.quality(h), t: thresholds);
      if (v.blank) return _unreadable(FileKind.image, 'em_branco', sw.elapsed);
      if (v.dark) return _unreadable(FileKind.image, 'escura', sw.elapsed);
      final budget = WorkBudget(limits.mediatorRead);
      _OcrPage page;
      try {
        page = await _genericPage(h, 1, budget, o);
      } on _PartialPage catch (p) {
        if (!p.page.textDone && !p.page.mrzDone) {
          return _failed(FileKind.image, 'tempo_esgotado', sw.elapsed);
        }
        return _imageResult(p.page, o, sw, timedOut: true);
      }
      var first = _rules(DocText([page.page], source: TextSource.ocr), o);
      if (first.docType == 'desconhecido' && !page.mrzDone) {
        // Tipo por reconhecer: outra segmentação (o verso da carta só se lê
        // com psm 6) e, se nada, a imagem virada (spike, secção 5).
        final base = page.geometry.angle;
        try {
          for (final (a, psm) in [(base, 6), (normalizeAngle(base + 180), 3)]) {
            final lines = await _pass(h, budget, angle: a, scale: 1, psm: psm);
            final p = _OcrPage(1, _identity(h, a), lines, const [])
              ..textDone = true;
            final r = _rules(DocText([p.page], source: TextSource.ocr), o);
            if (r.docType == 'desconhecido') continue;
            page = p;
            first = r;
            if (r.ccEvidence != null || hasMrzHint(lines.map((l) => l.text))) {
              page = await _ccPage(
                h,
                1,
                budget,
                strip: false,
                mrzScale: _scaleTo(h, 1600),
                textScale: 1,
                angle0: a,
                textAtAngle0: lines,
              );
              first = _rules(DocText([page.page], source: TextSource.ocr), o);
            }
            break;
          }
        } on OcrTimeout {
          return _imageResult(page, o, sw, timedOut: true, result: first);
        } on _PartialPage catch (p) {
          return _imageResult(p.page, o, sw, timedOut: true);
        }
      }
      final family = switch (first.docType) {
        'dua' => DocFamily.dua,
        'carta' || 'carta_frente' || 'carta_verso' => DocFamily.cartaConducao,
        _ => null,
      };
      if (family != null && !page.mrzDone) {
        return await _multiPass(h, page, first, family, budget, o, sw);
      }
      return _imageResult(page, o, sw, timedOut: false, result: first);
    } finally {
      await _backend.closeImage(h);
    }
  }

  DocumentReading _imageResult(
    _OcrPage page,
    ReadOptions o,
    Stopwatch sw, {
    required bool timedOut,
    ReadingResult? result,
  }) {
    final r = result ?? _rules(DocText([page.page], source: TextSource.ocr), o);
    return DocumentReading(
      result: _withWarning(
        _sourceBoxes(r, {page.number: page}),
        timedOut ? 'leitura_incompleta' : null,
      ),
      kind: FileKind.image,
      uprightAngles: {page.number: page.geometry.angle},
      elapsed: sw.elapsed,
    );
  }

  /// Carta e DUA em foto: repete o OCR com outra segmentação (e 180° se a
  /// primeira leitura quase nada achou) até ter os campos-chave; leituras em
  /// conflito ficam vazias (spike, secção 5).
  Future<DocumentReading> _multiPass(
    ImageHandle h,
    _OcrPage firstPage,
    ReadingResult first,
    DocFamily family,
    WorkBudget budget,
    ReadOptions o,
    Stopwatch sw,
  ) async {
    final passes = <ReadingResult>[
      _sourceBoxes(first, {1: firstPage}),
    ];
    var angle = firstPage.geometry.angle;
    var timedOut = false;
    Future<ReadingResult> pass(double a, int psm) async {
      final lines = await _pass(h, budget, angle: a, scale: 1, psm: psm);
      final p = _OcrPage(1, _identity(h, a), lines, const []);
      return _sourceBoxes(
        _rules(DocText([p.page], source: TextSource.ocr), o, hint: family),
        {1: p},
      );
    }

    try {
      if (keyFieldsFound(first) < 2) {
        final flipped = normalizeAngle(angle + 180);
        final r = await pass(flipped, 3);
        if (keyFieldsFound(r) > keyFieldsFound(first)) {
          angle = flipped;
          passes
            ..clear()
            ..add(r);
        }
      }
      final verso = passes.first.docType == 'carta_verso';
      for (final psm in verso ? const [6, 4] : const [4, 6]) {
        if (hasAllKeyFields(mergeOcrPasses(passes))) break;
        passes.add(await pass(angle, psm));
      }
    } on OcrTimeout {
      timedOut = true;
    }
    return DocumentReading(
      result: _withWarning(
        mergeOcrPasses(passes),
        timedOut ? 'leitura_incompleta' : null,
      ),
      kind: FileKind.image,
      uprightAngles: {1: angle},
      elapsed: sw.elapsed,
    );
  }

  // ------------------------------------------------------------------- Word

  @override
  Future<WordConversion> convertWord(ExtractionInput input) => _guard(() async {
    if (input.kind == FileKind.legacyWord) {
      return const WordConversion(block: CheckIssue.docAntigo);
    }
    final content = unpackDocx(input.bytes);
    if (content.failure != null || content.media.isEmpty) {
      return WordConversion(
        block: CheckIssue.docxSemImagens,
        skipped: content.skipped,
      );
    }
    if (!await _backend.imagesSupported) {
      return const WordConversion(completed: false);
    }
    final images = <ConvertedImage>[];
    var skipped = content.skipped;
    for (final m in content.media) {
      try {
        images.add(
          ConvertedImage(
            name: m.name,
            jpeg: await _backend.toJpeg(m.bytes, m.mimeType),
          ),
        );
      } on Object {
        skipped++;
      }
    }
    if (images.isEmpty) {
      return WordConversion(block: CheckIssue.docxSemImagens, skipped: skipped);
    }
    return WordConversion(images: images, skipped: skipped);
  }, const WordConversion(completed: false));

  // ------------------------------------------------------------ renderizar

  @override
  Future<RenderedPage?> renderPdfPage(
    ExtractionInput input,
    int page, {
    int width = 1200,
  }) => _guard(() async {
    if (input.kind != FileKind.pdf || !await _backend.imagesSupported) {
      return null;
    }
    final PdfHandle pdf;
    try {
      pdf = await _backend.openPdf(input.bytes);
    } on PdfOpenException {
      return null;
    }
    try {
      if (page < 1 || page > pdf.pages) return null;
      final e = await _backend.pdfRenderJpeg(pdf, page, width: width);
      return RenderedPage(
        jpeg: e.bytes,
        width: e.width,
        height: e.height,
        pages: pdf.pages,
      );
    } finally {
      await _backend.closePdf(pdf);
    }
  }, null);

  // ---------------------------------------------------------------- memória

  @override
  Future<void> releaseOcr() => _backend.terminateOcr();

  @override
  Future<void> dispose() async {
    _disposed = true;
    _cache.clear();
    await _backend.dispose();
  }

  /// Qualquer falha do navegador vira "não verificado" / "não foi possível
  /// ler": nunca bloqueia nem rebenta o fluxo (2.14, 4.5).
  Future<T> _guard<T>(Future<T> Function() f, T fallback) async {
    try {
      return await f();
    } on Object {
      return fallback;
    }
  }
}

class _PartialPage implements Exception {
  const _PartialPage(this.page);

  final _OcrPage page;
}
