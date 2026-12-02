// Word (.docx) no navegador (2.16): é um zip; extraem-se as imagens de
// `word/media/*` e o texto de `word/document.xml`, em Dart puro (pacote
// `archive`). A conversão das imagens para JPEG é da plataforma.
// .doc antigo e .docx protegido (contentor OLE) não se leem.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Imagem embebida, ainda no formato original.
class DocxMedia {
  const DocxMedia(this.name, this.mimeType, this.bytes);

  final String name;
  final String mimeType;
  final Uint8List bytes;
}

enum DocxFailure { notZip, unreadable }

class DocxContent {
  const DocxContent({
    this.media = const [],
    this.text = '',
    this.skipped = 0,
    this.failure,
  });

  /// Pela ordem dos nomes (`image1`, `image2`, ...), que é a de inserção.
  final List<DocxMedia> media;

  /// Texto do documento (só em memória).
  final String text;

  /// Imagens em formatos que não se convertem (EMF, WMF, TIFF, SVG...).
  final int skipped;
  final DocxFailure? failure;
}

const _mimeByExt = {
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'bmp': 'image/bmp',
  'webp': 'image/webp',
};

/// Limites contra zips que se expandem demais.
const int maxDocxMediaBytes = 40 * 1024 * 1024;
const int maxDocxMediaTotal = 120 * 1024 * 1024;
const int maxDocxMediaCount = 30;
const int maxDocxXmlBytes = 20 * 1024 * 1024;

int _naturalIndex(String name) {
  final m = RegExp(r'(\d+)\.[a-z0-9]+$').firstMatch(name);
  return m == null ? 1 << 30 : int.parse(m.group(1)!);
}

DocxContent unpackDocx(Uint8List bytes) {
  if (bytes.length < 4 ||
      bytes[0] != 0x50 ||
      bytes[1] != 0x4B ||
      bytes[2] != 0x03 ||
      bytes[3] != 0x04) {
    return const DocxContent(failure: DocxFailure.notZip);
  }
  final Archive zip;
  try {
    zip = ZipDecoder().decodeBytes(bytes);
  } on Object {
    return const DocxContent(failure: DocxFailure.unreadable);
  }
  // Um .docx tem sempre entradas; um zip sem nenhuma está estragado.
  if (zip.files.isEmpty) {
    return const DocxContent(failure: DocxFailure.unreadable);
  }
  final media = <DocxMedia>[];
  var skipped = 0;
  var total = 0;
  var text = '';
  try {
    final entries = zip.files.where((f) => f.isFile).toList()
      ..sort((a, b) {
        final c = _naturalIndex(a.name).compareTo(_naturalIndex(b.name));
        return c != 0 ? c : a.name.compareTo(b.name);
      });
    for (final f in entries) {
      final name = f.name;
      if (name == 'word/document.xml') {
        if (f.size > maxDocxXmlBytes) continue;
        final xml = f.readBytes();
        if (xml != null) {
          text = _xmlText(utf8.decode(xml, allowMalformed: true));
        }
        continue;
      }
      if (!name.startsWith('word/media/')) continue;
      final ext = name.split('.').last.toLowerCase();
      final mime = _mimeByExt[ext];
      if (mime == null) {
        skipped++;
        continue;
      }
      if (media.length >= maxDocxMediaCount ||
          f.size > maxDocxMediaBytes ||
          total + f.size > maxDocxMediaTotal) {
        skipped++;
        continue;
      }
      final data = f.readBytes();
      if (data == null || data.isEmpty) {
        skipped++;
        continue;
      }
      total += data.length;
      media.add(DocxMedia(name, mime, data));
    }
  } on Object {
    return DocxContent(
      media: media,
      text: text,
      skipped: skipped,
      failure: media.isEmpty ? DocxFailure.unreadable : null,
    );
  }
  return DocxContent(media: media, text: text, skipped: skipped);
}

String _xmlText(String xml) {
  final paragraphs = xml.split(RegExp(r'</w:p>'));
  final out = <String>[];
  for (final p in paragraphs) {
    final t = p
        .replaceAll(RegExp(r'<w:tab[^>]*/>'), ' ')
        .replaceAll(RegExp(r'<[^>]+>'), '')
        .replaceAll('&amp;', '&')
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&apos;', "'")
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (t.isNotEmpty) out.add(t);
  }
  return out.join('\n');
}
