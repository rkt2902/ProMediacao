@Tags(['design-review'])
library;

// Goldens de revisão de design da 006c2 (flutter-dev): a página admin
// "Pedidos públicos" (mercado, fusível, vazio, suspender, reativar), "Números
// do escritório" em "As minhas ofertas" e "Bloquear cliente" na ficha. Nomes
// no padrão de `docs/features/006-pedido-publico/renders/006c/`. Fora da
// regressão:
//   flutter test --tags design-review test/design_review/006c --update-goldens

import 'dart:async';

import 'package:flutter/widgets.dart'
    show Axis, Scrollable, ScrollableState, Size;
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/mediator/presentation/client_file_page.dart';
import 'package:promediacao/features/notifications/presentation/mediator_notifications_page.dart';
import 'package:promediacao/features/mediator/presentation/stats_copy.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';

import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/admin/domain/admin_models.dart';
import 'package:promediacao/features/admin/presentation/admin_home_page.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';

import '../../features/admin/admin_public_fixtures.dart';
import '../../features/client_requests/client_requests_test_helpers.dart'
    show pumpClient;
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/admin/admin_public_page_test.dart'
    show pumpAdminPublic, adminRowAction;
import '../../features/admin/fake_admin_repository.dart';
import '../../features/mediator/offers_harness.dart';
import '../../features/mediator/request_test_helpers.dart';
import '../../features/requests/fake_offers_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../006b/review_fixtures.dart';

FakeAdminRepository _repo({
  PublicOverview? overview,
  bool valeSuspended = false,
}) => FakeAdminRepository()
  ..overview = overview ?? marketOverview
  ..breakdown = marketBreakdown
  ..publicOfficeRows = marketOffices(valeSuspended: valeSuspended);

