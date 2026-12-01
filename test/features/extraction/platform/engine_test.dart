// Orquestração do motor com um backend falso: pré-filtros, bloqueios e
// avisos do cliente, passagens do OCR (MRZ a 180°), limites de tempo,
// cache, saúde, Word e libertação de memória. Dados sintéticos.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/extraction/platform/backend.dart';
import 'package:promediacao/features/extraction/platform/ocr_text.dart';
import 'package:promediacao/features/extraction/platform/quality.dart';

import 'fake_backend.dart';

List<String> _fixture(String name) => File(
  'test/fixtures/004/$name',
).readAsLinesSync().where((l) => l.trim().isNotEmpty).toList();

final _jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
final _pdf = Uint8List.fromList(utf8.encode('%PDF-1.7 sintético'));

ExtractionInput _img([String key = 'f1']) =>
    ExtractionInput(key: key, bytes: _jpeg, mimeType: 'image/jpeg');
ExtractionInput _pdfIn([String key = 'p1']) =>
    ExtractionInput(key: key, bytes: _pdf, mimeType: 'application/pdf');

final _now = DateTime(2026, 12, 1);

ExtractionEngine _engine(FakeBackend b, {ExtractionLimits? limits}) =>
    ExtractionEngine.withBackend(
      b,
      limits: limits ?? const ExtractionLimits(),
      thresholds: const QualityThresholds(),
      clock: () => _now,
    );

/// Verso do CC: só as 3 linhas da MRZ na passagem da MRZ; o resto na de texto.
FakeBackend _ccBackend(String fixture, {List<double> mrzAt = const [0]}) {
  final lines = _fixture(fixture);
  final mrz = lines.where((l) => l.contains('<')).toList();
  final text = lines.where((l) => !l.contains('<')).toList();
  return FakeBackend()
    ..onRecognize = (v, psm, wl) async {
      final upright = mrzAt.contains(normalize(v.angle));
      if (!upright) return ocrLines(['~~ ~~~', 'XX']);
      return ocrLines(wl.isEmpty ? [...text, ...mrz] : mrz);
    };
}

double normalize(double a) {
  var r = a % 360;
  if (r > 180) r -= 360;
  return r;
}

