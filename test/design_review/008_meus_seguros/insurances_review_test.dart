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
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/insurances/application/fake_insurances_repository.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_public_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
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

Future<void> _pump(
  WidgetTester tester,
  Size size,
  String location,
  FakeInsurancesRepository repo,
) async {
  await prepare(tester, size, 1.0);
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
        requests: FakeRequestsRepository(),
        publicRequests: FakePublicRequestsRepository(),
        clientRequests: FakeClientRequestsRepository(),
        insurancesRepo: repo,
      ),
      initialLocation: location,
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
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
}
