// Tarefa 2 da 003: validação e compressão no cliente (spec 2.1 a 2.8).
// O codec em Dart é testado com imagens sintéticas do tamanho de uma foto
// de 12 MP; as 5 amostras reais (CC, carta, caderneta, fatura, apólice) e o
// HEIC num iPhone ficam para o qa (tarefa 5).
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/data/image_codec.dart';
import 'package:promediacao/features/requests/data/image_codec_dart.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import 'fake_responses_repository.dart';

/// "Documento" fotografado: fundo claro com linhas de "texto" e ruído leve,
/// para a compressão se parecer com a de uma foto real.
img.Image _document(int w, int h) {
  final image = img.Image(width: w, height: h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final line = (y ~/ 40).isEven && (x ~/ 7) % 5 != 0 && y % 40 < 14;
      final noise = (x * 31 + y * 17) % 9;
      final v = line ? 40 + noise : 225 + noise;
      image.setPixelRgb(x, y, v, v - 3, v - 8);
    }
  }
  return image;
}

bool _hasExifMarker(Uint8List b) {
  for (var i = 0; i + 6 < b.length; i++) {
    if (b[i] == 0x45 &&
        b[i + 1] == 0x78 &&
        b[i + 2] == 0x69 &&
        b[i + 3] == 0x66 &&
        b[i + 4] == 0 &&
        b[i + 5] == 0) {
      return true;
    }
  }
  return false;
}

