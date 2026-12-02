// Motor de leitura da 004a: interface única para o fluxo do cliente
// (tarefas 3 e 6) e para a ficha do mediador (tarefas 3 e 4).
//
// - Não conhece o Supabase: recebe bytes e devolve campos, caixas e avisos.
// - Nada sai do navegador para terceiros; nada de texto bruto do OCR fica
//   guardado (só `ReadingResult`, com valores, em memória).
// - Nunca bloqueia a interface: o trabalho pesado corre em Web Workers e
//   qualquer falha ou limite de tempo devolve "não verificado" (2.14) ou
//   "não foi possível ler" (4.5).
//
// Cliente (por ficheiro, antes da compressão da 003):
//   1. `quickCheck` logo (qualidade da imagem, PDF protegido/corrompido/em
//      branco/de outro tipo, .doc recusado). `.docx`: `convertWord` e
//      verificar cada JPEG como imagem.
//   2. Se `heavy != null`: `deepCheck` numa `ExtractionQueue` (máx. 2 em
//      simultâneo, `estimateCost` ordena da mais demorada para a menor).
//   3. Por item do CC, depois de todos os ficheiros: `checkCcSides` com as
//      leituras (`FileCheck.reading`) dos ficheiros com `sidesReliable`.
// Mediador: `read` por ficheiro (cache por ficheiro na sessão; `refresh`
// para "Ler de novo"), `crossCheck` com as leituras do pedido,
// `renderPdfPage` para o documento ao lado, `dispose` ao fechar a revisão.

import 'platform/backend.dart';
import 'platform/backend_platform.dart';
import 'platform/engine.dart';
import 'platform/models.dart';
import 'platform/quality.dart';
import 'rules/rules.dart';

export 'platform/file_kind.dart' show FileKind, detectFileKind;
export 'platform/models.dart';
export 'platform/quality.dart' show QualityThresholds;
export 'platform/work_queue.dart' show ExtractionCancelled, ExtractionQueue;
export 'rules/rules.dart';

abstract interface class ExtractionEngine {
  /// O motor da plataforma (no navegador, o real; fora dele, indisponível).
  factory ExtractionEngine({
    ExtractionLimits limits = const ExtractionLimits(),
    QualityThresholds thresholds = const QualityThresholds(),
  }) => ExtractionEngineImpl(
    createPlatformBackend(),
    limits: limits,
    thresholds: thresholds,
  );

  /// Para testes: motor sobre um backend dado.
  factory ExtractionEngine.withBackend(
    ExtractionBackend backend, {
    ExtractionLimits limits,
    QualityThresholds thresholds,
    DateTime Function()? clock,
  }) = ExtractionEngineImpl;

  /// Verificações rápidas do cliente (< 2 s, 2.7 a 2.9 e 2.16 para .doc).
  /// `expected` = tipo pedido no item (`DocFamily.cc` liga a verificação do CC).
  Future<FileCheck> quickCheck(ExtractionInput input, {DocFamily? expected});

  /// Verificação pesada do cliente (OCR do CC em foto ou PDF digitalizado,
  /// 2.10), com limite de tempo. Correr numa `ExtractionQueue`.
  Future<FileCheck> deepCheck(ExtractionInput input, {DocFamily? expected});

  /// Leitura para a ficha (PDF com texto, PDF digitalizado, foto).
  Future<DocumentReading> read(
    ExtractionInput input, {
    ReadOptions options = const ReadOptions(),
  });

  /// Word para JPEG (2.16). `.doc` e `.docx` sem imagens devolvem `block`.
  Future<WordConversion> convertWord(ExtractionInput input);

  /// Página de um PDF em JPEG (documento ao lado da ficha). Null se não
  /// for possível.
  Future<RenderedPage?> renderPdfPage(
    ExtractionInput input,
    int page, {
    int width = 1200,
  });

  /// Esquece os resultados guardados de um ficheiro (`ExtractionInput.key`).
  void forget(String key);

  /// Termina o worker do OCR (sair do ecrã do cliente): ~100 MB.
  Future<void> releaseOcr();

  /// Liberta tudo ao fechar a revisão (4.22): OCR, PDFs, imagens e cache.
  Future<void> dispose();
}
