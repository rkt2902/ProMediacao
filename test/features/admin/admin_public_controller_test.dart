// 006c2, admin: dados e controlador de "Pedidos públicos". Mercado, filtros,
// por distrito, escritórios aderentes, suspender e reativar (confirmar,
// erro, offline, escritório inexistente), limites, sem permissão.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/admin/application/admin_public_controller.dart';
import 'package:promediacao/features/admin/domain/admin_models.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';

import 'admin_public_fixtures.dart';
import 'fake_admin_repository.dart';

void main() {
  late FakeAdminRepository repo;
  var online = true;

  AdminPublicController make({int pageSize = 25}) {
    final c = AdminPublicController(
      repo,
      online: () => online,
      now: () => DateTime(2026, 12, 10, 15, 4),
      pageSize: pageSize,
    );
    addTearDown(c.dispose);
    return c;
  }

  setUp(() {
    online = true;
    repo = FakeAdminRepository()
      ..overview = marketOverview
      ..breakdown = marketBreakdown
      ..publicOfficeRows = marketOffices();
  });

  group('Mercado', () {
    test('a carregar, depois populado com os totais do overview', () async {
      final c = make();
      expect(c.marketLoad, PublicSectionLoad.loading);
      expect(c.officesLoad, PublicSectionLoad.loading);
      await c.start();
      expect(c.marketLoad, PublicSectionLoad.ready);
      final t = c.totals;
      expect((t.published, t.offers, t.chosen, t.confirmed), (38, 61, 14, 11));
      expect((t.confirmedWithin, t.confirmedAbove), (7, 4));
      expect((t.noOffers, t.cancelled), (5, 6));
      expect(c.overview!.registered, 52);
      expect(c.loadedAt, DateTime(2026, 12, 10, 15, 4));
    });

    test(
      'por distrito: só os com publicações, do maior para o menor',
      () async {
        final c = make();
        await c.start();
        final d = c.byDistrict;
        expect(d.map((e) => e.label), [
          'Porto',
          'Braga',
          'Lisboa',
          'Viana do Castelo',
          'Bragança',
          'Coimbra',
        ]);
        expect(d.first, (label: 'Porto', published: 14, offers: 25, chosen: 6));
        expect(d.fold<int>(0, (a, e) => a + e.published), 38);
      },
    );

    test('filtros de tipo e distrito agregam as linhas', () async {
      final c = make();
      await c.start();
      c.setTypeFilter('multirriscos_habitacao');
      expect(c.totals.published, 4);
      expect(c.byDistrict.map((e) => e.label), ['Porto']);
      c.setTypeFilter(null);
      c.setDistrictFilter('braga');
      expect(c.totals.published, 9);
      expect(c.totals.confirmedAbove, 1);
      c.setDistrictFilter(null);
      expect(c.totals.published, 38);
      expect(c.typeOptions.map((t) => t.name), [
        'Automóvel',
        'Multirriscos habitação',
      ]);
      expect(c.districtOptions.length, 6);
    });

    test('mudar o período volta a ler e limpa os filtros', () async {
      final c = make();
      await c.start();
      c.setTypeFilter('automovel');
      final before = repo.overviewCalls;
      await c.setPeriod(StatsPeriod.days7);
      expect(c.period, StatsPeriod.days7);
      expect(c.typeFilter, isNull);
      expect(repo.overviewCalls, before + 1);
      final r = c.range!;
      expect(r.since, DateTime(2026, 12, 4));
      expect(r.until, DateTime(2026, 12, 10));
      await c.setPeriod(StatsPeriod.all);
      expect(c.range, isNull);
    });

    test('offline: período e filtros não mudam', () async {
      final c = make();
      await c.start();
      online = false;
      await c.setPeriod(StatsPeriod.all);
      c.setTypeFilter('automovel');
      expect(c.period, StatsPeriod.days30);
      expect(c.typeFilter, isNull);
    });

    test('erro do mercado fica na secção; os escritórios carregam', () async {
      repo.failNext['publicOverview'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      final c = make();
      await c.start();
      expect(c.marketLoad, PublicSectionLoad.error);
      expect(c.officesLoad, PublicSectionLoad.ready);
      expect(c.forbidden, isFalse);
      await c.retryMarket();
      expect(c.marketLoad, PublicSectionLoad.ready);
    });

    test('erro dos escritórios fica na secção e repete-se', () async {
      final c = make();
      await c.start();
      repo.failNext['publicOffices'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      await c.retryOffices();
      expect(c.marketLoad, PublicSectionLoad.ready);
      expect(c.officesLoad, PublicSectionLoad.error);
      await c.retryOffices();
      expect(c.officesLoad, PublicSectionLoad.ready);
      expect(c.offices.length, 5);
    });

    test('sem permissão (0 linhas): a página inteira recusa', () async {
      repo.failNext['publicOverview'] = const AdminFailure(
        AdminFailureKind.forbidden,
      );
      final c = make();
      await c.start();
      expect(c.forbidden, isTrue);
    });

    test('sem escritórios aderentes: vazio com zeros', () async {
      repo
        ..overview = const PublicOverview()
        ..breakdown = const []
        ..publicOfficeRows = const [];
      final c = make();
      await c.start();
      expect(c.empty, isTrue);
      expect(c.byDistrict, isEmpty);
      expect(c.totals.published, 0);
    });
  });

  group('Escritórios e avisos', () {
    test('um assinalado: aviso com contagem; suspenso sai', () async {
      final c = make();
      await c.start();
      expect(c.flaggedCount, 1);
      expect(c.flaggedOffices.single.name, valeName);
      repo.overview = marketOverview;
      c.openAction(c.offices[1], suspend: true);
      expect(await c.confirmAction(), isTrue);
      expect(c.flaggedOffices, isEmpty);
    });

    test('paginação: mostrar mais junta a página seguinte', () async {
      final c = make(pageSize: 2);
      await c.start();
      expect(c.offices.length, 2);
      expect(c.officesTotal, 5);
      expect(c.hasMoreOffices, isTrue);
      await c.loadMoreOffices();
      expect(c.offices.length, 4);
      await c.loadMoreOffices();
      expect(c.offices.length, 5);
      expect(c.hasMoreOffices, isFalse);
    });

    test('mostrar mais falha: aviso e tenta de novo', () async {
      final c = make(pageSize: 2);
      await c.start();
      repo.failNext['publicOffices'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      await c.loadMoreOffices();
      expect(c.moreFailed, isTrue);
      await c.loadMoreOffices();
      expect(c.moreFailed, isFalse);
      expect(c.offices.length, 4);
    });

    test('limites: fusível a funcionar e disparado', () async {
      var c = make();
      await c.start();
      expect(c.overview!.publishStopped, isFalse);
      repo.overview = stoppedOverview();
      c = make();
      await c.start();
      final o = c.overview!;
      expect(o.publishStopped, isTrue);
      expect(o.publishStoppedSince, DateTime(2026, 12, 10, 14, 20));
      expect((o.publishLastHour, o.publishFuseLimit), (23, 20));
      expect(o.publishRefusedLastHour, 6);
      expect(o.taskFailures24h, 2);
    });

    test('limitados nas consultas: só os do período, com as vezes', () async {
      final c = make();
      await c.start();
      expect(c.readLimitedOffices.map((o) => o.name), ['Ribeira Seguros']);
      expect(c.readLimitedOffices.single.readLimited, 1);
    });
  });

  group('Suspender e reativar', () {
    test(
      'suspender: confirma, "A suspender…", linha suspensa com realce',
      () async {
        final c = make();
        await c.start();
        final vale = c.offices[1];
        expect(c.openAction(vale, suspend: true), isTrue);
        expect(c.phase, OfficeActionPhase.confirming);
        final gate = Completer<void>();
        repo.actionGate = gate;
        final f = c.confirmAction();
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(c.phase, OfficeActionPhase.working);
        expect(c.openAction(c.offices[0], suspend: true), isFalse);
        gate.complete();
        expect(await f, isTrue);
        expect(repo.suspended, ['o-vale']);
        final row = c.offices.firstWhere((o) => o.officeId == 'o-vale');
        expect(row.suspended, isTrue);
        expect(row.suspendedAt, DateTime(2026, 12, 10, 15, 2));
        expect(c.highlightId, 'o-vale');
        expect(c.phase, OfficeActionPhase.idle);
        c.clearHighlight();
        expect(c.highlightId, isNull);
      },
    );

    test('a frase do diálogo traz o número de ofertas por escolher', () async {
      final c = make();
      await c.start();
      expect(c.offices[1].pendingOffers, 3);
    });

    test('cancelar não suspende', () async {
      final c = make();
      await c.start();
      c.openAction(c.offices[1], suspend: true);
      c.dismissAction();
      expect(c.phase, OfficeActionPhase.idle);
      expect(repo.suspended, isEmpty);
    });

    test('falha: fica na confirmação com o erro; tentar de novo', () async {
      final c = make();
      await c.start();
      repo.failNext['suspendOffice'] = const AdminFailure(
        AdminFailureKind.unknown,
      );
      c.openAction(c.offices[1], suspend: true);
      expect(await c.confirmAction(), isFalse);
      expect(c.phase, OfficeActionPhase.confirming);
      expect(c.actionFailed, isTrue);
      expect(c.offices[1].suspended, isFalse);
      expect(await c.confirmAction(), isTrue);
      expect(c.offices[1].suspended, isTrue);
    });

    test('offline: não abre a confirmação', () async {
      final c = make();
      await c.start();
      online = false;
      expect(c.openAction(c.offices[1], suspend: true), isFalse);
    });

    test('reativar: volta ao estado ligado', () async {
      repo.publicOfficeRows = marketOffices(valeSuspended: true);
      final c = make();
      await c.start();
      final vale = c.offices.firstWhere((o) => o.officeId == 'o-vale');
      expect(vale.suspended, isTrue);
      c.openAction(vale, suspend: false);
      expect(c.suspending, isFalse);
      expect(await c.confirmAction(), isTrue);
      expect(repo.reactivated, ['o-vale']);
      expect(
        c.offices.firstWhere((o) => o.officeId == 'o-vale').suspended,
        isFalse,
      );
    });

    test('escritório sem adesão: fecha e recarrega a verdade', () async {
      final c = make();
      await c.start();
      repo.failNext['suspendOffice'] = const AdminFailure(
        AdminFailureKind.officeNotFound,
      );
      c.openAction(c.offices[1], suspend: true);
      expect(await c.confirmAction(), isFalse);
      expect(c.phase, OfficeActionPhase.idle);
    });
  });

  group('Dados (linhas das RPC)', () {
    test('escritório e resposta de suspender', () {
      final o = PublicOfficeRow.fromRow({
        'office_id': 'x',
        'office_name': 'Escritório',
        'office_district_label': 'Porto',
        'asf_number': 407285113,
        'type_codes': ['automovel'],
        'districts': ['porto', 'braga'],
        'enabled': true,
        'suspended': false,
        'offers': 2,
        'confirmed_within': 1,
        'confirmed_above': 1,
        'flagged': true,
        'above_max_pct_all': 36,
        'total_count': 5,
      });
      expect(o.asfNumber, '407285113');
      expect(o.typeCodes, ['automovel']);
      expect(o.districts.length, 2);
      expect(o.confirmed, 2);
      expect(o.flagged, isTrue);
      expect(o.totalCount, 5);
      final r = OfficeSuspensionResult.fromRow({
        'office_id': 'x',
        'suspended': true,
        'suspended_at': '2026-12-10T15:02:00Z',
        'pending_offers': 3,
        'replayed': true,
      });
      expect(r.pendingOffers, 3);
      expect(r.replayed, isTrue);
    });

    test('overview: fusível, limites e tarefa', () {
      final o = PublicOverview.fromRow({
        'published': 38,
        'confirmed_within': 7,
        'confirmed_above': 4,
        'publish_last_hour': 23,
        'publish_fuse_limit': 20,
        'publish_stopped_since': '2026-12-10T14:20:00Z',
        'publish_refused_last_hour': 6,
        'task_failures_24h': 2,
        'last_tick_at': '2026-12-10T15:00:00Z',
      });
      expect(o.confirmed, 11);
      expect(o.publishStopped, isTrue);
      expect(o.registerStopped, isFalse);
      expect(o.taskFailures24h, 2);
      expect(o.lastTickAt, isNotNull);
    });
  });
}
