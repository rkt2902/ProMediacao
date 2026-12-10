@Tags(['design-review'])
library;

// Goldens de revisão de design da 006a (tarefa 6, designer), lado do
// mediador: linha "Pedidos públicos" da conta (desligado e ligado, com a
// entrada por baixo da cabeça), a adesão, a lista, o resumo e o sino. Fora
// da regressão:
//   flutter test --tags design-review test/design_review/006a --update-goldens

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/mediator/presentation/mediator_home_page.dart';
import 'package:promediacao/features/mediator/presentation/public_requests_copy.dart';
import 'package:promediacao/features/notifications/domain/notification_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/mediator/application/fake_review_repositories.dart';
import '../../features/mediator/mediator_screens_test.dart'
    show FakeMediatorRepository, fixtures;
import '../../features/mediator/request_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_offers_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import 'review_fixtures.dart';

/// P1.1: muda para `false` depois da correção da folha lateral.
const _sheetBroken = false;

DateTime _now() => DateTime(2026, 12, 3, 11, 5);

const _off = OfficePublicSettings(officeId: 'o-ribeira');

const _on = OfficePublicSettings(
  officeId: 'o-ribeira',
  enabled: true,
  officeDistrict: 'porto',
  officeDistrictLabel: 'Porto',
  asfNumber: '407285113',
  typeCodes: ['automovel', 'multirriscos_habitacao'],
  districts: ['braga', 'porto', 'viana_do_castelo'],
  termsVersion: '2026-12-03',
  termsCurrentVersion: '2026-12-03',
  termsOutdated: false,
);

MediatorPublicRequest _req(
  String ref,
  PublicRequestType type,
  Map<String, String> answers,
  String district,
  String districtLabel,
  int daysAgo, {
  int offers = 0,
}) => MediatorPublicRequest(
  id: ref,
  ref: ref,
  typeCode: type.code,
  typeName: type.name,
  district: district,
  districtLabel: districtLabel,
  summary: summaryOf(type, {
    ...answers,
    'district': district,
  }, withMarks: false),
  publishedDaysAgo: daysAgo,
  offersCount: offers,
  offersMax: 3,
  offersUntil: DateTime(2026, 12, 8 - daysAgo),
);

/// 6 pedidos abertos nos tipos e distritos da Ana (mais recentes primeiro).
List<MediatorPublicRequest> _items() => [
  _req('7KQ-4M2', autoType, joanaAuto, 'braga', 'Braga', 0),
  _req(
    'R3P-9XA',
    homeType,
    {
      ...homeAnswers,
      'zone': 'urbana',
      'property_type': 'apartamento',
      'area': '75_100',
      'tenure': 'arrendatario',
      'age': '25_29',
    }..remove('building_capital'),
    'porto',
    'Porto',
    0,
  ),
  _req(
    'M8T-2HC',
    autoType,
    {
      ...joanaAuto,
      'vehicle': 'renault_clio',
      'plate_year': '2015_2016',
      'fuel': 'gasoleo',
      'cover': 'rc',
      'age': '18_24',
      'licence_years': '2_4',
    },
    'porto',
    'Porto',
    1,
    offers: 1,
  ),
  _req(
    'B6W-7LD',
    autoType,
    {...joanaAuto, 'vehicle': 'vw_golf', 'fuel': 'gasolina', 'age': '40_49'},
    'viana_do_castelo',
    'Viana do Castelo',
    2,
    offers: 2,
  ),
  _req('Z4N-8QE', homeType, homeAnswers, 'braga', 'Braga', 3),
  _req(
    'H2V-5JR',
    autoType,
    {...joanaAuto, 'vehicle': 'peugeot_2008', 'cover': 'todos_riscos'},
    'braga',
    'Braga',
    4,
    offers: 3,
  ),
];

AppNotification _note(
  String id,
  String title,
  DateTime at, {
  bool read = false,
}) => AppNotification(
  id: id,
  kind: 'pedido_publico',
  title: title,
  isRead: read,
  createdAt: at,
  objectType: 'public_request',
  objectId: '7KQ-4M2',
);

