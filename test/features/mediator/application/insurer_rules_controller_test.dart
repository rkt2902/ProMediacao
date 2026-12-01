// Tarefa 3 da 004a: página "Regras de leitura" (D9) e telefone do mediador
// (D6).
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/mediator/application/insurer_rules_controller.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';

import 'fake_review_repositories.dart';

OfficeRule _rule(String id, String insurer, String type) => OfficeRule(
  ruleId: id,
  insurerKey: insurer,
  insuranceTypeCode: type,
  sourceLabel: 'Prémio Total',
  targetKind: 'campo',
  targetKey: 'apolice.premio',
);

void main() {
  test('regras agrupadas; apagar; vazio', () async {
    final repo = FakeInsurerRulesRepository()
      ..rules = [
        _rule('r1', 'fidelidade', 'multirriscos_habitacao'),
        _rule('r2', 'fidelidade', 'automovel'),
        _rule('r3', 'allianz', 'vida'),
      ];
    final net = AppConnectivity();
    final c = InsurerRulesController(repo, net);
    await c.start();
    expect(c.load, RulesLoad.ready);
    expect(c.grouped.keys, ['fidelidade', 'allianz']);
    expect(c.grouped['fidelidade']!.keys, [
      'multirriscos_habitacao',
      'automovel',
    ]);
    expect(await c.delete('r1'), isNull);
    // Já apagada noutro lado: sai na mesma.
    repo.rules = [
      for (final r in repo.rules)
        if (r.ruleId != 'r2') r,
    ];
    expect(await c.delete('r2'), isNull);
    net.reportNetworkFailure();
    expect((await c.delete('r3'))?.kind, ReviewFailureKind.network);
    net.reportReachable();
    expect(await c.delete('r3'), isNull);
    expect(c.isEmpty, isTrue);
    c.dispose();
    net.dispose();
  });

  test('regras: falha de rede na carga', () async {
    final repo = FakeInsurerRulesRepository()
      ..failNext['list'] = const ReviewFailure(ReviewFailureKind.network);
    final net = AppConnectivity();
    final c = InsurerRulesController(repo, net);
    await c.start();
    expect(c.load, RulesLoad.error);
    expect(net.online, isFalse);
    c.dispose();
    net.dispose();
  });

  test('telefone: ler, guardar sem espaços e recusar inválido', () async {
    final repo = FakeMediatorProfileRepository()..phone = '912345678';
    final net = AppConnectivity();
    final c = MediatorPhoneController(repo, net);
    await c.start();
    expect(c.phone, '912345678');
    expect(await c.save('+351 913 000 111'), isNull);
    expect(repo.phone, '+351913000111');
    expect((await c.save('12'))?.kind, ReviewFailureKind.invalidPhone);
    expect(c.failure?.kind, ReviewFailureKind.invalidPhone);
    expect(await c.save(''), isNull);
    expect(c.phone, isNull);
    c.dispose();
    net.dispose();
  });
}