Future<void> _shot(WidgetTester t, String name, {bool full = false}) async {
  if (full) await growToFullPage(t);
  await shoot(t, name);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

OfficeStats _stats(StatsPeriod p) => OfficeStats(
  period: p,
  offers: 18,
  chosen: 7,
  confirmed: 5,
  confirmedAbove: 1,
  offersAll: 40,
  medianOfferSeconds: 1080,
  timedOffers: 18,
  since: DateTime(2026, 11, 10),
  until: DateTime(2026, 12, 10),
);

FakeOffersRepository _offers() {
  final o = FakeOffersRepository()
    ..stats[StatsPeriod.days30] = _stats(StatsPeriod.days30);
  o.officeOffers['p1'] = officeOffer(offerId: 'o1', publicRequestId: 'p1');
  return o;
}

/// `get_office_public_stats` que só responde quando o teste deixa.
class _SlowStats extends FakeOffersRepository {
  final Completer<void> release = Completer<void>();

  @override
  Future<OfficeStats?> officeStats(StatsPeriod period) async {
    await release.future;
    return super.officeStats(period);
  }
}

const _numbers = '/mediador/pedidos-publicos?secao=as-minhas-ofertas';

AppNotification _n(
  String id,
  String kind,
  String title, {
  String? body,
  String? objectType,
  String? objectId,
  bool read = false,
}) => AppNotification(
  id: id,
  kind: kind,
  title: title,
  body: body,
  objectType: objectType,
  objectId: objectId,
  isRead: read,
  createdAt: DateTime.utc(2026, 12, 10, 15, 4),
);

FakeNotificationsRepository _mediatorBell() => FakeNotificationsRepository([
  _n(
    'm1',
    AppNotification.kindOfficeSuspended,
    'A receção de pedidos públicos foi suspensa pela administração',
    body:
        'O escritório não vê pedidos novos nem pode dar ofertas. As escolhas '
        'em curso seguem: pode confirmar o prémio.',
  ),
  _n(
    'm2',
    AppNotification.kindPublicBatch,
    '3 novos pedidos públicos nos seus tipos e distritos',
  ),
  _n(
    'm4',
    AppNotification.kindConfirmReminder,
    'Pedido por confirmar até 10 dez 2026: Automóvel, Braga',
  ),
  _n(
    'm3',
    AppNotification.kindOfficeReactivated,
    'A receção de pedidos públicos foi reativada pela administração',
    body:
        'O escritório volta a ver os pedidos públicos dos tipos e distritos '
        'escolhidos e a poder dar ofertas.',
    read: true,
  ),
]);

FakeNotificationsRepository _clientBell() => FakeNotificationsRepository([
  _n(
    'c1',
    AppNotification.kindPublicClosed,
    'Pedido público fechado, com 3 ofertas: Automóvel',
    body: 'Escolha uma oferta até 19 dez 2026.',
    objectType: AppNotification.objectPublicRequest,
    objectId: 'pr1',
  ),
  _n(
    'c2',
    AppNotification.kindOfferUnavailable,
    'Uma oferta deixou de estar disponível: Automóvel',
    body: 'Abra o pedido para ver as ofertas que pode escolher.',
    objectType: AppNotification.objectPublicRequest,
    objectId: 'pr1',
  ),
  _n(
    'c4',
    AppNotification.kindChooseReminder,
    'Último dia para escolher uma oferta: Automóvel',
    objectType: AppNotification.objectPublicRequest,
    objectId: 'pr1',
  ),
  _n(
    'c5',
    AppNotification.kindChooseReminder,
    'Escolha uma oferta até 19 dez 2026: Automóvel',
    objectType: AppNotification.objectPublicRequest,
    objectId: 'pr1',
  ),
  _n(
    'c3',
    AppNotification.kindPublicEnded,
    'O seu pedido público terminou sem ofertas: Automóvel',
    body: 'Pode fazer um novo pedido público.',
    objectType: AppNotification.objectPublicRequest,
    objectId: 'pr2',
    read: true,
  ),
]);

FakeNotificationsRepository _adminBell() => FakeNotificationsRepository([
  _n(
    'a1',
    AppNotification.kindGlobalLimit,
    'Publicações paradas pelo limite global: 20 na última hora',
    body:
        'As publicações novas são recusadas até a contagem da última hora '
        'baixar.',
  ),
  _n(
    'a3',
    AppNotification.kindReadLimit,
    'Ribeira Seguros atingiu o limite de consultas (300 por hora)',
  ),
  _n(
    'a2',
    AppNotification.kindGlobalLimit,
    'Registos parados pelo limite global: 60 na última hora',
    body:
        'Os registos novos são recusados até a contagem da última hora '
        'baixar.',
    read: true,
  ),
]);

void main() {
  _polish();

  for (final v in sizes2.entries) {
    final (size, scale) = v.value;

    testWidgets('admin-pp-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpAdminPublic(tester, _repo(), size: size, textScale: scale);
      await _shot(tester, 'admin-pp-${v.key}');
    }, skip: skipReview);

    testWidgets('admin-pp-completo-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpAdminPublic(tester, _repo(), size: size, textScale: scale);
      await _shot(tester, 'admin-pp-completo-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('admin-pp-fusivel-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpAdminPublic(
        tester,
        _repo(overview: stoppedOverview()),
        size: size,
        textScale: scale,
      );
      await _shot(tester, 'admin-pp-fusivel-${v.key}');
    }, skip: skipReview);

    testWidgets('admin-pp-suspender-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpAdminPublic(tester, _repo(), size: size, textScale: scale);
      await _tap(tester, adminRowAction('Suspender', valeName));
      await _shot(tester, 'admin-pp-suspender-${v.key}');
    }, skip: skipReview);

    testWidgets('admin-pp-reativar-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpAdminPublic(
        tester,
        _repo(valeSuspended: true),
        size: size,
        textScale: scale,
      );
      await _tap(tester, adminRowAction('Reativar', valeName));
      await _shot(tester, 'admin-pp-reativar-${v.key}');
    }, skip: skipReview);

    testWidgets('admin-pp-vazio-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      final repo = FakeAdminRepository()
        ..overview = const PublicOverview()
        ..breakdown = const []
        ..publicOfficeRows = const [];
      await pumpAdminPublic(tester, repo, size: size, textScale: scale);
      await _shot(tester, 'admin-pp-vazio-${v.key}');
    }, skip: skipReview);

    testWidgets('numeros-nunca-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpOffers(
        tester,
        initial: '/mediador/pedidos-publicos?secao=as-minhas-ofertas',
        size: size,
        textScale: scale,
      );
      await _shot(tester, 'numeros-nunca-${v.key}');
    }, skip: skipReview);

    testWidgets('ficha-bloquear-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpPage(
        tester,
        const ClientFilePage(clientId: 'c-maria'),
        repo: FakeRequestsRepository(),
        size: size,
        textScale: scale,
      );
      await _tap(tester, find.text(MediatorStatsCopy.blockAction));
      await _shot(tester, 'ficha-bloquear-${v.key}');
    }, skip: skipReview);

    testWidgets('ficha-bloqueado-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpPage(
        tester,
        const ClientFilePage(clientId: 'c-maria'),
        repo: FakeRequestsRepository(),
        size: size,
        textScale: scale,
        beforePump: (s) =>
            (s.officeOffers as FakeOffersRepository).clientBlocks['c-maria'] =
                DateTime.utc(2026, 12, 9, 10),
      );
      await _shot(tester, 'ficha-bloqueado-${v.key}');
    }, skip: skipReview);
  }
}

