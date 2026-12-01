// Word (.docx) em Dart puro (2.16): imagens de word/media e texto.
// Ficheiros construídos no próprio teste, com conteúdo sintético.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/platform/docx.dart';

Uint8List _zip(Map<String, List<int>> files) {
  final a = Archive();
  files.forEach((name, data) => a.addFile(ArchiveFile.bytes(name, data)));
  return Uint8List.fromList(ZipEncoder().encode(a));
}

const _xml =
    '<w:document><w:body><w:p><w:r><w:t>Cartão de Cidadão (sintético)</w:t>'
    '</w:r></w:p><w:p><w:r><w:t>Frente &amp; verso</w:t></w:r></w:p>'
    '</w:body></w:document>';

void main() {
  test('extrai as imagens pela ordem e o texto; EMF fica de fora', () {
    final c = unpackDocx(
      _zip({
        '[Content_Types].xml': utf8.encode('<Types/>'),
        'word/document.xml': utf8.encode(_xml),
        'word/media/image10.png': [0x89, 0x50, 0x4E, 0x47, 1],
        'word/media/image2.jpeg': [0xFF, 0xD8, 0xFF, 2],
        'word/media/image3.emf': [1, 2, 3],
      }),
    );
    expect(c.failure, isNull);
    expect(c.media.map((m) => m.name), [
      'word/media/image2.jpeg',
      'word/media/image10.png',
    ]);
    expect(c.media.map((m) => m.mimeType), ['image/jpeg', 'image/png']);
    expect(c.skipped, 1);
    expect(c.text, 'Cartão de Cidadão (sintético)\nFrente & verso');
  });

  test('sem imagens', () {
    final c = unpackDocx(_zip({'word/document.xml': utf8.encode(_xml)}));
    expect(c.failure, isNull);
    expect(c.media, isEmpty);
  });

  test('não é zip (.doc antigo ou .docx protegido) e zip estragado', () {
    final ole = Uint8List.fromList([
      0xD0,
      0xCF,
      0x11,
      0xE0,
      0xA1,
      0xB1,
      0x1A,
      0xE1,
    ]);
    expect(unpackDocx(ole).failure, DocxFailure.notZip);
    final broken = Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 9, 9, 9, 9]);
    expect(unpackDocx(broken).failure, DocxFailure.unreadable);
  });
}
