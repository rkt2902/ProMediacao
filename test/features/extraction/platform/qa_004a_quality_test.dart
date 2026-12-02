// QA da 004a (tarefa 7): bugs da verificação no envio encontrados no QA.
// Saltados até à correção (ver `docs/features/004-revisao-ficha/05-qa.md`).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/platform/quality.dart';

void main() {
  test('bug 1: foto muito escura avisa "escura" e não bloqueia como em branco '
      '(spec 2.7)', () {
    // Métricas de `dark_01.jpg` do spike (CC fotografado com 7% da luz),
    // medidas a 800 px: média 8,1, desvio 3,9.
    final v = judgeQuality(
      const QualityMetrics(
        srcWidth: 4032,
        srcHeight: 3024,
        mean: 8.1,
        std: 3.9,
        lapP90: 40,
      ),
    );
    expect(v.dark, isTrue);
    expect(v.blank, isFalse);
  }, skip: 'Bug 1 do 05-qa.md da 004a (bloqueia como em branco)');

  test('controlo: página em branco cinzenta continua a bloquear', () {
    final v = judgeQuality(
      const QualityMetrics(
        srcWidth: 4032,
        srcHeight: 3024,
        mean: 127.6,
        std: 0.5,
        lapP90: 1,
      ),
    );
    expect(v.blank, isTrue);
  });
}
