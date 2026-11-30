import 'dart:typed_data';

/// Bucket privado dos ficheiros das respostas (003).
const requestFilesBucket = 'request-files';

/// Duração das URL assinadas (decisão 5 da spec): 60 s.
const signedUrlLifetime = Duration(seconds: 60);

/// Objetos do bucket `request-files`. Falhas chegam como `ResponseFailure`
/// (`network`, `storageRejected` ou `unknown`).
abstract interface class RequestFileStorage {
  /// Carrega [bytes] em [path] (`<uid>/<uuid>.<ext>`) sempre sem substituir
  /// (`upsert: false`). Se o objeto já existir (uma tentativa anterior que
  /// chegou ao servidor), conta como carregado: o caminho é único e só o
  /// dono o escreve. [onProgress] recebe 0..1.
  Future<void> upload(
    String path,
    Uint8List bytes, {
    required String contentType,
    void Function(double progress)? onProgress,
  });

  /// Apaga objetos. Só caminhos devolvidos pelo servidor
  /// (`remove_request_file`, `delete_my_file`, `my_pending_file_deletions`)
  /// ou objetos ainda não registados pela própria app.
  Future<void> remove(List<String> paths);
}

/// URL assinada, válida até [expiresAt]. Nunca se guarda nem se reutiliza
/// depois de expirar: "Abrir de novo" pede outra.
class SignedFileUrl {
  const SignedFileUrl({required this.url, required this.expiresAt});

  final Uri url;
  final DateTime expiresAt;

  bool isExpired(DateTime now) => !now.isBefore(expiresAt);
}

/// Gera a URL assinada de 60 s para abrir ou descarregar um ficheiro, pela
/// função de servidor `sign-file-url` (decisão D1 = B): o servidor valida com
/// a sessão e fixa os 60 s; a app nunca escolhe a duração nem usa
/// `createSignedUrl`. O mediador não lê objetos diretamente.
abstract interface class SignedFileUrls {
  /// [fileId] é `ResponseFile.fileId` (nunca o caminho no Storage).
  /// [download] pede o ficheiro como anexo com o nome original.
  Future<SignedFileUrl> sign(String fileId, {bool download = false});
}

/// Recusa sempre, sem pedir nada (testes e ligações ainda por fazer).
class UnavailableFileUrls implements SignedFileUrls {
  const UnavailableFileUrls(this.failure);

  /// A falha a lançar (a UI mostra a mensagem genérica).
  final Exception failure;

  @override
  Future<SignedFileUrl> sign(String fileId, {bool download = false}) =>
      Future.error(failure);
}