void main() {
  group('formato', () {
    test('pelos bytes, mesmo com extensão errada', () {
      expect(FilePreparer.formatFromBytes(pdfBytes()), DetectedFormat.pdf);
      expect(FilePreparer.formatFromBytes(jpegBytes()), DetectedFormat.jpeg);
      expect(FilePreparer.formatFromBytes(heicBytes()), DetectedFormat.heic);
      final png = img.encodePng(img.Image(width: 2, height: 2));
      expect(FilePreparer.formatFromBytes(png), DetectedFormat.png);
      expect(
        FilePreparer.formatFromBytes(Uint8List.fromList([1, 2, 3])),
        isNull,
      );
    });

    test('pelo nome ou pelo tipo do navegador', () {
      expect(FilePreparer.formatFromName('A.PDF', null), DetectedFormat.pdf);
      expect(FilePreparer.formatFromName('x.HEIC', null), DetectedFormat.heic);
      expect(FilePreparer.formatFromName('x', 'image/png'), DetectedFormat.png);
      expect(FilePreparer.formatFromName('x.docx', null), isNull);
    });
  });

  group('recusas antes do upload', () {
    final preparer = FilePreparer(codec: FakeImageCodec());

    Future<FileRejection?> reason(PickedDocument d) async {
      try {
        await preparer.prepare(d);
        return null;
      } on FileRejectedException catch (e) {
        return e.reason;
      }
    }

    test('2.1 formato não suportado', () async {
      expect(
        await reason(
          PickedDocument.bytes('nota.docx', Uint8List.fromList([0x50, 0x4B])),
        ),
        FileRejection.unsupportedFormat,
      );
    });

    test('2.8 PDF acima de 10 MB (sem ler os bytes)', () async {
      var read = false;
      final d = PickedDocument(
        name: 'apolice.pdf',
        length: () async => FilePreparer.maxPdfBytes + 1,
        read: () async {
          read = true;
          return pdfBytes();
        },
      );
      expect(await reason(d), FileRejection.pdfTooLarge);
      expect(read, isFalse);
    });

    test('2.6 imagem acima de 25 MB (sem ler os bytes)', () async {
      final d = PickedDocument(
        name: 'IMG_1.jpg',
        length: () async => FilePreparer.maxInputBytes + 1,
        read: () async => throw StateError('não devia ler'),
      );
      expect(await reason(d), FileRejection.inputTooLarge);
    });

    test('2.7 HEIC que não se consegue ler', () async {
      final codec = FakeImageCodec()..fail = true;
      final p = FilePreparer(codec: codec);
      await expectLater(
        p.prepare(PickedDocument.bytes('IMG_2042.HEIC', heicBytes())),
        throwsA(
          isA<FileRejectedException>().having(
            (e) => e.reason,
            'reason',
            FileRejection.unreadableImage,
          ),
        ),
      );
    });

    test('codec em Dart não lê HEIC: recusa com a mensagem de 2.7', () async {
      final p = FilePreparer(codec: const DartImageCodec());
      await expectLater(
        p.prepare(PickedDocument.bytes('IMG.HEIC', heicBytes())),
        throwsA(
          isA<FileRejectedException>().having(
            (e) => e.reason,
            'reason',
            FileRejection.unreadableImage,
          ),
        ),
      );
    });
  });

  group('saída', () {
    test('PDF segue sem alterar', () async {
      final bytes = pdfBytes(500);
      final out = await FilePreparer(
        codec: FakeImageCodec(),
      ).prepare(PickedDocument.bytes('Apólice 2025.pdf', bytes));
      expect(out.bytes, same(bytes));
      expect(out.contentType, FileMime.pdf);
      expect(out.extension, 'pdf');
      expect(out.originalName, 'Apólice 2025.pdf');
    });

    test('HEIC e PNG saem como JPEG com nome .jpg', () async {
      final p = FilePreparer(codec: FakeImageCodec());
      final heic = await p.prepare(
        PickedDocument.bytes('IMG_2042.HEIC', heicBytes()),
      );
      expect(heic.contentType, FileMime.jpeg);
      expect(heic.extension, 'jpg');
      expect(heic.originalName, 'IMG_2042.jpg');
      final png = await p.prepare(
        PickedDocument.bytes(
          'scan.png',
          img.encodePng(img.Image(width: 2, height: 2)),
        ),
      );
      expect(png.originalName, 'scan.jpg');
      final jpg = await p.prepare(PickedDocument.bytes('CC.jpeg', jpegBytes()));
      expect(jpg.originalName, 'CC.jpeg');
    });
  });

  group('codec em Dart (2.3 a 2.5)', () {
    test(
      'foto de 12 MP: orientação aplicada, 2000 px, ≤ 2 MB, sem EXIF/GPS',
      () {
        final photo = _document(4032, 3024);
        photo.exif.imageIfd.orientation = 6; // rodada 90° (telemóvel ao alto)
        photo.exif.gpsIfd.setGpsLocation(latitude: 41.1496, longitude: -8.6109);
        final input = img.encodeJpg(photo, quality: 95);
        expect(_hasExifMarker(input), isTrue);
        expect(img.decodeJpg(input)!.exif.gpsIfd.gpsLatitude, isNotNull);

        final out = encodeJpegForUpload((input, 2000, 80))!;
        final decoded = img.decodeJpg(out)!;
        // Orientação 6 aplicada: o retrato fica ao alto.
        expect(decoded.width, 1500);
        expect(decoded.height, 2000);
        // Lado maior ≥ 1600 quando o original o tinha (2.5).
        expect(decoded.height, greaterThanOrEqualTo(1600));
        expect(out.length, lessThanOrEqualTo(2 * 1024 * 1024));
        expect(_hasExifMarker(out), isFalse);
        expect(decoded.exif.isEmpty, isTrue);
        expect(decoded.exif.gpsIfd.gpsLatitude, isNull);
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );

    test('imagem pequena não é ampliada; PNG transparente fica em branco', () {
      final small = img.Image(width: 300, height: 200, numChannels: 4)
        ..clear(img.ColorRgba8(0, 0, 0, 0));
      final out = encodeJpegForUpload((img.encodePng(small), 2000, 80))!;
      final decoded = img.decodeJpg(out)!;
      expect(decoded.width, 300);
      expect(decoded.height, 200);
      final p = decoded.getPixel(10, 10);
      expect(p.r, greaterThan(240));
      expect(p.g, greaterThan(240));
      expect(p.b, greaterThan(240));
    });

    test('bytes estragados: sem imagem', () {
      expect(encodeJpegForUpload((jpegBytes(), 2000, 80)), isNull);
    });

    test('proporção ao reduzir', () {
      expect(fitWithin(4032, 3024, 2000), (width: 2000, height: 1500));
      expect(fitWithin(3024, 4032, 2000), (width: 1500, height: 2000));
      expect(fitWithin(1200, 900, 2000), (width: 1200, height: 900));
      expect(fitWithin(8000, 10, 2000), (width: 2000, height: 3));
    });
  });
}
