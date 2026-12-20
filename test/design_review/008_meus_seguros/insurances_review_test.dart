@Tags(['design-review'])
library;

// Goldens de revisão de design da 008 (F2): lista, vazio, detalhe, "Data a
// atualizar" e formulário, nos três tamanhos. Os nomes seguem os renders de
// `docs/features/008-meus-seguros/renders/`. Fora da regressão:
//   flutter test --tags design-review test/design_review/008_meus_seguros --update-goldens

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/insurances/application/fake_insurances_repository.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_public_requests_repository.dart'
    show FakePublicRequestsRepository, myRequest;
import '../../features/requests/fake_requests_repository.dart'
    show FakeRequestsRepository;
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import '../005_pedidos_cliente/review_fixtures.dart'
    show prepare, shoot, growToFullPage, skipReview;

const _sizes = <String, Size>{
  'telemovel': Size(390, 844),
  'tablet': Size(768, 1024),
  'desktop': Size(1280, 800),
};

FakeInsurancesRepository _full() {
  final r = FakeInsurancesRepository();
  final t = r.today;
  r.sample(
    id: 'auto',
    renewal: t.add(const Duration(days: 24)),
    premiumCents: 48000,
  );
  r.sample(
    id: 'pets',
    typeCode: 'pets',
    insurer: 'ageas',
    renewal: t.add(const Duration(days: 52)),
  );
  r.sample(
    id: 'saude',
    typeCode: 'saude',
    insurer: 'medis',
    renewal: t.add(const Duration(days: 220)),
  );
  r.sample(
    id: 'vida',
    typeCode: 'vida',
    insurer: 'allianz',
    renewal: t.subtract(const Duration(days: 12)),
  );
  return r;
}

/// Cinco seguros (P18): um "Acidentes de Trabalho" com "Outra" longa, um com
/// a data passada e datas de registo e alteração para o pé do detalhe.
FakeInsurancesRepository _five() {
  final r = FakeInsurancesRepository();
  final t = r.today;
  r.sample(
    id: 'auto',
    renewal: t.add(const Duration(days: 24)),
    premiumCents: 48000,
    note: 'Carro da família, renovação com desconto de fidelização.',
    createdAt: DateTime(2026, 11, 12, 10),
    updatedAt: DateTime(2026, 12, 2, 18),
  );
  r.sample(
    id: 'acidentes',
    typeCode: 'acidentes_trabalho',
    insurer: 'outra',
    insurerOther: 'Companhia de Seguros do Bairro Alto e Arredores, S.A.',
    renewal: t.add(const Duration(days: 40)),
  );
  r.sample(
    id: 'pets',
    typeCode: 'pets',
    insurer: 'ageas',
    renewal: t.add(const Duration(days: 220)),
  );
  r.sample(
    id: 'vida',
    typeCode: 'vida',
    insurer: 'allianz',
    renewal: t.subtract(const Duration(days: 12)),
  );
  r.sample(
    id: 'saude',
    typeCode: 'saude',
    insurer: 'medis',
    renewal: t.add(const Duration(days: 300)),
  );
  return r;
}

FakeRequestsRepository _withOfficeRequest() =>
    FakeRequestsRepository()
      ..mine.add(
        MyRequest(
          id: 'r1',
          typeCode: 'automovel',
          typeName: 'Automóvel',
          officeId: 'o-ribeira',
          officeName: 'Ribeira Seguros',
          stage: RequestStage.values.first,
          origin: RequestOrigin.cliente,
          allowPolicyConditions: false,
          createdAt: DateTime(2026, 11, 20),
          documentCount: 0,
          dataCount: 0,
          accessWithdrawn: false,
        ),
      );

FakePublicRequestsRepository _withPublicRequest() {
  final p = FakePublicRequestsRepository();
  p.stored['p1'] = MyPublicRequestDetail(
    request: myRequest('p1'),
    consentVersion: 'v1',
    summary: const [],
  );
  return p;
}

Future<AppConnectivity> _pump(
  WidgetTester tester,
  Size size,
  String location,
  FakeInsurancesRepository repo, {
  double scale = 1.0,
  bool offline = false,
  FakeRequestsRepository? requests,
  FakePublicRequestsRepository? publicRequests,
}) async {
  await prepare(tester, size, scale);
  final connectivity = AppConnectivity();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProMediacaoApp(
      services: AppServices(
        auth: FakeAuthRepository(
          session: const AppSession(
            userId: 'u-cliente',
            role: AppRole.cliente,
            email: 'maria.figueiredo@exemplo.pt',
            method: SignInMethod.password,
          ),
        ),
        prompts: MemoryPasswordPromptStore(),
        notifications: FakeNotificationsRepository(),
        connectivity: connectivity,
        requests: requests ?? FakeRequestsRepository(),
        publicRequests: publicRequests ?? FakePublicRequestsRepository(),
        clientRequests: FakeClientRequestsRepository(),
        insurancesRepo: repo,
      ),
      initialLocation: location,
    ),
  );
  await tester.pumpAndSettle();
  if (offline) {
    connectivity.reportNetworkFailure();
    await tester.pumpAndSettle();
  }
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return connectivity;
}