void main() {
  group('quickCheck (cliente, rápido)', () {
    test('imagem em branco bloqueia; desfocada e escura avisam', () async {
      final b = FakeBackend()
        ..metrics = (_) => const QualityMetrics(
          srcWidth: 1600,
          srcHeight: 1200,
          mean: 150,
          std: 5,
          lapP90: 0,
        );
      final c = await _engine(b).quickCheck(_img(), expected: DocFamily.cc);
      expect(c.block, CheckIssue.emBranco);
      expect(c.heavy, isNull, reason: 'em branco não vai ao OCR');
      expect(b.openImages, 0, reason: 'imagem libertada');

      b.metrics = (_) => const QualityMetrics(
        srcWidth: 1600,
        srcHeight: 1200,
        mean: 20,
        std: 30,
        lapP90: 40,
      );
      final w = await _engine(b).quickCheck(_img('f2'));
      expect(w.block, isNull);
      expect(w.warnings, [CheckIssue.desfocada, CheckIssue.escura]);
    });

    test('resolução mínima bloqueia', () async {
      final b = FakeBackend()
        ..metrics = (_) => const QualityMetrics(
          srcWidth: 480,
          srcHeight: 360,
          mean: 150,
          std: 50,
          lapP90: 900,
        );
      final c = await _engine(b).quickCheck(_img());
      expect(c.block, CheckIssue.resolucao);
    });

    test('foto boa no item do CC pede a verificação pesada', () async {
      final c = await _engine(
        FakeBackend(),
      ).quickCheck(_img(), expected: DocFamily.cc);
      expect(c.issues, isEmpty);
      expect(c.heavy, HeavyKind.ocrPhoto);
      final other = await _engine(
        FakeBackend(),
      ).quickCheck(_img(), expected: DocFamily.cartaConducao);
      expect(other.heavy, isNull, reason: 'OCR no cliente só no CC (2.13)');
    });

    test('sem suporte no navegador: não verificado, sem bloquear', () async {
      final c = await _engine(FakeBackend()..images = false).quickCheck(_img());
      expect(c.completed, isFalse);
      expect(c.issues, isEmpty);
    });

    test('Word: .doc recusado; .docx vai para a conversão', () async {
      final e = _engine(FakeBackend());
      final ole = Uint8List.fromList([
        0xD0,
        0xCF,
        0x11,
        0xE0,
        0xA1,
        0xB1,
        0x1A,
        0xE1,
        0,
      ]);
      final doc = await e.quickCheck(
        ExtractionInput(key: 'd', bytes: ole, mimeType: '', fileName: 'a.doc'),
      );
      expect(doc.block, CheckIssue.docAntigo);
      final docx = await e.quickCheck(
        ExtractionInput(
          key: 'x',
          bytes: Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0]),
          mimeType: '',
          fileName: 'a.docx',
        ),
      );
      expect(docx.heavy, HeavyKind.word);
    });

    test('PDF protegido e corrompido bloqueiam', () async {
      final b = FakeBackend()..pdfFailure = PdfOpenFailure.protected;
      expect(
        (await _engine(b).quickCheck(_pdfIn())).block,
        CheckIssue.protegido,
      );
      b.pdfFailure = PdfOpenFailure.invalid;
      expect(
        (await _engine(b).quickCheck(_pdfIn('p2'))).block,
        CheckIssue.corrompido,
      );
    });

    test('PDF de outro documento no item do CC bloqueia (2.9)', () async {
      final b = FakeBackend()..pdf = FakePdf([_fixture('caderneta_a.txt')]);
      final c = await _engine(b).quickCheck(_pdfIn(), expected: DocFamily.cc);
      expect(c.block, CheckIssue.outroDocumento);
      expect(c.recognized, DocFamily.cadernetaPredial);
      expect(b.openPdfs, 0, reason: 'PDF fechado');
      // o mesmo PDF no item certo passa
      final ok = await _engine(
        b,
      ).quickCheck(_pdfIn('p2'), expected: DocFamily.cadernetaPredial);
      expect(ok.issues, isEmpty);
    });

    test('PDF com texto do CC fora de validade bloqueia', () async {
      final b = FakeBackend()
        ..pdf = FakePdf([_fixture('cc_verso_expirado.txt')]);
      final c = await _engine(b).quickCheck(_pdfIn(), expected: DocFamily.cc);
      expect(c.block, CheckIssue.ccForaValidade);
      expect(c.reading?.ccEvidence?.mrzValid, isTrue);
    });

    test(
      'PDF digitalizado: em branco bloqueia; com conteúdo só avisa',
      () async {
        final b = FakeBackend()
          ..pdf = FakePdf([[], []])
          ..renderMetrics = const QualityMetrics(
            srcWidth: 1000,
            srcHeight: 1414,
            mean: 250,
            std: 2,
            lapP90: 0,
          );
        final blank = await _engine(b).quickCheck(_pdfIn());
        expect(blank.block, CheckIssue.emBranco);
        expect(b.calls.where((c) => c.startsWith('render')), hasLength(2));

        b.renderMetrics = const QualityMetrics(
          srcWidth: 1000,
          srcHeight: 1414,
          mean: 240,
          std: 30,
          lapP90: 60, // página quase branca: Laplaciano baixo, não é desfoque
        );
        final scan = await _engine(
          b,
        ).quickCheck(_pdfIn('p2'), expected: DocFamily.cc);
        expect(scan.issues, [CheckIssue.pdfDigitalizado]);
        expect(scan.heavy, HeavyKind.scannedPdf);
      },
    );
  });

  group('deepCheck (cliente, OCR do CC)', () {
    test(
      'MRZ validada e fora de prazo bloqueia; faixa de baixo primeiro',
      () async {
        final b = _ccBackend('cc_verso_expirado.txt');
        final c = await _engine(b).deepCheck(_img(), expected: DocFamily.cc);
        expect(c.block, CheckIssue.ccForaValidade);
        expect(c.completed, isTrue);
        expect(c.sidesReliable, isTrue);
        expect(b.calls, contains('ocr:0:6:mrz'));
        expect(b.calls.last, 'ocr:0:3:all', reason: 'texto depois da MRZ');
        expect(b.openImages, 0);
      },
    );

    test('foto ao contrário: a MRZ valida a 180° (endireitar, 4.20)', () async {
      final b = _ccBackend('cc_verso_a.txt', mrzAt: [180]);
      final c = await _engine(b).deepCheck(_img(), expected: DocFamily.cc);
      expect(c.issues, isEmpty);
      expect(c.reading?.ccEvidence?.mrzValid, isTrue);
      expect(b.calls, [
        'openImage',
        'ocr:0:6:mrz',
        'ocr:180:6:mrz',
        'ocr:180:3:all',
      ]);
      expect(c.reading!.valueOf('tomador.nif'), '123456789');
    });

    test('nada de CC na imagem: só avisa tipo incerto', () async {
      final b = FakeBackend()
        ..onRecognize = (_, _, _) async =>
            ocrLines(['RECIBO N.º 12', 'Total 12,00 €']);
      final c = await _engine(b).deepCheck(_img(), expected: DocFamily.cc);
      expect(c.block, isNull);
      expect(c.warnings, [CheckIssue.tipoIncerto]);
    });

    test('imagem escura não vai ao OCR', () async {
      final b = FakeBackend()
        ..metrics = (_) => const QualityMetrics(
          srcWidth: 1600,
          srcHeight: 1200,
          mean: 10,
          std: 20,
          lapP90: 500,
        );
      final c = await _engine(b).deepCheck(_img(), expected: DocFamily.cc);
      expect(c.issues, isEmpty);
      expect(b.calls.where((x) => x.startsWith('ocr')), isEmpty);
    });

    test(
      'limite de tempo: termina o worker e segue sem aviso (2.14)',
      () async {
        final never = Completer<List<OcrLine>>();
        final b = FakeBackend()..onRecognize = (_, _, _) => never.future;
        final e = _engine(
          b,
          limits: const ExtractionLimits(
            clientCheck: Duration(milliseconds: 80),
          ),
        );
        final c = await e.deepCheck(_img(), expected: DocFamily.cc);
        expect(c.completed, isFalse);
        expect(c.issues, isEmpty);
        expect(b.terminated, 1);
        expect(b.openImages, 0);
      },
    );

    test('só a passagem da MRZ se não restar tempo para o texto', () async {
      final b = _ccBackend('cc_verso_a.txt');
      final e = _engine(
        b,
        limits: const ExtractionLimits(clientTextPassMin: Duration(days: 1)),
      );
      final c = await e.deepCheck(_img(), expected: DocFamily.cc);
      expect(c.reading?.ccEvidence?.mrzValid, isTrue);
      expect(c.sidesReliable, isFalse);
      expect(b.calls.where((x) => x.contains(':3:')), isEmpty);
    });
  });

  group('read (mediador)', () {
    test('saúde nunca é lida (4.23)', () async {
      final b = FakeBackend();
      final r = await _engine(
        b,
      ).read(_img(), options: const ReadOptions(healthItem: true));
      expect(r.result.status, ReadingStatus.saude);
      expect(b.calls, isEmpty);
    });

    test('PDF com texto: campos com caixa; cache e "Ler de novo"', () async {
      final b = FakeBackend()..pdf = FakePdf([_fixture('caderneta_a.txt')]);
      final e = _engine(b);
      final r = await e.read(_pdfIn());
      expect(r.result.docType, 'caderneta_predial');
      expect(r.result.status, ReadingStatus.lido);
      expect(r.result.method, ReadMethod.pdfText);
      expect(r.result.fields, isNotEmpty);
      expect(r.result.fields.every((f) => f.box != null), isTrue);
      expect(r.fromCache, isFalse);

      final again = await e.read(_pdfIn());
      expect(again.fromCache, isTrue);
      expect(b.calls.where((c) => c == 'openPdf'), hasLength(1));

      final fresh = await e.read(
        _pdfIn(),
        options: const ReadOptions(refresh: true),
      );
      expect(fresh.fromCache, isFalse);
      expect(b.calls.where((c) => c == 'openPdf'), hasLength(2));
    });

    test('PDF protegido: não foi possível ler', () async {
      final b = FakeBackend()..pdfFailure = PdfOpenFailure.protected;
      final r = await _engine(b).read(_pdfIn());
      expect(r.result.status, ReadingStatus.ilegivel);
      expect(r.result.warnings, ['protegido']);
    });

    test(
      'foto do CC: texto, MRZ e caixas no referencial do original',
      () async {
        final b = _ccBackend('cc_verso_a.txt');
        final r = await _engine(b).read(_img());
        expect(r.result.method, ReadMethod.ocrMrz);
        expect(r.result.valueOf('tomador.nif'), '123456789');
        expect(r.result.ccEvidence?.mrzValid, isTrue);
        final box = r.result.field('tomador.nif')!.box!;
        expect(box.x, inInclusiveRange(0, 1));
        expect(box.y, inInclusiveRange(0, 1));
        expect(r.uprightAngles, {1: 0});
        // texto primeiro (tipo), depois a MRZ; o texto a 0° é reaproveitado
        expect(b.calls.where((c) => c.startsWith('ocr')), [
          'ocr:0:3:all',
          'ocr:0:6:mrz',
        ]);
      },
    );

    test('foto ilegível (em branco) não chega ao OCR', () async {
      final b = FakeBackend()
        ..metrics = (_) => const QualityMetrics(
          srcWidth: 1600,
          srcHeight: 1200,
          mean: 255,
          std: 1,
          lapP90: 0,
        );
      final r = await _engine(b).read(_img());
      expect(r.result.status, ReadingStatus.ilegivel);
      expect(b.calls.where((c) => c.startsWith('ocr')), isEmpty);
    });

    test(
      'DUA em foto: repete a segmentação; leitura em conflito fica vazia',
      () async {
        final lines = _fixture('dua_foto_a.txt');
        final b = FakeBackend()
          ..onRecognize = (v, psm, wl) async => ocrLines(switch (psm) {
            // 1.ª passagem sem a data; a 2.ª lê outra marca (conflito)
            3 => lines.where((l) => l != '01/04/2020').toList(),
            4 => [for (final l in lines) l == 'PEUGEOT' ? 'RENAULT' : l],
            _ => lines,
          });
        final r = await _engine(
          b,
        ).read(_img(), options: const ReadOptions(hint: DocFamily.dua));
        expect(r.result.docType, 'dua');
        expect(r.result.method, ReadMethod.ocrPhoto);
        expect(r.result.valueOf('veiculo.matricula'), '78-12-ZZ');
        expect(r.result.valueOf('veiculo.data_matricula'), '01/04/2020');
        expect(r.result.field('veiculo.marca_modelo'), isNull);
        expect(b.calls.where((c) => c.startsWith('ocr')), [
          'ocr:0:3:all',
          'ocr:0:4:all',
          'ocr:0:6:all',
        ]);
        expect(
          r.result.warnings,
          contains('leitura_incerta:veiculo.marca_modelo'),
        );
      },
    );

    test('limite de tempo no mediador: falhou, sem guardar na cache', () async {
      final never = Completer<List<OcrLine>>();
      final b = FakeBackend()..onRecognize = (_, _, _) => never.future;
      final e = _engine(
        b,
        limits: const ExtractionLimits(
          mediatorRead: Duration(milliseconds: 60),
        ),
      );
      final r = await e.read(_img());
      expect(r.result.status, ReadingStatus.falhou);
      expect(r.result.warnings, ['tempo_esgotado']);
      expect(b.terminated, 1);
      b.onRecognize = (_, _, _) async => const [];
      final again = await e.read(_img());
      expect(again.fromCache, isFalse);
    });
  });

  group('Word e memória', () {
    Uint8List docx(Map<String, List<int>> media) {
      final a = Archive()
        ..addFile(
          ArchiveFile.bytes('word/document.xml', utf8.encode('<w:p/>')),
        );
      media.forEach((n, d) => a.addFile(ArchiveFile.bytes(n, d)));
      return Uint8List.fromList(ZipEncoder().encode(a));
    }

    ExtractionInput word(Uint8List b) =>
        ExtractionInput(key: 'w', bytes: b, mimeType: '', fileName: 'cc.docx');

    test('.docx com imagens: cada uma em JPEG', () async {
      final b = FakeBackend();
      final w = await _engine(b).convertWord(
        word(
          docx({
            'word/media/image1.png': [0x89, 0x50, 0x4E, 0x47],
            'word/media/image2.jpg': [0xFF, 0xD8, 0xFF, 1],
            'word/media/image3.wmf': [1],
          }),
        ),
      );
      expect(w.block, isNull);
      expect(w.images, hasLength(2));
      expect(w.skipped, 1);
      expect(b.calls, ['toJpeg:image/png', 'toJpeg:image/jpeg']);
    });

    test('.docx sem imagens e .doc antigo', () async {
      final e = _engine(FakeBackend());
      expect(
        (await e.convertWord(word(docx({})))).block,
        CheckIssue.docxSemImagens,
      );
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
      final old = await e.convertWord(
        ExtractionInput(key: 'o', bytes: ole, mimeType: '', fileName: 'a.doc'),
      );
      expect(old.block, CheckIssue.docAntigo);
    });

    test('dispose liberta o backend e esquece a cache', () async {
      final b = FakeBackend()..pdf = FakePdf([_fixture('caderneta_a.txt')]);
      final e = _engine(b);
      await e.read(_pdfIn());
      await e.releaseOcr();
      expect(b.terminated, 1);
      await e.dispose();
      expect(b.disposed, 1);
      final after = await e.read(_pdfIn());
      expect(after.result.status, ReadingStatus.falhou);
    });

    test('renderPdfPage devolve JPEG e fecha o PDF', () async {
      final b = FakeBackend()
        ..pdf = FakePdf([
          ['a'],
          ['b'],
        ]);
      final p = await _engine(b).renderPdfPage(_pdfIn(), 2, width: 800);
      expect(p?.pages, 2);
      expect(p?.width, 800);
      expect(await _engine(b).renderPdfPage(_pdfIn(), 3), isNull);
      expect(b.openPdfs, 0);
    });
  });
}
