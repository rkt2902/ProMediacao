// 006c, polimento: a marca, as datas que não se partem e o âmbito dos
// escritórios por nome de tipo.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/core/format/dates.dart';
import 'package:promediacao/features/admin/presentation/admin_public_copy.dart';
import 'package:promediacao/features/mediator/presentation/stats_copy.dart';

void main() {
  test('datas: espaços que não quebram e o ano uma só vez no intervalo', () {
    expect(AppDates.date(DateTime(2026, 12, 9)), '9 dez 2026');
    expect(AppDates.dateTime(DateTime(2026, 12, 9, 10)), '9 dez 2026, 10:00');
    expect(
      AppDates.range(DateTime(2026, 11, 11), DateTime(2026, 12, 10)),
      '11 nov a 10 dez 2026',
    );
    expect(
      AppDates.range(DateTime(2025, 12, 11), DateTime(2026, 1, 9)),
      '11 dez 2025 a 9 jan 2026',
    );
  });

  test('suspenso: a marca é ProDossier e as ofertas podem voltar', () {
    final t = MediatorStatsCopy.suspendedBody(null);
    expect(t, contains('equipa do ProDossier'));
    expect(t, contains('voltam nos pedidos que ainda aceitam escolhas'));
    expect(t, isNot(contains('ProMediacao')));
  });

  test('admin: âmbito com nomes, N.º ASF com espaços fixos', () {
    expect(
      AdminPublicCopy.officeScope(['automovel', 'multirriscos_habitacao'], 3),
      'Automóvel e Multirriscos Habitação · 3 distritos',
    );
    expect(AdminPublicCopy.officeScope(['outro'], 1), '1 tipo · 1 distrito');
    expect(
      AdminPublicCopy.officeMeta('Porto', '407285113'),
      'Porto · N.º ASF 407 285 113',
    );
  });
}
