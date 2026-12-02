import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/rules/rules.dart';

ReadingResult _read() => readDocument(
  DocText.fromPlainText(
    File('test/fixtures/004/cp_mrh_sem_campo.txt').readAsStringSync(),
  ),
  insuranceTypeCode: 'multirriscos_habitacao',
);

void main() {
  test('CP: pares com rótulo desconhecido ficam em unassigned', () {
    final r = _read();
    final byLabel = {for (final u in r.unassigned) u.label: u};
    expect(byLabel.keys, contains('Valor dos Bens Móveis'));
    expect(byLabel['Valor dos Bens Móveis']!.value, '25.000,00 €');
    expect(byLabel['Valor dos Bens Móveis']!.page, 1);
    expect(byLabel['Nível de Atualização Automática']!.value, 'Indexado');
    expect(byLabel['Classe de Construção']!.value, 'Tipo A');
  });

  test('CP: campos, coberturas e rótulos conhecidos não entram', () {
    final r = _read();
    final labels = r.unassigned.map((u) => u.label.toLowerCase()).toList();
    for (final known in [
      'apólice n.º',
      'tomador do seguro',
      'morada do risco',
      'capital edifício',
      'período de seguro',
      'prémio total',
      'incêndio, raio e explosão',
    ]) {
      expect(labels, isNot(contains(known)));
    }
    expect(r.unassigned.length, 3);
  });

  test('CP: rótulo lido fica nos campos atribuídos', () {
    final r = _read();
    expect(r.field('imovel.capital_edificio')?.label, 'Capital Edifício');
    expect(r.field('apolice.numero')?.label, isNotNull);
  });

  test('unassigned nunca vai no payload', () {
    final p = _read().toPayload();
    expect(p.containsKey('unassigned'), isFalse);
    expect(p.toString(), isNot(contains('Valor dos Bens')));
  });

  test('outros documentos não têm unassigned', () {
    final r = readDocument(
      DocText.fromPlainText(
        File('test/fixtures/004/caderneta_a.txt').readAsStringSync(),
      ),
    );
    expect(r.unassigned, isEmpty);
  });
}
