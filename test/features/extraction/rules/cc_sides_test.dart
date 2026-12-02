// Lado do CC em falta pelos campos esperados (2.10). Meta: 0 falsos positivos
// nos bons; verdadeiros positivos nos que faltam um lado.

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

import 'fixture_support.dart';

ReadingResult _read(String text, {bool ocr = true}) => readDocument(
  DocText.fromPlainText(
    text,
    source: ocr ? TextSource.ocr : TextSource.pdfText,
  ),
  now: testNow,
);

CcSideVerdict _check(List<String> texts, {bool ocr = true}) =>
    checkCcSides([for (final t in texts) _read(t, ocr: ocr)]);

String _rawFile(String f) {
  // O texto original do ficheiro (com colunas por 2+ espaços).
  final r = loadFixtures().firstWhere((x) => x.file == f);
  return r.doc.pages
      .map(
        (p) => p.lines
            .map((l) => l.items.map((i) => i.text).join('  '))
            .join('\n'),
      )
      .join('\f');
}

void main() {
  final people = ['a', 'b', 'c'];

  group('bons: 0 falsos positivos', () {
    for (final p in people) {
      test('dois ficheiros (frente + verso) $p', () {
        final v = _check([
          _rawFile('cc_frente_$p.txt'),
          _rawFile('cc_verso_$p.txt'),
        ]);
        expect(v.issue, CcSideIssue.none);
        expect(v.versoPresent && v.frontPresent, isTrue);
      });
      test('uma só imagem com os dois lados $p', () {
        expect(_check([_rawFile('cc_ambos_$p.txt')]).issue, CcSideIssue.none);
      });
      test('verso com MRZ ruidosa mas NIF lido $p', () {
        final verso = _rawFile('cc_verso_$p.txt').replaceAll('<', ' ');
        expect(
          _check([_rawFile('cc_frente_$p.txt'), verso]).issue,
          CcSideIssue.none,
        );
      });
    }

    test('PDF digital (autenticação.gov)', () {
      final r = readDocument(fixture('cc_pdf_digital.txt').doc, now: testNow);
      expect(checkCcSides([r]).issue, CcSideIssue.none);
    });

    test(
      'qualquer linha em falta num lado bom não dá aviso (todas as variantes)',
      () {
        var n = 0;
        for (final p in people) {
          final front = _rawFile('cc_frente_$p.txt').split('\n');
          final verso = _rawFile('cc_verso_$p.txt').split('\n');
          // Frente: tirar uma linha de cada vez (o OCR perde linhas).
          for (var i = 0; i < front.length; i++) {
            final f = [...front]..removeAt(i);
            final v = _check([f.join('\n'), verso.join('\n')]);
            expect(
              v.issue,
              CcSideIssue.none,
              reason: 'frente $p sem linha $i (${front[i]})',
            );
            n++;
          }
          // Verso: tirar uma linha de cada vez (mantém MRZ ou NIF).
          for (var i = 0; i < verso.length; i++) {
            final s = [...verso]..removeAt(i);
            final v = _check([front.join('\n'), s.join('\n')]);
            expect(
              v.issue,
              CcSideIssue.none,
              reason: 'verso $p sem linha $i (${verso[i]})',
            );
            n++;
          }
        }
        expect(n, greaterThan(50));
      },
    );

    test('ordem dos ficheiros não importa', () {
      expect(
        _check([_rawFile('cc_verso_a.txt'), _rawFile('cc_frente_a.txt')]).issue,
        CcSideIssue.none,
      );
    });
  });

  group('maus: o lado que falta é detetado', () {
    for (final p in people) {
      test('só a frente $p: falta o verso', () {
        final v = _check([_rawFile('cc_frente_$p.txt')]);
        expect(v.issue, CcSideIssue.missingVerso);
        expect(v.checkKind, 'cc_falta_verso');
        expect(v.isImportantFlag, isTrue);
      });
      test('só o verso $p: falta a frente', () {
        final v = _check([_rawFile('cc_verso_$p.txt')]);
        expect(v.issue, CcSideIssue.missingFront);
        expect(v.checkKind, 'cc_falta_frente');
        expect(v.isImportantFlag, isTrue);
      });
    }

    test('duas fotos do mesmo lado', () {
      expect(
        _check([
          _rawFile('cc_frente_a.txt'),
          _rawFile('cc_frente_a.txt'),
        ]).issue,
        CcSideIssue.missingVerso,
      );
      expect(
        _check([_rawFile('cc_verso_a.txt'), _rawFile('cc_verso_a.txt')]).issue,
        CcSideIssue.missingFront,
      );
    });

    test('MRZ vista mas ilegível, sem NIF: só avisa "MRZ ilegível"', () {
      final v = _check([
        _rawFile(
          'cc_verso_mrz_invalida.txt',
        ).split('\n').where((l) => !l.contains('123456789')).join('\n'),
      ]);
      // O NIF foi retirado (a linha 123456789): fica só a MRZ errada.
      expect(v.issue, CcSideIssue.mrzUnreadable);
      expect(v.checkKind, 'mrz_ilegivel');
      expect(v.isImportantFlag, isFalse);
    });
  });

  group('sem prova de ser CC: nada a dizer', () {
    test('caderneta, recibo e texto vazio', () {
      for (final f in [
        'caderneta_a.txt',
        'recibo_desconhecido.txt',
        'dua_pdf_a.txt',
      ]) {
        final r = readDocument(fixture(f).doc, now: testNow);
        expect(checkCcSides([r]).issue, CcSideIssue.none, reason: f);
      }
      expect(checkCcSides(const []).issue, CcSideIssue.none);
    });
  });

  test('expirado vem na evidência (bloqueio do cliente)', () {
    final r = readFixture(fixture('cc_verso_expirado.txt'));
    expect(r.ccEvidence!.mrzExpired, isTrue);
    expect(
      readFixture(fixture('cc_verso_a.txt')).ccEvidence!.mrzExpired,
      isFalse,
    );
  });
}
