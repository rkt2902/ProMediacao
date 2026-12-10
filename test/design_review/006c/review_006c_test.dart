@Tags(['design-review'])
library;

// Goldens de revisão de design da 006c2 (flutter-dev): a página admin
// "Pedidos públicos" (mercado, fusível, vazio, suspender, reativar), "Números
// do escritório" em "As minhas ofertas" e "Bloquear cliente" na ficha. Nomes
// no padrão de `docs/features/006-pedido-publico/renders/006c/`. Fora da
// regressão:
//   flutter test --tags design-review test/design_review/006c --update-goldens

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/admin/domain/admin_public_models.dart';
import 'package:promediacao/features/mediator/presentation/client_file_page.dart';
import 'package:promediacao/features/mediator/presentation/stats_copy.dart';
import 'package:promediacao/features/requests/domain/office_stats_models.dart';

import '../../features/admin/admin_public_fixtures.dart';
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

void main() {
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

    testWidgets('numeros-completo-${v.key}', (tester) async {
      await prepare(tester, size, scale);
      await pumpOffers(
        tester,
        initial: '/mediador/pedidos-publicos?secao=as-minhas-ofertas',
        size: size,
        textScale: scale,
        offers: _offers(),
      );
      await _shot(tester, 'numeros-completo-${v.key}', full: true);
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
