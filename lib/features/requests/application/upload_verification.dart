// Verificação no envio do cliente (004a, spec 2.6 a 2.20; decisões de 30/11
// e 01/12): estado por ficheiro e por item, que os ecrãs mostram sem lógica
// própria. O motor é o `ExtractionEngine` (nada sai do aparelho); o
// controlador (`RespondController`) decide quando correr, retirar e marcar.

import 'dart:async';
import 'dart:typed_data';

import '../../extraction/extraction.dart';
import '../data/file_bytes_loader.dart';
import '../domain/reopen_models.dart';
import 'file_upload.dart';

/// Passo da verificação de um ficheiro já carregado (o upload e a
/// preparação são do [UploadTask]). Vocabulário do `DESIGN.md`.
enum VerificationPhase {
  /// "Na fila para verificar" (verificação pesada à espera de vez).
  queued,

  /// "A verificar…".
  verifying,

  /// "Verificado".
  verified,

  /// "Carregado": a verificação não correu, falhou ou passou de 15 s (2.14).
  notRun,

  /// "Carregado · à espera da sua escolha": dúvida com "Carregar outra" e
  /// "Manter esta" (2.11).
  doubt,

  /// "Com aviso": o cliente manteve o ficheiro (marca no servidor, 2.12).
  kept,

  /// A retirar do servidor (bloqueio); depois passa a [WithdrawnFile].
  withdrawing,
}

/// Lado do Cartão de Cidadão num ficheiro.
enum CcSide { front, back, both }

/// Estado da verificação de uma ligação (`linkId`). Mutável só pelo
/// controlador.
class FileVerification {
  FileVerification({
    required this.linkId,
    required this.requestItemId,
    required this.name,
    required this.isPhoto,
    this.wordOrigin,
    this.sizeBytes,
    this.phase = VerificationPhase.verifying,
  });

  /// Tamanho do ficheiro (para a linha do retirado).
  final int? sizeBytes;

  final String linkId;
  final String? requestItemId;
  final String name;

  /// Foto ("Carregar outra" / "Manter esta") ou PDF ("Carregar outro" /
  /// "Manter este").
  final bool isPhoto;
  final WordOrigin? wordOrigin;

  VerificationPhase phase;

  /// Avisos de dúvida com código do servidor (`desfocada`, `escura`,
  /// `tipo_incerto`); `pdf_digitalizado` fica em [scannedPdf].
  List<CheckIssue> warnings = const [];

  /// "PDF digitalizado: confirme que se lê bem" (só informativo, 2.8).
  bool scannedPdf = false;

  /// Leitura em memória (CC: provas para o lado em falta). Nunca texto.
  ReadingResult? reading;
  bool sidesReliable = false;

  /// Tempo da verificação (toast só acima de 5 s, 2.18).
  Duration elapsed = Duration.zero;

  /// Lado do CC que este ficheiro mostra, lido dos campos esperados (só com
  /// leitura fiável; nulo se não é um CC ou não se sabe). "frente",
  /// "verso" ou "frente e verso" no metadado.
  CcSide? get ccSide {
    final r = reading;
    if (!sidesReliable || r == null) return null;
    final v = checkCcSides([r]);
    if (v.versoPresent && v.frontPresent) return CcSide.both;
    if (v.versoPresent) return CcSide.back;
    if (v.frontPresent) return CcSide.front;
    return null;
  }

  /// Marca confirmada pelo servidor (`set_file_check`).
  String? markedKind;

  /// A gravar a marca ("Manter esta" em curso).
  bool marking = false;

  /// Bytes originais para a verificação pesada; libertados no fim.
  Uint8List? bytes;
  String? mime;

  bool get pending =>
      phase == VerificationPhase.queued || phase == VerificationPhase.verifying;

  /// Código do aviso de dúvida (o primeiro), para a marca e a métrica.
  String? get doubtKind => warnings.isEmpty ? null : warnings.first.code;
}

/// Ficheiro retirado por um bloqueio (2.11): já não existe no servidor; a
/// linha riscada fica até o cliente carregar outro no item.
class WithdrawnFile {
  const WithdrawnFile({
    required this.requestItemId,
    required this.name,
    required this.issue,
    required this.at,
    this.sizeBytes,
    this.recognized,
    this.expected,
    this.wordOrigin,
  });

  final String? requestItemId;
  final String name;

  /// Motivo do bloqueio (`corrompido`, `protegido`, `em_branco`,
  /// `resolucao`, `cc_fora_validade`, `outro_documento`).
  final CheckIssue issue;
  final DateTime at;

  /// Tamanho do ficheiro que o cliente escolheu (nulo se não se sabe).
  final int? sizeBytes;

  /// `outro_documento`: o que a app reconheceu ("Isto é {documento}…").
  final DocFamily? recognized;

  /// O que o item pede ("…não {documento pedido}").
  final DocFamily? expected;
  final WordOrigin? wordOrigin;

  /// A saída "Fale com o seu mediador" só nos motivos que dependem do
  /// documento (validade, outro documento).
  bool get offersMediator =>
      issue == CheckIssue.ccForaValidade || issue == CheckIssue.outroDocumento;
}

/// Aviso destacado do item (lado do CC em falta pelos campos esperados,
/// 2.10): não bloqueia, entra na confirmação antes de enviar.
class ItemFlag {
  ItemFlag({required this.requestItemId, required this.checkKind});

  final String requestItemId;

