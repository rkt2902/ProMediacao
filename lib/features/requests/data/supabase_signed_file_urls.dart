import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/file_storage.dart';
import '../domain/response_models.dart';

/// URL assinadas de 60 s pela função `sign-file-url` (contrato em
/// `supabase/functions/README.md`), com a sessão de quem pede. Serve o
/// mediador e o cliente: nunca se usa `createSignedUrl`.
class SupabaseSignedFileUrls implements SignedFileUrls {
  SupabaseSignedFileUrls(this._client, {DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const function = 'sign-file-url';

  final SupabaseClient _client;
  final DateTime Function() _now;

  @override
  Future<SignedFileUrl> sign(String fileId, {bool download = false}) async {
    final asked = _now();
    try {
      final res = await _client.functions.invoke(
        function,
        body: {'file_id': fileId, if (download) 'download': true},
      );
      return parse(res.data, asked);
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Lê a resposta 200 (pública para teste). A validade conta a partir do
  /// pedido e nunca passa os 60 s, mesmo que o servidor diga mais.
  static SignedFileUrl parse(Object? data, DateTime asked) {
    final url = data is Map && data['ok'] == true
        ? Uri.tryParse('${data['signed_url']}')
        : null;
    if (url == null || !url.hasScheme) {
      throw const ResponseFailure(ResponseFailureKind.unknown);
    }
    final secs = data is Map && data['expires_in'] is num
        ? (data['expires_in'] as num).toInt()
        : signedUrlLifetime.inSeconds;
    final life = Duration(seconds: secs.clamp(1, signedUrlLifetime.inSeconds));
    return SignedFileUrl(url: url, expiresAt: asked.add(life));
  }

  /// Classificação das falhas (pública para teste): 404 = "já não está
  /// disponível" (não distingue o motivo); sem rede = `network`; o resto é
  /// genérico.
  static ResponseFailure mapError(Object e) {
    if (e is ResponseFailure) return e;
    if (e is FunctionException) {
      final details = e.details;
      final error = details is Map ? details['error'] : null;
      final code = error is Map ? error['code'] : null;
      if (e.status == 404 || code == 'not_found') {
        return const ResponseFailure(ResponseFailureKind.fileNotFound);
      }
      return const ResponseFailure(ResponseFailureKind.unknown);
    }
    if (e is AuthRetryableFetchException) {
      return const ResponseFailure(ResponseFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const ResponseFailure(ResponseFailureKind.unknown);
    }
    return const ResponseFailure(ResponseFailureKind.network);
  }
}
