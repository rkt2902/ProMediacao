import 'dart:async';
import 'dart:typed_data';

import 'package:promediacao/features/extraction/extraction.dart';

/// Motor de leitura em memória (004a): respostas por nome do ficheiro
/// (cliente) ou por chave (mediador). [deepGates] seguram a verificação
/// pesada de um ficheiro até `complete()`.
class FakeExtractionEngine implements ExtractionEngine {
  final Map<String, FileCheck> quick = {};
  final Map<String, FileCheck> deep = {};
  final Map<String, WordConversion> word = {};
  final Map<String, DocumentReading> readings = {};
  final Map<String, Completer<void>> deepGates = {};
  final Map<String, Completer<void>> readGates = {};
  final List<String> calls = [];
  final List<String> forgotten = [];
  final List<ReadOptions> readOptions = [];
  int releaseOcrCount = 0;
  bool disposed = false;

  @override
  Future<FileCheck> quickCheck(
    ExtractionInput input, {
    DocFamily? expected,
  }) async {
    calls.add('quick:${input.fileName}:${expected?.name}');
    return quick[input.fileName] ?? const FileCheck();
  }

  @override
  Future<FileCheck> deepCheck(
    ExtractionInput input, {
    DocFamily? expected,
  }) async {
    calls.add('deep:${input.fileName}');
    final g = deepGates[input.fileName];
    if (g != null) await g.future;
    return deep[input.fileName] ?? const FileCheck();
  }

  @override
  Future<DocumentReading> read(
    ExtractionInput input, {
    ReadOptions options = const ReadOptions(),
  }) async {
    calls.add('read:${input.key}${options.refresh ? ':refresh' : ''}');
    readOptions.add(options);
    final g = readGates[input.key];
    if (g != null) await g.future;
    return readings[input.key] ??
        DocumentReading(
          result: ReadingResult(
            docType: 'desconhecido',
            status: ReadingStatus.semLeitura,
          ),
          kind: FileKind.pdf,
        );
  }

  @override
  Future<WordConversion> convertWord(ExtractionInput input) async {
    calls.add('word:${input.fileName}');
    return word[input.fileName] ??
        const WordConversion(block: CheckIssue.docxSemImagens);
  }

  @override
  Future<RenderedPage?> renderPdfPage(
    ExtractionInput input,
    int page, {
    int width = 1200,
  }) async => RenderedPage(
    jpeg: Uint8List.fromList(const [1, 2, 3]),
    width: width,
    height: width,
    pages: 1,
  );

  @override
  void forget(String key) => forgotten.add(key);

  @override
  Future<void> releaseOcr() async => releaseOcrCount++;

  @override
  Future<void> dispose() async => disposed = true;
}

/// Bytes de um `.docx` (ZIP) e de um `.doc` antigo (OLE).
Uint8List docxBytes() =>
    Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, ...List.filled(40, 0)]);

Uint8List docBytes() => Uint8List.fromList([
  0xD0,
  0xCF,
  0x11,
  0xE0,
  0xA1,
  0xB1,
  0x1A,
  0xE1,
  ...List.filled(40, 0),
]);