/// Polimento (P18): estados que nunca tinham sido vistos na app.
void _polish() {
  for (final v in sizes3.entries) {
    final (size, scale) = v.value;

    testWidgets('numeros-suspenso-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      final o = _offers()
        ..suspension = OfficeSuspension(
          suspended: true,
          suspendedAt: DateTime(2026, 12, 10, 15, 2),
        );
      await pumpOffers(
        tester,
        initial: _numbers,
        size: size,
        textScale: scale,
        offers: o,
      );
      await _shot(tester, 'numeros-suspenso-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('numeros-poucos-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      final o = FakeOffersRepository()
        ..stats[StatsPeriod.days30] = OfficeStats(
          period: StatsPeriod.days30,
          offers: 3,
          chosen: 1,
          confirmed: 0,
          confirmedAbove: 0,
          offersAll: 3,
          since: DateTime(2026, 11, 10),
          until: DateTime(2026, 12, 10),
        );
      o.officeOffers['p1'] = officeOffer(offerId: 'o1', publicRequestId: 'p1');
      await pumpOffers(
        tester,
        initial: _numbers,
        size: size,
        textScale: scale,
        offers: o,
      );
      await _shot(tester, 'numeros-poucos-${v.key}', full: true);
    }, skip: skipReview);

    testWidgets('numeros-completo-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpOffers(
        tester,
        initial: _numbers,
        size: size,
        textScale: scale,
        offers: _offers(),
      );
      await _shot(tester, 'numeros-completo-${v.key}', full: true);
    }, skip: skipReview);
  }

  testWidgets('numeros-completo-telemovel-1.3', (tester) async {
    await prepare(tester, const Size(390, 844), 1.3);
    await pumpOffers(
      tester,
      initial: _numbers,
      size: const Size(390, 844),
      textScale: 1.3,
      offers: _offers(),
    );
    await _shot(tester, 'numeros-completo-telemovel-1.3', full: true);
  }, skip: skipReview);

  testWidgets('ficha-bloquear-telemovel-1.3', (tester) async {
    await prepare(tester, const Size(390, 844), 1.3);
    await pumpPage(
      tester,
      const ClientFilePage(clientId: 'c-maria'),
      repo: FakeRequestsRepository(),
      size: const Size(390, 844),
      textScale: 1.3,
    );
    await _tap(tester, find.text(MediatorStatsCopy.blockAction));
    await _shot(tester, 'ficha-bloquear-telemovel-1.3');
  }, skip: skipReview);

  testWidgets('numeros-a-carregar-telemovel', (tester) async {
    await prepare(tester, const Size(390, 844), 1.0);
    final o = _SlowStats();
    o.officeOffers['p1'] = officeOffer(offerId: 'o1', publicRequestId: 'p1');
    await pumpOffers(
      tester,
      initial: _numbers,
      size: const Size(390, 844),
      offers: o,
      settle: false,
    );
    await tester.pump(const Duration(milliseconds: 200));
    // Página inteira sem `pumpAndSettle` (o esqueleto pulsa sem parar).
    var extra = 0.0;
    for (final sc in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      if (sc.position.axis == Axis.vertical &&
          sc.position.maxScrollExtent > extra) {
        extra = sc.position.maxScrollExtent;
      }
    }
    final view = tester.view.physicalSize;
    tester.view.physicalSize = Size(view.width, view.height + extra);
    await tester.pump(const Duration(milliseconds: 200));
    await shoot(tester, 'numeros-a-carregar-telemovel');
    o.release.complete();
    await tester.pumpAndSettle();
  }, skip: skipReview);

  testWidgets('numeros-erro-desktop', (tester) async {
    await prepare(tester, const Size(1280, 800), 1.0);
    final o = _offers()
      ..failNext['officeStats'] = const OfferFailure(OfferFailureKind.unknown);
    await pumpOffers(tester, initial: _numbers, offers: o);
    await _shot(tester, 'numeros-erro-desktop');
  }, skip: skipReview);

  testWidgets('numeros-offline-telemovel', (tester) async {
    await prepare(tester, const Size(390, 844), 1.0);
    final h = await pumpOffers(
      tester,
      initial: _numbers,
      size: const Size(390, 844),
      offers: _offers(),
    );
    h.connectivity.reportNetworkFailure();
    await tester.pumpAndSettle();
    await _shot(tester, 'numeros-offline-telemovel', full: true);
  }, skip: skipReview);

  for (final v in sizes2.entries) {
    final (size, scale) = v.value;

    testWidgets('sino-mediador-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpPage(
        tester,
        const ClientFilePage(clientId: 'c-maria'),
        repo: FakeRequestsRepository(),
        notifications: _mediatorBell(),
        size: size,
        textScale: scale,
        notificationsPage: const MediatorNotificationsPage(),
      );
      await _tap(tester, find.byType(NotificationBell));
      await _shot(tester, 'sino-mediador-${v.key}');
    }, skip: skipReview);

    testWidgets('sino-cliente-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpClient(
        tester,
        requests: FakeRequestsRepository(),
        notifications: _clientBell(),
        size: size,
      );
      await _tap(tester, find.byType(NotificationBell));
      await _shot(tester, 'sino-cliente-${v.key}');
    }, skip: skipReview);

    testWidgets('sino-admin-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      final repo = _repo();
      await pumpAdminPublic(
        tester,
        repo,
        size: size,
        textScale: scale,
        notifications: _adminBell(),
        page: AdminHomePage(repository: repo),
        withRouter: true,
      );
      await _tap(tester, find.byType(NotificationBell));
      await _shot(tester, 'sino-admin-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('admin-plataforma-desktop', (tester) async {
    await prepare(tester, const Size(1280, 800), 1.0);
    final repo = _repo();
    await pumpAdminPublic(tester, repo, page: AdminHomePage(repository: repo));
    await _shot(tester, 'admin-plataforma-desktop');
  }, skip: skipReview);

  testWidgets('admin-sem-permissao-desktop', (tester) async {
    await prepare(tester, const Size(1280, 800), 1.0);
    final repo = _repo();
    repo.failNext['publicOverview'] = const AdminFailure(
      AdminFailureKind.forbidden,
    );
    await pumpAdminPublic(tester, repo);
    await _shot(tester, 'admin-sem-permissao-desktop');
  }, skip: skipReview);

  testWidgets('admin-sem-permissao-mediador-desktop', (tester) async {
    await prepare(tester, const Size(1280, 800), 1.0);
    final repo = _repo();
    repo.failNext['publicOverview'] = const AdminFailure(
      AdminFailureKind.forbidden,
    );
    await pumpAdminPublic(tester, repo, session: mediatorSession);
    await _shot(tester, 'admin-sem-permissao-mediador-desktop');
  }, skip: skipReview);
}
