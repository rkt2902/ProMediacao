// Testes das partes puras da plataforma do motor (tarefa 2b): tipo de
// ficheiro, limiares de qualidade, geometria das vistas, adaptação do OCR e
// do pdf.js aos tipos da 2a, junção das passagens e fila.

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/extraction/platform/geometry.dart';
import 'package:promediacao/features/extraction/platform/ocr_text.dart';
import 'package:promediacao/features/extraction/platform/quality.dart';

Uint8List _b(List<int> head) => Uint8List.fromList([...head, 0, 0, 0, 0, 0]);

QualityMetrics _m({
  int w = 1600,
  int h = 1200,
  double mean = 150,
  double std = 50,
  double lap = 2000,
}) => QualityMetrics(
  srcWidth: w,
  srcHeight: h,
  mean: mean,
  std: std,
  lapP90: lap,
);

void main() {
  group('detectFileKind', () {
    test('pelos primeiros bytes, não pelo nome', () {
      expect(detectFileKind(_b([0x25, 0x50, 0x44, 0x46])), FileKind.pdf);
      expect(detectFileKind(_b([0xFF, 0xD8, 0xFF])), FileKind.image);
      expect(detectFileKind(_b([0x89, 0x50, 0x4E, 0x47])), FileKind.image);
      expect(
        detectFileKind(_b([0xFF, 0xD8, 0xFF]), fileName: 'x.pdf'),
        FileKind.image,
      );
    });

    test('Word: .docx é zip; .doc e .docx protegido são OLE', () {
      final zip = _b([0x50, 0x4B, 0x03, 0x04]);
      final ole = _b([0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1]);
      expect(detectFileKind(zip, fileName: 'a.docx'), FileKind.word);
      expect(detectFileKind(zip, fileName: 'a.zip'), FileKind.other);
      expect(detectFileKind(ole, fileName: 'a.doc'), FileKind.legacyWord);
      expect(detectFileKind(ole, fileName: 'a.docx'), FileKind.word);
      expect(
        detectFileKind(_b([1, 2, 3]), mimeType: 'application/msword'),
        FileKind.legacyWord,
      );
    });
  });

  group('judgeQuality (limiares do spike)', () {
    test('imagens legíveis do spike não dão nada', () {
      // mínimos legíveis medidos: desvio 25, média 94,5, Laplaciano 269, 800x600
      final v = judgeQuality(_m(w: 800, h: 600, mean: 94.5, std: 25, lap: 269));
      expect(v.blank || v.lowResolution || v.blurry || v.dark, isFalse);
      expect(v.skipOcr, isFalse);
    });

    test('em branco, resolução, desfoque e escura', () {
      expect(judgeQuality(_m(std: 8)).blank, isTrue);
      expect(judgeQuality(_m(w: 480, h: 360)).lowResolution, isTrue);
      expect(judgeQuality(_m(w: 1000, h: 400)).lowResolution, isTrue);
      expect(judgeQuality(_m(lap: 20)).blurry, isTrue);
      expect(judgeQuality(_m(mean: 7.6)).dark, isTrue);
    });

    test('em branco não acumula desfoque nem escura', () {
      final v = judgeQuality(_m(std: 3, lap: 1, mean: 120));
      expect(v.blank, isTrue);
      expect(v.blurry, isFalse);
      expect(v.dark, isFalse);
      expect(v.skipOcr, isTrue);
    });

    test('páginas renderizadas não contam a resolução', () {
      final v = judgeQuality(_m(w: 300, h: 300), checkResolution: false);
      expect(v.lowResolution, isFalse);
    });
  });

  group('ViewGeometry', () {
    // Transformação direta, como em web/extraction/imaging.js (`view`).
    (double, double) forward(ViewGeometry g, double px, double py) {
      final a = g.angle * math.pi / 180;
      final c = math.cos(a), s = math.sin(a);
      final x = (px - g.srcWidth / 2) * g.scale;
      final y = (py - g.srcHeight / 2) * g.scale;
      return (
        g.outWidth / 2 + c * x - s * y,
        g.outHeight / 2 + s * x + c * y - g.top,
      );
    }

    ViewGeometry geo(double angle, {double scale = 1, double top = 0}) {
      const w = 1600, h = 1000;
      final a = angle * math.pi / 180;
      final c = math.cos(a).abs(), s = math.sin(a).abs();
      final ow = ((w * c + h * s) * scale).round();
      final oh = ((w * s + h * c) * scale).round();
      final t = (oh * top).round();
      return ViewGeometry(
        srcWidth: w,
        srcHeight: h,
        angle: angle,
        scale: scale,
        outWidth: ow,
        outHeight: oh,
        top: t,
        height: oh - t,
      );
    }

    for (final angle in [0.0, 90.0, 180.0, -90.0, 7.5, -12.0]) {
      test('caixa volta ao original a $angle°, escala e faixa', () {
        final g = geo(angle, scale: 0.8, top: angle.abs() < 45 ? 0.45 : 0);
        // retângulo no original (px)
        const x0 = 400.0, y0 = 700.0, x1 = 900.0, y1 = 760.0;
        final corners = [
          forward(g, x0, y0),
          forward(g, x1, y0),
          forward(g, x0, y1),
          forward(g, x1, y1),
        ];
        final vx0 = corners.map((p) => p.$1).reduce(math.min);
        final vx1 = corners.map((p) => p.$1).reduce(math.max);
        final vy0 = corners.map((p) => p.$2).reduce(math.min);
        final vy1 = corners.map((p) => p.$2).reduce(math.max);
        final back = g.toSource(g.toUpright(vx0, vy0, vx1, vy1));
        // contém o retângulo original (caixa envolvente, com folga da inclinação)
        expect(back.x, lessThanOrEqualTo(x0 / 1600 + 0.002));
        expect(back.y, lessThanOrEqualTo(y0 / 1000 + 0.002));
        expect(back.right, greaterThanOrEqualTo(x1 / 1600 - 0.002));
        expect(back.bottom, greaterThanOrEqualTo(y1 / 1000 - 0.002));
        if (angle % 90 == 0) {
          expect(back.x, closeTo(x0 / 1600, 0.003));
          expect(back.y, closeTo(y0 / 1000, 0.003));
          expect(back.w, closeTo((x1 - x0) / 1600, 0.003));
          expect(back.h, closeTo((y1 - y0) / 1000, 0.003));
        }
      });
    }

    test('ângulo para endireitar e normalização', () {
      expect(uprightAngle(rot90: false, skew: 0.2), 0);
      expect(uprightAngle(rot90: false, skew: 5), -5);
      expect(uprightAngle(rot90: true, skew: -3), 93);
      expect(normalizeAngle(185), -175);
      expect(normalizeAngle(-180), 180);
      expect(normalizeAngle(90), 90);
    });
  });

  group('adaptação aos tipos da 2a', () {
    test('OCR: linhas e caixas em fração da vista direita', () {
      const g = ViewGeometry(
        srcWidth: 1000,
        srcHeight: 500,
        angle: 0,
        scale: 1,
        outWidth: 1000,
        outHeight: 500,
        top: 250,
        height: 250,
      );
      final lines = ocrToTextLines([
        const OcrLine([OcrWord('I<PRT', 100, 0, 300, 50)]),
        const OcrLine([]),
      ], g);
      expect(lines, hasLength(1));
      final b = lines.single.items.single.box!;
      expect(b.x, closeTo(0.1, 1e-9));
      expect(b.y, closeTo(0.5, 1e-9));
      expect(b.w, closeTo(0.2, 1e-9));
      expect(b.h, closeTo(0.1, 1e-9));
    });

    test('pdf.js: itens agrupados em linhas pela posição', () {
      final p = pdfItemsToPage(
        2,
        ['Ano de construção', '1998', 'Área'],
        [0.1, 0.2, 0.3, 0.02, 0.5, 0.2, 0.1, 0.02, 0.1, 0.3, 0.1, 0.02],
      );
      expect(p.number, 2);
      expect(p.lines.map((l) => l.text), ['Ano de construção 1998', 'Área']);
    });

    test('linhas com ar de MRZ', () {
      expect(hasMrzHint(['NOME', 'I<PRT1234567819ZZ4<<<<<<<<<<<<']), isTrue);
      expect(hasMrzHint(['Prémio total 412,37 €']), isFalse);
    });

    test('mapResultBoxes reescreve campos e coberturas', () {
      final r = ReadingResult(
        docType: 'cc',
        status: ReadingStatus.lido,
        fields: const [
          ExtractedField(
            key: 'tomador.nif',
            value: '123456789',
            method: ReadMethod.ocrMrz,
            box: BoxRect(0.1, 0.1, 0.1, 0.1),
          ),
        ],
        coverages: const [ExtractedCoverage(readLabel: 'Incêndio', page: 2)],
      );
      final m = mapResultBoxes(r, (page, b) => BoxRect(b.x + page, 0, 0, 0));
      expect(m.fields.single.box!.x, closeTo(1.1, 1e-9));
      expect(m.fields.single.value, '123456789');
      expect(m.coverages.single.box, isNull);
    });
  });

  group('mergeOcrPasses (carta e DUA em foto)', () {
    ExtractedField f(String k, String v, {bool valid = true}) => ExtractedField(
      key: k,
      value: v,
      method: ReadMethod.ocrPhoto,
      valid: valid,
    );
    ReadingResult r(String type, List<ExtractedField> fs) =>
        ReadingResult(docType: type, status: ReadingStatus.lido, fields: fs);

    test('valores iguais ficam; diferentes ficam vazios com aviso', () {
      final m = mergeOcrPasses([
        r('dua', [
          f('veiculo.matricula', '12-AB-34'),
          f('veiculo.marca_modelo', 'TOYOTA'),
        ]),
        r('dua', [
          f('veiculo.matricula', '12-AB-34'),
          f('veiculo.marca_modelo', 'TOYOTO'),
        ]),
      ]);
      expect(m.valueOf('veiculo.matricula'), '12-AB-34');
      expect(m.field('veiculo.marca_modelo'), isNull);
      expect(m.warnings, contains('leitura_incerta:veiculo.marca_modelo'));
      expect(m.method, ReadMethod.ocrPhoto);
    });

    test('um valor válido não é anulado por uma leitura inválida', () {
      final m = mergeOcrPasses([
        r('dua', [f('veiculo.matricula', '78-12-2ZZ', valid: false)]),
        r('dua', [f('veiculo.matricula', '78-12-ZZ')]),
      ]);
      expect(m.valueOf('veiculo.matricula'), '78-12-ZZ');
    });

    test('a carta com os dois lados ganha o tipo', () {
      final m = mergeOcrPasses([
        r('carta_frente', [f('carta.validade', '03/02/2036')]),
        r('carta', [f('carta.data_categoria_b', '12/06/1999')]),
      ]);
      expect(m.docType, 'carta');
      expect(m.fields, hasLength(2));
    });

    test('nenhuma passagem com campos', () {
      final m = mergeOcrPasses([ReadingResult.empty('desconhecido')]);
      expect(m.status, ReadingStatus.semLeitura);
    });
  });

  group('ExtractionQueue', () {
    test('no máximo 2 em simultâneo, a mais demorada primeiro', () {
      fakeAsync((fa) {
        final q = ExtractionQueue();
        final order = <String>[];
        var running = 0, peak = 0;
        Future<String> job(String n) async {
          running++;
          peak = math.max(peak, running);
          order.add(n);
          await Future<void>.delayed(const Duration(seconds: 1));
          running--;
          return n;
        }

        final results = <String>[];
        // as duas primeiras arrancam logo; as outras esperam por custo
        for (final (n, c) in [
          ('a', 1),
          ('b', 1),
          ('pdf', 1000),
          ('ocr', 4000000),
          ('docx', 2000000),
        ]) {
          q.add(() => job(n), cost: c).then(results.add);
        }
        fa.elapse(const Duration(seconds: 10));
        expect(peak, 2);
        expect(order, ['a', 'b', 'ocr', 'docx', 'pdf']);
        expect(results, hasLength(5));
        expect(
          estimateCost(HeavyKind.ocrPhoto, 10) >
              estimateCost(HeavyKind.scannedPdf, 1 << 30),
          isTrue,
        );
      });
    });

    test('cancelar as pendentes', () {
      fakeAsync((fa) {
        final q = ExtractionQueue(maxConcurrent: 1);
        final errors = <Object>[];
        q.add(() => Future<void>.delayed(const Duration(seconds: 1)), cost: 1);
        q.add(() async => 1, cost: 1).then((_) {}, onError: errors.add);
        q.cancelPending();
        fa.elapse(const Duration(seconds: 2));
        expect(errors.single, isA<ExtractionCancelled>());
        expect(q.pending, 0);
      });
    });
  });
}