void main() {
  for (final v in _sizes.entries) {
    testWidgets('lista-${v.key}', (tester) async {
      await _pump(tester, v.value, AppRoutes.clientInsurances, _full());
      await shoot(tester, 'lista-${v.key}');
    }, skip: skipReview);

    testWidgets('lista-vazio-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        AppRoutes.clientInsurances,
        FakeInsurancesRepository(),
      );
      await shoot(tester, 'lista-vazio-${v.key}');
    }, skip: skipReview);

    testWidgets('detalhe-${v.key}', (tester) async {
      await _pump(tester, v.value, AppRoutes.clientInsurance('auto'), _full());
      await shoot(tester, 'detalhe-${v.key}');
    }, skip: skipReview);

    testWidgets('detalhe-data-a-atualizar-${v.key}', (tester) async {
      await _pump(tester, v.value, AppRoutes.clientInsurance('vida'), _full());
      await shoot(tester, 'detalhe-data-a-atualizar-${v.key}');
    }, skip: skipReview);

    testWidgets('form-novo-${v.key}', (tester) async {
      await _pump(tester, v.value, AppRoutes.clientNewInsurance, _full());
      await growToFullPage(tester);
      await shoot(tester, 'form-novo-${v.key}');
    }, skip: skipReview);
  }
  // P18: cobertura do polimento (página inteira, 1.3, 320, limite, offline,
  // pedidos do mesmo tipo, lista da seguradora, atalho, erros).
  for (final v in const ['telemovel', 'desktop']) {
    final size = _sizes[v]!;
    testWidgets('lista-completo-$v', (tester) async {
      await _pump(tester, size, AppRoutes.clientInsurances, _five());
      await growToFullPage(tester);
      await shoot(tester, 'lista-completo-$v');
    }, skip: skipReview);

    testWidgets('lista-completo-$v-1.3', (tester) async {
      await _pump(
        tester,
        size,
        AppRoutes.clientInsurances,
        _five(),
        scale: 1.3,
      );
      await growToFullPage(tester);
      await shoot(tester, 'lista-completo-$v-1.3');
    }, skip: skipReview);

    testWidgets('detalhe-pedidos-completo-$v', (tester) async {
      await _pump(
        tester,
        size,
        AppRoutes.clientInsurance('auto'),
        _five(),
        requests: _withOfficeRequest(),
        publicRequests: _withPublicRequest(),
      );
      await growToFullPage(tester);
      await shoot(tester, 'detalhe-pedidos-completo-$v');
    }, skip: skipReview);

    testWidgets('detalhe-renovacao-$v-1.3', (tester) async {
      await _pump(
        tester,
        size,
        AppRoutes.clientInsurance('auto'),
        _five(),
        scale: 1.3,
        requests: _withOfficeRequest(),
      );
      await growToFullPage(tester);
      await shoot(tester, 'detalhe-renovacao-$v-1.3');
    }, skip: skipReview);

    testWidgets('form-escolher-seguradora-$v', (tester) async {
      await _pump(tester, size, AppRoutes.clientNewInsurance, _five());
      await tester.tap(find.text('Escolher').last);
      await tester.pumpAndSettle();
      await shoot(tester, 'form-escolher-seguradora-$v');
    }, skip: skipReview);

    testWidgets('form-novo-$v-1.3', (tester) async {
      await _pump(
        tester,
        size,
        AppRoutes.clientNewInsurance,
        _five(),
        scale: 1.3,
      );
      await growToFullPage(tester);
      await shoot(tester, 'form-novo-$v-1.3');
    }, skip: skipReview);
  }

  testWidgets('lista-completo-320', (tester) async {
    await _pump(
      tester,
      const Size(320, 640),
      AppRoutes.clientInsurances,
      _five(),
    );
    await growToFullPage(tester);
    await shoot(tester, 'lista-completo-320');
  }, skip: skipReview);

  testWidgets('lista-limite-desktop', (tester) async {
    final r = FakeInsurancesRepository();
    for (var k = 0; k < 30; k++) {
      r.sample(
        id: 's$k',
        typeCode: k.isEven ? 'automovel' : 'pets',
        renewal: r.today.add(Duration(days: 5 + k * 9)),
      );
    }
    await _pump(tester, _sizes['desktop']!, AppRoutes.clientInsurances, r);
    await shoot(tester, 'lista-limite-desktop');
  }, skip: skipReview);

  testWidgets('lista-offline-desktop', (tester) async {
    await _pump(
      tester,
      _sizes['desktop']!,
      AppRoutes.clientInsurances,
      _five(),
      offline: true,
    );
    await shoot(tester, 'lista-offline-desktop');
  }, skip: skipReview);

  testWidgets('detalhe-offline-desktop', (tester) async {
    await _pump(
      tester,
      _sizes['desktop']!,
      AppRoutes.clientInsurance('auto'),
      _five(),
      offline: true,
    );
    await shoot(tester, 'detalhe-offline-desktop');
  }, skip: skipReview);

  testWidgets('form-atalho-completo-telemovel', (tester) async {
    await _pump(
      tester,
      _sizes['telemovel']!,
      '${AppRoutes.clientNewInsurance}?tipo=automovel&seguradora=fidelidade',
      _five(),
    );
    await growToFullPage(tester);
    await shoot(tester, 'form-atalho-completo-telemovel');
  }, skip: skipReview);

  testWidgets('form-erros-completo-telemovel', (tester) async {
    await _pump(
      tester,
      _sizes['telemovel']!,
      AppRoutes.clientNewInsurance,
      _five(),
    );
    await growToFullPage(tester);
    await tester.tap(find.text('Guardar').last);
    await tester.pumpAndSettle();
    await growToFullPage(tester);
    await shoot(tester, 'form-erros-completo-telemovel');
  }, skip: skipReview);
}
