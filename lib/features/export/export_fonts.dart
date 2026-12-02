// Fontes do PDF: instâncias estáticas (só Latin) das fontes OFL do projeto,
// em `assets/fonts/export/`, embebidas no ficheiro. Nada de rede.
library;

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

class ExportFonts {
  const ExportFonts({
    required this.body,
    required this.bodyStrong,
    required this.mono,
    required this.serif,
    required this.serifItalic,
  });

  /// Atkinson Hyperlegible Next 400 e 600.
  final pw.Font body;
  final pw.Font bodyStrong;

  /// Atkinson Hyperlegible Mono 400.
  final pw.Font mono;

  /// Source Serif 4 600 e itálico 400 (wordmark).
  final pw.Font serif;
  final pw.Font serifItalic;

  static Future<ExportFonts>? _cache;

  static Future<ExportFonts> load() => _cache ??= _load().onError((e, s) {
    _cache = null;
    throw e!;
  });

  static Future<ExportFonts> _load() async {
    Future<pw.Font> font(String name) async {
      final data = await rootBundle.load('assets/fonts/export/$name.ttf');
      return pw.Font.ttf(data);
    }

    final fonts = await Future.wait([
      font('AtkinsonNext-Regular'),
      font('AtkinsonNext-SemiBold'),
      font('AtkinsonMono-Regular'),
      font('SourceSerif4-SemiBold'),
      font('SourceSerif4-Italic'),
    ]);
    return ExportFonts(
      body: fonts[0],
      bodyStrong: fonts[1],
      mono: fonts[2],
      serif: fonts[3],
      serifItalic: fonts[4],
    );
  }
}
