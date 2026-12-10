// 006c2, mediador: os números do escritório (dados e controlador), o estado de
// suspensão e "Bloquear cliente" pela ficha (dados e controlador). Cada estado
// do `03-design-006c.md`: a carregar, populado, poucos dados, período sem
// ofertas, nunca deu ofertas, erro, offline, suspenso, bloqueado, sem
// concessão e falha ao bloquear.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/client_block_controller.dart';
import 'package:promediacao/features/requests/application/office_stats_controller.dart';
import 'package:promediacao/features/requests/data/supabase_offers_repository.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_offers_repository.dart';

OfficeStats stats({
  StatsPeriod period = StatsPeriod.days30,
  int offers = 12,
  int chosen = 3,
  int confirmed = 2,
  int above = 1,
  int? median = 1080,
  int offersAll = 12,
}) => OfficeStats(
  period: period,
  since: DateTime(2026, 11, 11),
  until: DateTime(2026, 12, 10),
  offers: offers,
  chosen: chosen,
  confirmed: confirmed,
  confirmedAbove: above,
  medianOfferSeconds: median,
  timedOffers: offers,
  offersAll: offersAll,
);

class _Rpc {
  _Rpc(this.reply);

  final Object? Function(String fn, Map<String, dynamic>? params) reply;
  final calls = <({String fn, Map<String, dynamic>? params})>[];

  Future<Object?> call(String fn, Map<String, dynamic>? params) async {
    calls.add((fn: fn, params: params));
    final r = reply(fn, params);
    if (r is Exception) throw r;
    return r;
  }
}

