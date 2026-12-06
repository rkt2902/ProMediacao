import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

const _scriptUrl =
    'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

Future<void>? _scriptLoading;

/// Carrega o script da Cloudflare uma só vez (só quando a página o pede).
Future<void> _loadScript() {
  if (globalContext.has('turnstile')) return Future.value();
  return _scriptLoading ??= () {
    final done = Completer<void>();
    final script = web.document.createElement('script') as web.HTMLScriptElement
      ..src = _scriptUrl
      ..async = true;
    script.onload = ((web.Event _) => done.complete()).toJS;
    script.onerror = ((web.Event _) {
      _scriptLoading = null;
      done.completeError('turnstile');
    }).toJS;
    web.document.head!.append(script);
    return done.future;
  }();
}

int _viewCounter = 0;

/// Na web: um `div` de 65 de altura onde o Turnstile desenha o seu widget
/// (`HtmlElementView`). Os três resultados (token, expirou, erro) vão para a
/// página; o token nunca é guardado aqui.
class PlatformTurnstile extends StatefulWidget {
  const PlatformTurnstile({
    super.key,
    required this.siteKey,
    required this.onToken,
    required this.onExpired,
    required this.onError,
  });

  final String siteKey;
  final ValueChanged<String> onToken;
  final VoidCallback onExpired;
  final VoidCallback onError;

  @override
  State<PlatformTurnstile> createState() => _PlatformTurnstileState();
}

class _PlatformTurnstileState extends State<PlatformTurnstile> {
  late final String _viewType = 'promediacao-turnstile-${_viewCounter++}';
  JSAny? _widgetId;
  bool _disposed = false;

  @override
  void initState() {
    super.initState();
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final div = web.document.createElement('div') as web.HTMLDivElement;
      div.style
        ..width = '100%'
        ..height = '100%';
      unawaited(_render(div));
      return div;
    });
  }

  Future<void> _render(web.HTMLDivElement div) async {
    try {
      await _loadScript();
    } on Object {
      if (!_disposed) widget.onError();
      return;
    }
    if (_disposed) return;
    final params = JSObject()
      ..['sitekey'] = widget.siteKey.toJS
      ..['theme'] = 'light'.toJS
      ..['callback'] = ((JSString token) {
        if (!_disposed) widget.onToken(token.toDart);
      }).toJS
      ..['expired-callback'] = (() {
        if (!_disposed) widget.onExpired();
      }).toJS
      ..['error-callback'] = ((JSAny? _) {
        if (!_disposed) widget.onError();
        return true.toJS;
      }).toJS;
    final turnstile = globalContext['turnstile'] as JSObject;
    _widgetId = turnstile.callMethod('render'.toJS, div, params);
  }

  @override
  void dispose() {
    _disposed = true;
    final id = _widgetId;
    if (id != null && globalContext.has('turnstile')) {
      try {
        (globalContext['turnstile'] as JSObject).callMethod('remove'.toJS, id);
      } on Object {
        // O elemento já saiu da página.
      }
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _viewType);
}
