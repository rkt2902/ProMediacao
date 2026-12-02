import 'dart:typed_data';

import '../data/image_codec.dart';
import '../domain/response_models.dart';

/// Ficheiro escolhido pelo cliente, ainda por ler (o tamanho vê-se antes de
/// carregar os bytes, para recusar logo uma entrada acima de 25 MB).
class PickedDocument {
  const PickedDocument({
    required this.name,
    required this.length,
    required this.read,
    this.mimeType,
  });

  /// Atalho para testes e para ficheiros já em memória.
  factory PickedDocument.bytes(String name, Uint8List bytes, {String? mime}) =>
      PickedDocument(
        name: name,
        mimeType: mime,
        length: () async => bytes.length,
        read: () async => bytes,
      );

  final String name;
  final String? mimeType;
  final Future<int> Function() length;
  final Future<Uint8List> Function() read;
}

/// Porque é que um ficheiro não segue (antes de sair do aparelho). Os textos
/// da UI estão na spec (2.1, 2.2, 2.6, 2.7, 2.8).
enum FileRejection {
  /// "Formato não suportado. Use PDF, JPG, PNG ou HEIC" (2.1).
  unsupportedFormat,

  /// "Máximo de 5 ficheiros por item" (2.2).
  tooManyFiles,

  /// "Ficheiro demasiado grande (máximo 25 MB). Tire a foto de novo com
  /// menos resolução" (2.6).
  inputTooLarge,

  /// "O PDF tem mais de 10 MB. Digitalize em menor qualidade ou envie fotos
  /// das páginas" (2.8).
  pdfTooLarge,

  /// "Não foi possível ler esta foto. Tire-a de novo ou guarde-a como JPG"
  /// (2.7: HEIC que o navegador não converte, ou imagem estragada).
  unreadableImage,

  /// Sem ligação: carregar fica bloqueado (estado Offline).
  offline,

  /// 004a (2.16): `.doc` antigo, "Não carregado": "Os ficheiros .doc antigos
  /// não se abrem aqui." Métrica `bloqueio`/`doc_antigo`.
  legacyWord,

  /// 004a (2.16): `.docx` sem imagens (ou ilegível), "Não carregado": "Este
  /// documento Word não tem imagens." Métrica `bloqueio`/`docx_sem_imagens`.
  wordWithoutImages,
}

class FileRejectedException implements Exception {
  const FileRejectedException(this.reason);

  final FileRejection reason;

  @override
  String toString() => 'FileRejectedException($reason)';
}

/// Formato reconhecido pelos primeiros bytes (ou, sem eles, pelo nome).
enum DetectedFormat { pdf, jpeg, png, heic }

/// Pronto a carregar: bytes finais, tipo e extensão do objeto, nome a
/// registar (com `.jpg` quando a imagem foi convertida).
class PreparedFile {
  const PreparedFile({
    required this.bytes,
    required this.contentType,
    required this.extension,
    required this.originalName,
    required this.originalSize,
  });

  final Uint8List bytes;
  final String contentType;

  /// `pdf` ou `jpg` (minúsculas, sem ponto).
  final String extension;
  final String originalName;
  final int originalSize;
}

/// Validação e compressão no cliente (spec 2.1 a 2.8):
/// - PDF: segue sem alterar, até 10 MiB (o limite do bucket);
/// - imagem (JPEG, PNG, HEIC) até 25 MiB de entrada: orientação EXIF
///   aplicada, lado maior até 2000 px (nunca amplia), JPEG qualidade 80,
///   sem EXIF/GPS; HEIC e PNG saem sempre como JPEG.
class FilePreparer {
  FilePreparer({ImageCodec? codec}) : _codec = codec ?? platformImageCodec();

  final ImageCodec _codec;

  static const maxInputBytes = 25 * 1024 * 1024;
  static const maxPdfBytes = StorageUsage.defaultFileLimit;
  static const maxUploadBytes = StorageUsage.defaultFileLimit;
  static const maxSide = 2000;
  static const jpegQuality = 80;

  /// Extensões e tipos que o seletor deve oferecer. 004a: `.docx` é
  /// convertido em JPG no aparelho e `.doc` é aceite só para dizer porque
  /// não serve (2.16).
  static const pickerExtensions = [
    'pdf',
    'jpg',
    'jpeg',
    'png',
    'heic',
    'heif',
    'docx',
    'doc',
  ];