void main() {
  group('Dados: números e bloqueio pela ficha', () {
    test('get_office_public_stats: período enviado e linha lida', () async {
      final rpc = _Rpc(
        (_, _) => [
          {
            'period': '7d',
            'since': '2026-12-04',
            'until': '2026-12-10',
            'offers': 3,
            'chosen': 1,
            'confirmed': 0,
            'confirmed_above': 0,
            'median_offer_seconds': 1320,
            'timed_offers': 3,
            'offers_all': 12,
          },
        ],
      );
      final s = await SupabaseOffersRepository.withRpc(
        rpc.call,
      ).officeStats(StatsPeriod.days7);
      expect(rpc.calls.single.fn, 'get_office_public_stats');
      expect(rpc.calls.single.params, {'p_period': '7d'});
      expect(s!.offers, 3);
      expect(s.offersAll, 12);
      expect(s.fewData, isTrue);
      expect(s.neverOffered, isFalse);
      expect(s.since, DateTime(2026, 12, 4));
      expect(s.medianOfferSeconds, 1320);
    });

    test('0 linhas (outro papel) é nulo; offers_all 0 = nunca deu', () async {
      expect(
        await SupabaseOffersRepository.withRpc(
          _Rpc((_, _) => []).call,
        ).officeStats(StatsPeriod.all),
        isNull,
      );
      final never = OfficeStats.fromRow({
        'offers': 0,
        'chosen': 0,
        'confirmed': 0,
        'confirmed_above': 0,
        'offers_all': 0,
      }, StatsPeriod.days30);
      expect(never.neverOffered, isTrue);
      expect(never.fewData, isFalse);
      expect(never.medianOfferSeconds, isNull);
    });

    test('a nota "poucos dados" é abaixo de 5 ofertas', () {
      expect(stats(offers: 4).fewData, isTrue);
      expect(stats(offers: 5).fewData, isFalse);
      expect(stats(offers: 0, offersAll: 9).fewData, isTrue);
    });

    test('duração: min, h, dias e sem valor', () {
      expect(formatMedian(null), isNull);
      expect(formatMedian(1080), (value: '18', unit: 'min'));
      expect(formatMedian(20), (value: '1', unit: 'min'));
      expect(formatMedian(7500), (value: '2', unit: 'h 05 min'));
      expect(formatMedian(7200), (value: '2', unit: 'h'));
      expect(formatMedian(3 * 24 * 3600), (value: '3', unit: 'dias'));
    });

    test('suspensão: sem linha = não suspenso', () async {
      final none = await SupabaseOffersRepository.withRpc(
        _Rpc((_, _) => []).call,
      ).officeSuspension();
      expect(none.suspended, isFalse);
      final on = await SupabaseOffersRepository.withRpc(
        _Rpc(
          (_, _) => [
            {'suspended': true, 'suspended_at': '2026-12-10T15:02:00Z'},
          ],
        ).call,
      ).officeSuspension();
      expect(on.suspended, isTrue);
      expect(on.suspendedAt, isNotNull);
    });

    test('block_client e unblock_client: parâmetros e linhas', () async {
      final rpc = _Rpc((fn, _) {
        if (fn == 'get_client_block') return [];
        return [
          {
            'client_id': 'c1',
            'blocked': fn == 'block_client',
            'blocked_at': '2026-12-10T15:20:00Z',
            'replayed': false,
          },
        ];
      });
      final repo = SupabaseOffersRepository.withRpc(rpc.call);
      expect(await repo.clientBlock('c1'), isNull);
      final b = await repo.blockClient('c1');
      expect(b.blocked, isTrue);
      expect(b.at, isNotNull);
      final u = await repo.unblockClient('c1');
      expect(u.blocked, isFalse);
      expect(rpc.calls.map((c) => c.fn), [
        'get_client_block',
        'block_client',
        'unblock_client',
      ]);
      expect(
        rpc.calls.map((c) => c.params),
        everyElement(equals({'p_client_id': 'c1'})),
      );
    });

    test('client_not_found e invalid_input (period) são mapeados', () {
      expect(
        SupabaseOffersRepository.mapError(
          PostgrestException(message: 'client_not_found', code: 'P0002'),
        ).kind,
        OfferFailureKind.clientNotFound,
      );
      expect(
        SupabaseOffersRepository.mapError(
          PostgrestException(
            message: 'invalid_input',
            code: '22023',
            details: 'period',
          ),
        ).kind,
        OfferFailureKind.invalidInput,
      );
    });
  });

  group('OfficeStatsController', () {
    late FakeOffersRepository repo;
    late AppConnectivity connectivity;
    var now = DateTime(2026, 12, 10, 9, 12);

    OfficeStatsController make() {
      final c = OfficeStatsController(repo, connectivity, now: () => now);
      addTearDown(c.dispose);
      return c;
    }

    setUp(() {
      repo = FakeOffersRepository();
      connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
    });

    test('a carregar: sem números provisórios; depois, populado', () async {
      repo.stats[StatsPeriod.days30] = stats();
      final gate = Completer<void>();
      repo.gate = gate; // só trava escritas: lê à mesma
      final c = make();
      expect(c.load, OfficeStatsLoad.loading);
      expect(c.stats, isNull);
      final f = c.start();
      await f;
      expect(c.load, OfficeStatsLoad.ready);
      expect(c.stats!.offers, 12);
      expect(c.hasNumbers, isTrue);
      expect(c.loadedAt, DateTime(2026, 12, 10, 9, 12));
      expect(c.suspended, isFalse);
      gate.complete();
    });

    test('escolher outro período volta a ler e troca os números', () async {
      repo.stats[StatsPeriod.days30] = stats();
      repo.stats[StatsPeriod.days7] = stats(
        period: StatsPeriod.days7,
        offers: 3,
        chosen: 1,
        confirmed: 0,
        above: 0,
        median: 1320,
      );
      final c = make();
      await c.start();
      await c.setPeriod(StatsPeriod.days7);
      expect(c.period, StatsPeriod.days7);
      expect(c.stats!.offers, 3);
      expect(c.stats!.fewData, isTrue);
      expect(c.load, OfficeStatsLoad.ready);
    });

    test('período sem ofertas, com histórico: zeros e sem tempo', () async {
      repo.stats[StatsPeriod.days7] = stats(
        period: StatsPeriod.days7,
        offers: 0,
        chosen: 0,
        confirmed: 0,
        above: 0,
        median: null,
        offersAll: 12,
      );
      final c = make();
      await c.start();
      await c.setPeriod(StatsPeriod.days7);
      expect(c.stats!.neverOffered, isFalse);
      expect(c.hasNumbers, isTrue);
      expect(c.stats!.medianOfferSeconds, isNull);
    });

    test('nunca deu ofertas: sem números a mostrar', () async {
      final c = make();
      await c.start();
      expect(c.stats!.neverOffered, isTrue);
      expect(c.hasNumbers, isFalse);
    });

    test('sem linha (outro papel): sem números', () async {
      repo.statsNoRow = true;
      final c = make();
      await c.start();
      expect(c.load, OfficeStatsLoad.ready);
      expect(c.stats, isNull);
      expect(c.hasNumbers, isFalse);
    });

    test('erro: tentar de novo recupera', () async {
      repo.failNext['officeStats'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      repo.stats[StatsPeriod.days30] = stats();
      final c = make();
      await c.start();
      expect(c.load, OfficeStatsLoad.error);
      await c.reload();
      expect(c.load, OfficeStatsLoad.ready);
      expect(c.stats!.offers, 12);
    });

    test('erro de rede passa a offline e volta a ler ao voltar', () async {
      repo.failNext['officeStats'] = const OfferFailure(
        OfferFailureKind.network,
      );
      repo.stats[StatsPeriod.days30] = stats();
      final c = make();
      await c.start();
      expect(c.load, OfficeStatsLoad.error);
      expect(connectivity.online, isFalse);
      connectivity.reportReachable();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.load, OfficeStatsLoad.ready);
    });

    test('offline: o período não muda e os números ficam com a data', () async {
      repo.stats[StatsPeriod.days30] = stats();
      final c = make();
      await c.start();
      connectivity.reportNetworkFailure();
      expect(c.canChangePeriod, isFalse);
      await c.setPeriod(StatsPeriod.all);
      expect(c.period, StatsPeriod.days30);
      expect(c.stats!.offers, 12);
      expect(c.loadedAt, DateTime(2026, 12, 10, 9, 12));
    });

    test('escritório suspenso: a data vem do servidor', () async {
      repo.suspension = OfficeSuspension(
        suspended: true,
        suspendedAt: DateTime(2026, 12, 10, 15, 2),
      );
      repo.stats[StatsPeriod.days30] = stats();
      final c = make();
      await c.start();
      expect(c.suspended, isTrue);
      expect(c.suspension.suspendedAt, DateTime(2026, 12, 10, 15, 2));
    });

    test('falhar a suspensão não esconde os números', () async {
      repo.failNext['officeSuspension'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      repo.stats[StatsPeriod.days30] = stats();
      final c = make();
      await c.start();
      expect(c.load, OfficeStatsLoad.ready);
      expect(c.suspended, isFalse);
    });
  });

  group('ClientBlockController', () {
    late FakeOffersRepository repo;
    late AppConnectivity connectivity;

    ClientBlockController make() {
      final c = ClientBlockController(repo, connectivity, clientId: 'c-maria');
      addTearDown(c.dispose);
      return c;
    }

    setUp(() {
      repo = FakeOffersRepository();
      connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
    });

    test('não bloqueado: o bloco aparece e a ação está ativa', () async {
      final c = make();
      expect(c.visible, isFalse);
      await c.start();
      expect(c.visible, isTrue);
      expect(c.blocked, isFalse);
      expect(c.canAct, isTrue);
    });

    test('sem concessão: o bloco não existe', () async {
      repo.noGrant.add('c-maria');
      final c = make();
      await c.start();
      expect(c.visible, isFalse);
    });

    test('já bloqueado antes: mostra a data e "Desbloquear"', () async {
      repo.clientBlocks['c-maria'] = DateTime.utc(2026, 12, 10, 15, 20);
      final c = make();
      await c.start();
      expect(c.blocked, isTrue);
      expect(c.blockedAt, DateTime.utc(2026, 12, 10, 15, 20));
      expect(c.openBlock(), isFalse, reason: 'já está bloqueado');
      expect(c.justChanged, isFalse, reason: 'sem realce ao abrir');
    });

    test('confirmar: "A bloquear…", depois bloqueado com realce', () async {
      final c = make();
      await c.start();
      expect(c.openBlock(), isTrue);
      expect(c.phase, ClientBlockPhase.confirming);
      final gate = Completer<void>();
      repo.gate = gate;
      final f = c.confirmBlock();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.phase, ClientBlockPhase.blocking);
      expect(c.canAct, isFalse);
      gate.complete();
      expect(await f, isTrue);
      expect(c.phase, ClientBlockPhase.idle);
      expect(c.blocked, isTrue);
      expect(c.blockedAt, repo.blockClientAt);
      expect(c.justChanged, isTrue);
    });

    test('cancelar não bloqueia', () async {
      final c = make();
      await c.start();
      c.openBlock();
      c.dismissBlock();
      expect(c.phase, ClientBlockPhase.idle);
      expect(repo.calls.contains('blockClient'), isFalse);
    });

    test('falha ao bloquear: fica na confirmação com o erro', () async {
      repo.failNext['blockClient'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      final c = make();
      await c.start();
      c.openBlock();
      expect(await c.confirmBlock(), isFalse);
      expect(c.phase, ClientBlockPhase.confirming);
      expect(c.error, ClientBlockError.blockFailed);
      expect(c.blocked, isFalse);
      // "Tentar de novo".
      expect(await c.confirmBlock(), isTrue);
      expect(c.blocked, isTrue);
    });

    test('rede perdida na resposta: tentar de novo é idempotente', () async {
      repo.loseNextResponse.add('blockClient');
      final c = make();
      await c.start();
      c.openBlock();
      expect(await c.confirmBlock(), isFalse);
      expect(c.error, ClientBlockError.blockFailed);
      expect(connectivity.online, isFalse);
      connectivity.reportReachable();
      expect(await c.confirmBlock(), isTrue);
      expect(repo.clientBlocks.length, 1);
    });

    test('client_not_found ao bloquear: o bloco deixa de existir', () async {
      final c = make();
      await c.start();
      c.openBlock();
      repo.noGrant.add('c-maria');
      expect(await c.confirmBlock(), isFalse);
      expect(c.error, ClientBlockError.noGrant);
      expect(c.visible, isFalse);
    });

    test('desbloquear: imediato, sem confirmação', () async {
      repo.clientBlocks['c-maria'] = DateTime.utc(2026, 12, 10, 15, 20);
      final c = make();
      await c.start();
      final f = c.unblock();
      expect(c.phase, ClientBlockPhase.unblocking);
      expect(await f, isTrue);
      expect(c.blocked, isFalse);
      expect(c.canAct, isTrue);
      expect(c.justChanged, isTrue);
    });

    test('falha ao desbloquear: erro no bloco e mantém bloqueado', () async {
      repo.clientBlocks['c-maria'] = DateTime.utc(2026, 12, 10, 15, 20);
      repo.failNext['unblockClient'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      final c = make();
      await c.start();
      expect(await c.unblock(), isFalse);
      expect(c.error, ClientBlockError.unblockFailed);
      expect(c.blocked, isTrue);
    });

    test('offline: não bloqueia nem desbloqueia', () async {
      final c = make();
      await c.start();
      connectivity.reportNetworkFailure();
      expect(c.canAct, isFalse);
      expect(c.openBlock(), isFalse);
    });

    test('erro ao carregar o estado: o bloco não se mostra', () async {
      repo.failNext['clientBlock'] = const OfferFailure(
        OfferFailureKind.unknown,
      );
      final c = make();
      await c.start();
      expect(c.load, ClientBlockLoad.error);
      expect(c.visible, isFalse);
    });
  });
}
