export 'file_url_opener_io.dart'
    if (dart.library.js_interop) 'file_url_opener_web.dart';

/// Onde vai parar a URL assinada de um ficheiro. [FileUrlOpener.prepare]
/// chama-se logo no toque (antes de esperar pela função de servidor): os
/// navegadores só deixam abrir um separador novo durante o gesto do
/// utilizador. A URL nunca se guarda: [go] usa-a uma vez e [cancel] fecha o
/// separador se o pedido falhou.
abstract interface class FileUrlOpener {
  FileUrlTarget prepare({required bool download});
}

abstract interface class FileUrlTarget {
  /// Abre ou descarrega [url] (de 60 s).
  void go(Uri url);

  /// O pedido falhou: fecha o separador em branco.
  void cancel();
}