Future<void> _pump(
  WidgetTester tester,
  (Size, double) v, {
  OfficePublicSettings settings = _on,
  String location = AppRoutes.mediator,
  List<AppNotification>? notes,
}) async {
  await prepare(tester, v.$1, v.$2);
  tester.view.physicalSize = v.$1;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final public = ReviewPublicRepo()
    ..settingsValue = settings
    ..openCountValue = 6
    ..mediatorItems = _items();
  final auth = FakeAuthRepository(session: mediatorSession);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    requests: FakeRequestsRepository(),
    notifications: FakeNotificationsRepository(notes),
    mediatorProfile: FakeMediatorProfileRepository(),
    insurerRules: FakeInsurerRulesRepository(),
    officePublicRequests: public,
    officeOffers: FakeOffersRepository(),
  );
  final mediatorRepo = FakeMediatorRepository(_now, fixtures())
    ..countWorks = true;
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: location,
      builders: RouteBuilders(
        mediatorHome: (c) =>
            MediatorHomePage(repository: mediatorRepo, now: _now),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
}

void main() {
  // --- 7. Linha da conta e adesão --------------------------------------------

  for (final v in sizes3.entries) {
    testWidgets('mediador-clientes-desligado-${v.key}', (tester) async {
      await _pump(tester, v.value, settings: _off);
      await growToFullPage(tester);
      await shoot(tester, 'mediador-clientes-desligado-${v.key}');
    }, skip: skipReview);

    // Em médio e largo a folha lateral parte em debug (P1.1 do polimento:
    // `scopesRoute` sem `explicitChildNodes`). Volta quando for corrigida.
    testWidgets('mediador-adesao-${v.key}', (tester) async {
      await _pump(tester, v.value, settings: _off);
      await tapText(tester, MediatorPublicCopy.accountReceive);
      await growToFullPage(tester);
      await shoot(tester, 'mediador-adesao-${v.key}');
    }, skip: skipReview || (v.key != 'telemovel' && _sheetBroken));

    testWidgets('mediador-clientes-ligado-${v.key}', (tester) async {
      await _pump(tester, v.value);
      await growToFullPage(tester);
      await shoot(tester, 'mediador-clientes-ligado-${v.key}');
    }, skip: skipReview);

    // --- 8. Lista e resumo -------------------------------------------------

    testWidgets('mediador-lista-${v.key}', (tester) async {
      await _pump(tester, v.value, location: AppRoutes.mediatorPublicRequests);
      await growToFullPage(tester);
      await shoot(tester, 'mediador-lista-${v.key}');
    }, skip: skipReview);

    testWidgets('mediador-resumo-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        location: AppRoutes.mediatorPublicRequest('7KQ-4M2'),
      );
      await growToFullPage(tester);
      await shoot(tester, 'mediador-resumo-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('mediador-resumo-telemovel-1.3', (tester) async {
    await _pump(tester, (
      const Size(390, 844),
      1.3,
    ), location: AppRoutes.mediatorPublicRequest('7KQ-4M2'));
    await growToFullPage(tester);
    await shoot(tester, 'mediador-resumo-telemovel-1.3');
  }, skip: skipReview);

  // --- Sino ----------------------------------------------------------------

  for (final v in sizes2.entries) {
    testWidgets('mediador-sino-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        notes: [
          _note(
            'n1',
            'Novo pedido público: Automóvel, Braga',
            DateTime(2026, 12, 3, 10, 41),
          ),
          _note(
            'n2',
            'Novo pedido público: Multirriscos Habitação, Porto',
            DateTime(2026, 12, 3, 9, 2),
          ),
          _note(
            'n3',
            'Novo pedido público: Automóvel, Viana do Castelo',
            DateTime(2026, 12, 1, 16, 20),
            read: true,
          ),
        ],
      );
      await tester.tap(find.byType(NotificationBell));
      await tester.pumpAndSettle();
      await shoot(tester, 'mediador-sino-${v.key}');
    }, skip: skipReview);
  }
}
