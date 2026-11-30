import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/file_storage.dart';
import '../domain/response_models.dart';

/// Objetos do bucket `request-files` pela Storage API (decisão do lead:
/// `uploadBinary` normal, nunca o resumável, e sempre `upsert: false`).
class SupabaseRequestFileStorage implements RequestFileStorage {
  SupabaseRequestFileStorage(this._client);

  final SupabaseClient _client;

  StorageFileApi get _bucket => _client.storage.from(requestFilesBucket);

  @override
  Future<void> upload(
    String path,
    Uint8List bytes, {
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    // `uploadBinary` não dá progresso por bytes: 0 ao começar, 1 quando o
    // servidor responde (ver riscos no handoff da tarefa 2).
    onProgress?.call(0);
    try {
      await _bucket.uploadBinary(
        path,
        bytes,
        fileOptions: FileOptions(contentType: contentType, upsert: false),
      );
    } on Object catch (e) {
      final f = mapError(e);
      // O objeto já existe: uma tentativa anterior chegou ao servidor. O
      // caminho é um uuid gerado pela app, por isso é este mesmo ficheiro.
      if (f != null) throw f;
    }
    onProgress?.call(1);
  }

  @override
  Future<void> remove(List<String> paths) async {
    if (paths.isEmpty) return;
    try {
      await _bucket.remove(paths);
    } on Object catch (e) {
      throw mapError(e) ?? const ResponseFailure(ResponseFailureKind.unknown);
    }
  }

  /// Classificação das falhas da Storage API (pública para teste). `null` =
  /// o objeto já existia (conta como carregado).
  static ResponseFailure? mapError(Object e) {
    if (e is ResponseFailure) return e;
    if (e is StorageException) {
      final status = e.statusCode ?? '';
      final error = (e.error ?? '').toLowerCase();
      final message = e.message.toLowerCase();
      if (status == '409' ||
          error == 'duplicate' ||
          message.contains('already exists')) {
        return null;
      }
      if (status == '413' || message.contains('exceeded the maximum')) {
        return const ResponseFailure(ResponseFailureKind.fileTooLarge);
      }
      if (status == '415' || error.contains('invalid_mime')) {
        return const ResponseFailure(ResponseFailureKind.invalidFileType);
      }
      if (status == '403' ||
          status == '401' ||
          error == 'unauthorized' ||
          message.contains('row-level security')) {
        return const ResponseFailure(ResponseFailureKind.storageRejected);
      }
      return const ResponseFailure(ResponseFailureKind.unknown);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const ResponseFailure(ResponseFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const ResponseFailure(ResponseFailureKind.network);
  }
}

/// URL assinadas dos ficheiros do próprio cliente (`createSignedUrl(path,
/// 60)`). O mediador NÃO usa isto: a URL dele vem da função `sign-file-url`
/// (tarefa 1b), que implementa [SignedFileUrls] noutro sítio.
class SupabaseOwnFileUrls implements SignedFileUrls {
  SupabaseOwnFileUrls(this._client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  final SupabaseClient _client;
  final DateTime Function() _now;

  @override
  Future<SignedFileUrl> sign(
    String storagePath, {
    bool download = false,
    String? fileName,
  }) async {
    final asked = _now();
    try {
      final url = await _client.storage
          .from(requestFilesBucket)
          .createSignedUrl(
            storagePath,
            signedUrlLifetime.inSeconds,
            download: download
                ? (fileName == null
                      ? DownloadBehavior.withOriginalName
                      : DownloadBehavior.named(fileName))
                : null,
          );
      return SignedFileUrl(
        url: Uri.parse(url),
        // Conta a partir do pedido (nunca depois do servidor).
        expiresAt: asked.add(signedUrlLifetime),
      );
    } on Object catch (e) {
      final f = SupabaseRequestFileStorage.mapError(e);
      throw (f == null || f.kind == ResponseFailureKind.storageRejected)
          ? const ResponseFailure(ResponseFailureKind.fileNotFound)
          : f;
    }
  }
}
