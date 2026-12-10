// QA 006c (T2 de docs/features/006-pedido-publico/04-plan-006c.md): a app do
// admin contra o contrato 006c1, com as linhas tal como o servidor as manda.
//
// Os testes com `skip:` descrevem bugs abertos em
// docs/features/006-pedido-publico/05-qa-006c.md (BUG-n): falham sem o `skip`
// e passam a correr quando o dono corrigir (tirar o `skip` nessa altura).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/design/app_theme.dart';
import 'package:promediacao/features/admin/application/admin_public_controller.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/admin/presentation/admin_public_page.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import 'admin_public_fixtures.dart';
import 'fake_admin_repository.dart';

const _admin = AppSession(
  userId: 'u-admin',
  role: AppRole.admin,
  email: 'admin@exemplo.pt',
  fullName: 'Admin',
  method: SignInMethod.password,
);

/// Uma linha de `admin_public_request_overview` como o servidor a devolve
/// (contrato 006c1, secção 3): `limit_read` é o NÚMERO de recusas por limite
/// de consultas no período, não o limite (300 por hora, spec 7.4).
Map<String, dynamic> _serverOverviewRow() => {
  'period': '30d',
  'since': '2026-11-11',
  'registered': 52,
  'published': 38,
  'offers': 61,
  'chosen': 14,
  'confirmed_within': 7,
  'confirmed_above': 4,
  'no_offers': 5,
  'cancelled': 6,
  'expired': 2,
  'limit_type': 1,
  'limit_monthly': 0,
  'limit_read': 2,
  'limit_global_publish': 0,
  'limit_global_register': 0,
  'task_failures': 0,
  'median_offer_seconds': 1080,
  'offices_adhering': 4,
  'offices_enabled': 3,
  'offices_suspended': 1,
  'offices_flagged': 1,
  'publish_last_hour': 3,
  'publish_fuse_limit': 20,
  'register_last_hour': 9,
  'register_fuse_limit': 60,
  'last_tick_at': '2026-12-10T15:00:00+00:00',
  'last_retention_at': '2026-12-10T03:17:00+00:00',
  'publish_stopped_since': null,
  'publish_refused_last_hour': 0,
  'register_stopped_since': null,
  'register_refused_last_hour': 0,
  'task_failures_24h': 0,
  'offices_read_limited': 1,
};

Future<void> _pump(WidgetTester tester, FakeAdminRepository repo) async {
  tester.view.physicalSize = const Size(1280, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final services = AppServices(
    auth: FakeAuthRepository(session: _admin),
    connectivity: AppConnectivity(),
    notifications: FakeNotificationsRepository(),
  );
  await services.session.start();
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      debugShowCheckedModeBanner: false,
      builder: (context, child) => AppScope(services: services, child: child!),
      home: Scaffold(
        body: AdminPublicPage(
          repository: repo,
          now: () => DateTime(2026, 12, 10, 15, 4),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    services.dispose();
  });
}

/// Escritórios que respondem por período, cada um quando o teste deixar
/// (para provar a ordem das respostas).
class _SlowOfficesRepo extends FakeAdminRepository {
  final gates = <StatsPeriod, Completer<void>>{};

  @override
  Future<PublicOfficesPage> publicOffices(
    StatsPeriod period, {
    int limit = 25,
    int offset = 0,
    bool onlyReadLimited = false,
  }) async {
    final gate = onlyReadLimited ? null : gates[period];
    if (gate != null) await gate.future;
    final rows = [
      for (final o in publicOfficeRows)
        if (!onlyReadLimited || o.readLimited > 0) o,
    ];
    return PublicOfficesPage(
      items: [
        for (final o in rows)
          PublicOfficeRow(
            officeId: o.officeId,
            name: '${o.name} (${period.code})',
            enabled: o.enabled,
            totalCount: rows.length,
          ),
      ],
      totalCount: rows.length,
    );
  }
}

void main() {
  group('Contrato: linhas do servidor', () {
    test('overview: os contadores do período chegam como contagens', () {
      final o = PublicOverview.fromRow(_serverOverviewRow());
      expect((o.published, o.offers, o.chosen), (38, 61, 14));
      expect((o.confirmedWithin, o.confirmedAbove), (7, 4));
      expect((o.noOffers, o.cancelled), (5, 6));
      expect((o.publishFuseLimit, o.registerFuseLimit), (20, 60));
      expect(o.officesReadLimited, 1);
      expect(o.publishStopped, isFalse);
      expect(o.lastTickAt, DateTime.utc(2026, 12, 10, 15));
    });

    testWidgets(
      'BUG-1: "Consultas de resumos" diz o limite real (300 por hora), não o '
      'número de recusas do período (limit_read)',
      skip: true, // BUG-1 (05-qa-006c.md), dono: flutter-dev
      (tester) async {
        final repo = FakeAdminRepository()
          ..overview = PublicOverview.fromRow(_serverOverviewRow())
          ..breakdown = marketBreakdown
          ..publicOfficeRows = marketOffices();
        await _pump(tester, repo);
        expect(
          find.textContaining('limite 300 por hora, por escritório'),
          findsOneWidget,
        );
        expect(find.textContaining('limite 2 por hora'), findsNothing);
      },
    );
  });

  group('Escritórios aderentes: mudar de período depressa', () {
    test(
      'BUG-3: a resposta atrasada do período anterior não substitui a do '
      'período escolhido',
      skip: true, // BUG-3 (05-qa-006c.md), dono: flutter-dev
      () async {
        final repo = _SlowOfficesRepo()
          ..overview = marketOverview
          ..breakdown = marketBreakdown
          ..publicOfficeRows = marketOffices();
        final c = AdminPublicController(
          repo,
          now: () => DateTime(2026, 12, 10, 15, 4),
        );
        addTearDown(c.dispose);
        await c.start();

        final slow = Completer<void>();
        repo.gates[StatsPeriod.days7] = slow;
        final first = c.setPeriod(StatsPeriod.days7);
        await Future<void>.delayed(Duration.zero);
        final second = c.setPeriod(StatsPeriod.all);
        await second;
        expect(c.period, StatsPeriod.all);
        expect(c.offices.first.name, endsWith('(all)'));

        // Chega agora a resposta dos 7 dias, pedida antes.
        slow.complete();
        await first;
        expect(c.period, StatsPeriod.all);
        expect(
          c.offices.every((o) => o.name.endsWith('(all)')),
          isTrue,
          reason: 'a tabela mostra contagens de outro período',
        );
      },
    );
  });
}
