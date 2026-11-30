import 'package:web/web.dart' as web;

import 'file_url_opener.dart';

/// Na web: "Abrir" usa um separador novo aberto já no toque e a que se dá o
/// destino depois; "Descarregar" navega com um `<a download>` (a função
/// responde com `Content-Disposition` e o nome original).
FileUrlOpener platformFileUrlOpener() => const BrowserFileUrlOpener();

class BrowserFileUrlOpener implements FileUrlOpener {
  const BrowserFileUrlOpener();

  @override
  FileUrlTarget prepare({required bool download}) {
    if (download) return const _DownloadTarget();
    final win = web.window.open('', '_blank');
    // O separador novo não deve poder mexer nesta página.
    if (win != null) win.opener = null;
    return _TabTarget(win);
  }
}

class _TabTarget implements FileUrlTarget {
  const _TabTarget(this._win);

  final web.Window? _win;

  @override
  void go(Uri url) {
    final win = _win;
    if (win == null) {
      // Bloqueado pelo navegador: abre no mesmo separador não faz sentido;
      // tenta de novo (pode dar).
      web.window.open(url.toString(), '_blank');
      return;
    }
    win.location.href = url.toString();
  }

  @override
  void cancel() => _win?.close();
}

class _DownloadTarget implements FileUrlTarget {
  const _DownloadTarget();

  @override
  void go(Uri url) {
    final a = web.document.createElement('a') as web.HTMLAnchorElement
      ..href = url.toString()
      ..download = ''
      ..rel = 'noopener';
    web.document.body?.append(a);
    a.click();
    a.remove();
  }

  @override
  void cancel() {}
}
