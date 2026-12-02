import 'dart:math';
import 'dart:typed_data';

import '../../extraction/extraction.dart';
import '../domain/response_models.dart';
import 'file_preparation.dart';

/// Fase de um ficheiro a carregar (2.10). "Carregado" ([done]) só depois da
/// resposta de `attach_new_file`.
enum UploadPhase {
  /// "A reduzir o tamanho ({tamanho})…" (validação e compressão).
  preparing,

  /// "A enviar · n%" (bytes para o Storage).
  uploading,

  /// Objeto no Storage, à espera do registo (`attach_new_file`). A UI mostra
  /// ainda "A enviar · 100%".
  attaching,

  /// "Carregado": o servidor registou e ligou o ficheiro.
  done,

  /// "Não foi carregado: …" com "Tentar novamente" (se [UploadTask.canRetry])
  /// e "Remover".
  failed,

  /// Recusado antes de sair do aparelho ([UploadTask.rejection]).
  rejected,

  /// O cliente cancelou; nada fica registado.
  cancelled,
}

/// Um ficheiro em curso num item (ou nas condições particulares, com
/// [requestItemId] nulo). Mutável só pelo controlador.
class UploadTask {
  UploadTask({
    required this.localId,
    required this.requestItemId,
    required this.picked,
    this.replacesLinkId,
    this.wordOrigin,
  }) : name = picked.name;

  /// Identificador local (para a UI e para cancelar/tentar de novo).
  final String localId;
  final String? requestItemId;
  final PickedDocument picked;

  /// "Substituir": ligação trocada por esta, atomicamente, no servidor.
  final String? replacesLinkId;

  /// 004a (2.16): imagem tirada de um Word ("Convertido de Word: n imagens").
  final WordOrigin? wordOrigin;

  /// 004a: bytes originais (antes da compressão, 2.7), só em memória até a
  /// verificação acabar.
  Uint8List? checkBytes;
  String? checkMime;

  /// 004a: verificação rápida a correr em paralelo com o envio.
  Future<FileCheck>? quickCheck;

  /// Nome mostrado (o original; passa a `.jpg` quando a imagem é convertida).
  String name;
  UploadPhase phase = UploadPhase.preparing;

  /// Tamanho do original (mostrado em "A reduzir o tamanho (5,1 MB)…").
  int? originalSize;

  /// 0..1 durante [UploadPhase.uploading].
  double progress = 0;

  /// Depois de preparado.
  PreparedFile? prepared;

  /// Caminho `<uid>/<uuid>.<ext>`: gerado uma vez e mantido nas novas
  /// tentativas (o servidor não duplica o mesmo objeto).
  String? objectPath;

  /// O objeto já está no Storage (a nova tentativa só repete o registo).
  bool uploaded = false;

  /// Resposta do servidor ([UploadPhase.done]).
  AttachedFile? attached;

  /// Porque falhou ([UploadPhase.failed]).
  ResponseFailureKind? failure;

  /// Porque foi recusado ([UploadPhase.rejected]).
  FileRejection? rejection;

  bool cancelRequested = false;

  /// A preparar, a enviar ou a registar.
  bool get active =>
      phase == UploadPhase.preparing ||
      phase == UploadPhase.uploading ||
      phase == UploadPhase.attaching;

  /// Ocupa um lugar no limite de 5 por item (ainda não está nas linhas do
  /// servidor): em curso, ou à espera de "Tentar novamente".
  bool get holdsSlot => active || canRetry;

  /// "Tentar novamente" só resolve falhas de ligação ou do servidor; os
  /// limites (tipo, tamanho, contagem, quota) e o acesso não.
  bool get canRetry =>
      phase == UploadPhase.failed &&
      switch (failure) {
        ResponseFailureKind.network ||
        ResponseFailureKind.unknown ||
        ResponseFailureKind.fileNotFound => true,
        _ => false,
      };
}

/// Caminho do objeto no Storage: `<auth.uid()>/<uuid v4>.<ext>`, minúsculas,
/// só identificadores (nunca o nome do ficheiro).
String newObjectPath(String userId, String extension, {Random? random}) {
  final ext = extension.toLowerCase();
  if (ext != 'pdf' && ext != 'jpg' && ext != 'png') {
    throw ArgumentError.value(extension, 'extension');
  }
  return '${userId.toLowerCase()}/${uuidV4(random)}.$ext';
}

/// UUID v4 (RFC 4122) com gerador seguro.
String uuidV4([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int from, int to) => [
    for (var i = from; i < to; i++) b[i].toRadixString(16).padLeft(2, '0'),
  ].join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Imagem convertida de um Word: o nome do .docx e a posição (2.16).
class WordOrigin {
  const WordOrigin({
    required this.wordName,
    required this.index,
    required this.count,
  });

  final String wordName;

  /// 0 a [count] - 1.
  final int index;
  final int count;
}