  Future<PreparedFile> prepare(PickedDocument doc) async {
    final byName = formatFromName(doc.name, doc.mimeType);
    final size = await doc.length();
    if (byName == DetectedFormat.pdf && size > maxPdfBytes) {
      throw const FileRejectedException(FileRejection.pdfTooLarge);
    }
    if (size > maxInputBytes) {
      throw const FileRejectedException(FileRejection.inputTooLarge);
    }
    final bytes = await doc.read();
    // Os bytes mandam: um ".heic" que já é JPEG segue como JPEG, e um GIF ou
    // WebP com extensão ".png" é recusado (o nome não vale sem assinatura).
    final format = formatFromBytes(bytes);
    switch (format) {
      case null:
        throw const FileRejectedException(FileRejection.unsupportedFormat);
      case DetectedFormat.pdf:
        if (bytes.length > maxPdfBytes) {
          throw const FileRejectedException(FileRejection.pdfTooLarge);
        }
        return PreparedFile(
          bytes: bytes,
          contentType: FileMime.pdf,
          extension: 'pdf',
          originalName: _withExtension(
            doc.name,
            'pdf',
            force: byName != DetectedFormat.pdf,
          ),
          originalSize: bytes.length,
        );
      case DetectedFormat.jpeg || DetectedFormat.png || DetectedFormat.heic:
        final Uint8List jpeg;
        try {
          jpeg = await _codec.toJpeg(
            bytes,
            mimeType: _mimeOf(format),
            maxSide: maxSide,
            quality: jpegQuality,
          );
        } on ImageDecodeException {
          throw const FileRejectedException(FileRejection.unreadableImage);
        }
        if (jpeg.length > maxUploadBytes) {
          throw const FileRejectedException(FileRejection.inputTooLarge);
        }
        return PreparedFile(
          bytes: jpeg,
          contentType: FileMime.jpeg,
          extension: 'jpg',
          originalName: _withExtension(
            doc.name,
            'jpg',
            force:
                format != DetectedFormat.jpeg || byName != DetectedFormat.jpeg,
          ),
          originalSize: bytes.length,
        );
    }
  }

  static String _mimeOf(DetectedFormat f) => switch (f) {
    DetectedFormat.pdf => FileMime.pdf,
    DetectedFormat.jpeg => FileMime.jpeg,
    DetectedFormat.png => FileMime.png,
    DetectedFormat.heic => 'image/heic',
  };

  /// Pelo nome (extensão) ou, sem ela, pelo tipo que o navegador indicou.
  static DetectedFormat? formatFromName(String name, String? mime) {
    final dot = name.lastIndexOf('.');
    final ext = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
    switch (ext) {
      case 'pdf':
        return DetectedFormat.pdf;
      case 'jpg' || 'jpeg' || 'jpe':
        return DetectedFormat.jpeg;
      case 'png':
        return DetectedFormat.png;
      case 'heic' || 'heif':
        return DetectedFormat.heic;
    }
    return switch (mime?.toLowerCase()) {
      FileMime.pdf => DetectedFormat.pdf,
      FileMime.jpeg || 'image/jpg' => DetectedFormat.jpeg,
      FileMime.png => DetectedFormat.png,
      'image/heic' || 'image/heif' => DetectedFormat.heic,
      _ => null,
    };
  }

  /// Pelos primeiros bytes (assinatura do formato).
  static DetectedFormat? formatFromBytes(Uint8List b) {
    bool at(int offset, List<int> sig) {
      if (b.length < offset + sig.length) return false;
      for (var i = 0; i < sig.length; i++) {
        if (b[offset + i] != sig[i]) return false;
      }
      return true;
    }

    if (at(0, const [0x25, 0x50, 0x44, 0x46, 0x2D])) return DetectedFormat.pdf;
    if (at(0, const [0xFF, 0xD8, 0xFF])) return DetectedFormat.jpeg;
    if (at(0, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return DetectedFormat.png;
    }
    // ISO BMFF: "ftyp" no byte 4 e a marca HEIF/HEIC a seguir.
    if (at(4, const [0x66, 0x74, 0x79, 0x70]) && b.length >= 12) {
      final brand = String.fromCharCodes(b.sublist(8, 12));
      const heif = {'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1'};
      if (heif.contains(brand)) return DetectedFormat.heic;
    }
    return null;
  }

  /// Troca a extensão quando o conteúdo mudou de formato ([force]) ou falta.
  static String _withExtension(String name, String ext, {required bool force}) {
    final trimmed = name.trim();
    final dot = trimmed.lastIndexOf('.');
    final base = dot <= 0 ? trimmed : trimmed.substring(0, dot);
    if (!force && dot > 0) return trimmed;
    return '${base.isEmpty ? 'documento' : base}.$ext';
  }
}