  /// `cc_falta_verso`, `cc_falta_frente`, `mrz_ilegivel` ou `lado_incerto`.
  final String checkKind;

  /// "Manter assim".
  bool kept = false;

  bool get missingVerso => checkKind == CheckKind.ccFaltaVerso;
  bool get missingFront => checkKind == CheckKind.ccFaltaFrente;
}

/// Porque é que um documento entra na confirmação antes de enviar (2.20).
enum SendFlagReason {
  /// Dúvida por decidir (D14: não bloqueia o envio).
  doubt,

  /// Dúvida mantida com "Manter esta".
  kept,

  /// Aviso destacado do item (lado do CC).
  itemFlag,

  /// "Não foi possível verificar este ficheiro."
  notRun,
}

/// Uma linha da confirmação antes de enviar.
class SendFlag {
  const SendFlag({
    required this.requestItemId,
    required this.reason,
    required this.checkKind,
    this.linkId,
    this.fileName,
  });

  final String? requestItemId;
  final SendFlagReason reason;

  /// Código do servidor (`desfocada`, `cc_falta_verso`,
  /// `verificacao_nao_correu`...).
  final String checkKind;

  /// Ficheiro com o aviso (nulo no aviso do item).
  final String? linkId;
  final String? fileName;
}

/// Resumo da linha de estado do item ("A verificar · 1 de 2 verificados").
class ItemVerificationSummary {
  const ItemVerificationSummary({
    required this.uploading,
    required this.queued,
    required this.verifying,
    required this.verified,
    required this.total,
    required this.withWarning,
    required this.withdrawn,
  });

  /// A preparar ou a enviar.
  final int uploading;
  final int queued;
  final int verifying;

  /// Com resultado (verificado, com aviso, dúvida ou não verificado).
  final int verified;
  final int total;

  /// "· com aviso" (dúvida mantida, dúvida por decidir ou aviso do item).
  final bool withWarning;

  /// Ficheiros retirados à espera de outro.
  final int withdrawn;

  bool get busy => uploading > 0 || queued > 0 || verifying > 0;
}

/// No fim de um conjunto de verificações (2.18): o ecrã mostra um único
/// toast se alguma demorou mais de 5 s e o ficheiro está fora da janela.
class VerificationBatchDone {
  const VerificationBatchDone({
    required this.linkIds,
    required this.attentionItemIds,
    required this.longest,
  });

  /// Ficheiros verificados no conjunto (para saber se estão visíveis).
  final List<String> linkIds;

  /// Itens com dúvida, bloqueio ou aviso do item, pela ordem do pedido
  /// ("n documentos precisam da sua atenção"; "Ver" leva ao primeiro).
  final List<String?> attentionItemIds;
  final Duration longest;

  bool get wasLong => longest > const Duration(seconds: 5);
}

/// Motor + fila das verificações pesadas (máx. 2, a mais demorada primeiro)
/// + bytes dos ficheiros carregados noutra visita (2.19).
class ClientUploadVerifier {
  ClientUploadVerifier({
    required this.engine,
    ExtractionQueue? queue,
    this.loader,
    this.timeout = const Duration(seconds: 20),
  }) : queue = queue ?? ExtractionQueue();

  final ExtractionEngine engine;
  final ExtractionQueue queue;

  /// Para voltar a verificar ficheiros carregados antes (sem os bytes em
  /// memória). Nulo: esses ficheiros ficam "Carregado".
  final FileBytesLoader? loader;

  /// Rede de segurança por cima dos 15 s do próprio motor (2.14).
  final Duration timeout;

  Future<FileCheck> quick(
    String key,
    Uint8List bytes,
    String mime,
    String name,
    DocFamily? expected,
  ) => _safe(
    () => engine.quickCheck(
      ExtractionInput(key: key, bytes: bytes, mimeType: mime, fileName: name),
      expected: expected,
    ),
  );

  /// Verificação pesada na fila; [onStart] corre quando chega a vez.
  Future<FileCheck> deep(
    String key,
    Uint8List bytes,
    String mime,
    String name,
    DocFamily? expected,
    HeavyKind heavy, {
    void Function()? onStart,
  }) async {
    try {
      return await queue.add(() {
        onStart?.call();
        return _safe(
          () => engine.deepCheck(
            ExtractionInput(
              key: key,
              bytes: bytes,
              mimeType: mime,
              fileName: name,
            ),
            expected: expected,
          ),
        );
      }, cost: estimateCost(heavy, bytes.length));
    } on ExtractionCancelled {
      return const FileCheck.notRun();
    }
  }

  Future<WordConversion> convertWord(
    String key,
    Uint8List bytes,
    String name,
  ) => engine
      .convertWord(
        ExtractionInput(
          key: key,
          bytes: bytes,
          mimeType:
              'application/vnd.openxmlformats-officedocument.'
              'wordprocessingml.document',
          fileName: name,
        ),
      )
      .timeout(timeout)
      .catchError((Object _) => const WordConversion(completed: false));

  Future<FileCheck> _safe(Future<FileCheck> Function() run) async {
    try {
      return await run().timeout(timeout);
    } on Object {
      return const FileCheck.notRun();
    }
  }

  /// O cliente saiu do ecrã: as pesadas por começar não correm e o OCR
  /// liberta a memória (~100 MB).
  void leave(Iterable<String> keys) {
    queue.cancelPending();
    for (final k in keys) {
      engine.forget(k);
    }
    unawaited(engine.releaseOcr().catchError((Object _) {}));
  }
}
