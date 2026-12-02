import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/file_storage.dart';
import '../domain/response_models.dart';

/// Bytes de um ficheiro já guardado, para o ler no próprio navegador (004a:
/// leitura do mediador e nova verificação do cliente, 2.19). Os bytes vivem
/// só em memória e nunca saem para terceiros: a URL é a de 60 s do próprio
/// Supabase (`sign-file-url`).
abstract interface class FileBytesLoader {
  /// Lança [ResponseFailure] (`network`, `fileNotFound` ou `unknown`).
  Future<Uint8List> load(String fileId);
}

/// Pede a URL assinada e descarrega-a (um GET ao Storage do projeto).
class SignedUrlBytesLoader implements FileBytesLoader {
  SignedUrlBytesLoader(this._urls, {http.Client? client})
    : _client = client ?? http.Client();

  final SignedFileUrls _urls;
  final http.Client _client;

  /// Limite de segurança (o bucket aceita até 10 MiB por ficheiro).
  static const maxBytes = 12 * 1024 * 1024;

  @override
  Future<Uint8List> load(String fileId) async {
    final signed = await _urls.sign(fileId);
    try {
      final res = await _client.get(signed.url);
      if (res.statusCode == 404 || res.statusCode == 400) {
        throw const ResponseFailure(ResponseFailureKind.fileNotFound);
      }
      if (res.statusCode != 200 || res.bodyBytes.length > maxBytes) {
        throw const ResponseFailure(ResponseFailureKind.unknown);
      }
      return res.bodyBytes;
    } on ResponseFailure {
      rethrow;
    } on Object {
      throw const ResponseFailure(ResponseFailureKind.network);
    }
  }
}
