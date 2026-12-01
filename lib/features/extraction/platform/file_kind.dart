// Tipo do ficheiro pelos primeiros bytes (e, só em último caso, pelo nome).

import 'dart:typed_data';

enum FileKind { image, pdf, word, legacyWord, other }

bool _starts(Uint8List b, List<int> sig) {
  if (b.length < sig.length) return false;
  for (var i = 0; i < sig.length; i++) {
    if (b[i] != sig[i]) return false;
  }
  return true;
}

/// Contentor OLE (CFB): `.doc` antigo, ou `.docx` protegido por palavra-passe.
bool isOleContainer(Uint8List b) =>
    _starts(b, const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);

bool isZip(Uint8List b) => _starts(b, const [0x50, 0x4B, 0x03, 0x04]);

FileKind detectFileKind(
  Uint8List bytes, {
  String mimeType = '',
  String? fileName,
}) {
  final name = (fileName ?? '').toLowerCase();
  final mime = mimeType.toLowerCase();
  // %PDF pode vir depois de lixo inicial (até 1 KB, como os leitores aceitam).
  final head = bytes.length > 1024 ? bytes.sublist(0, 1024) : bytes;
  for (var i = 0; i + 4 < head.length; i++) {
    if (head[i] == 0x25 &&
        head[i + 1] == 0x50 &&
        head[i + 2] == 0x44 &&
        head[i + 3] == 0x46) {
      return FileKind.pdf;
    }
  }
  if (_starts(bytes, const [0xFF, 0xD8, 0xFF]) ||
      _starts(bytes, const [0x89, 0x50, 0x4E, 0x47]) ||
      _starts(bytes, const [0x47, 0x49, 0x46, 0x38]) ||
      _starts(bytes, const [0x42, 0x4D]) ||
      (bytes.length > 12 &&
          _starts(bytes, const [0x52, 0x49, 0x46, 0x46]) &&
          bytes[8] == 0x57 &&
          bytes[9] == 0x45 &&
          bytes[10] == 0x42 &&
          bytes[11] == 0x50) ||
      (bytes.length > 12 &&
          bytes[4] == 0x66 &&
          bytes[5] == 0x74 &&
          bytes[6] == 0x79 &&
          bytes[7] == 0x70)) {
    return FileKind.image;
  }
  final wordName = name.endsWith('.docx') || mime.contains('wordprocessingml');
  if (isZip(bytes) && wordName) return FileKind.word;
  if (isOleContainer(bytes)) {
    // .docx protegido também é OLE: trata-se como Word (sem imagens legíveis).
    return wordName ? FileKind.word : FileKind.legacyWord;
  }
  if (name.endsWith('.doc') || mime == 'application/msword') {
    return FileKind.legacyWord;
  }
  if (mime.startsWith('image/')) return FileKind.image;
  if (mime == 'application/pdf') return FileKind.pdf;
  return FileKind.other;
}
