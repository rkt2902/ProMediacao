// 008 F2: ecrãs de "Os meus seguros" (lista, detalhe, apagar, formulário) e
// o atalho "Já tenho este seguro", com o repositório falso da F1.
import 'package:promediacao/app/route_builders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/core/widgets/date_triple.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:promediacao/features/insurances/presentation/insurance_form_page.dart';
import 'package:promediacao/features/insurances/presentation/insurance_row.dart';
import 'package:promediacao/features/insurances/presentation/insurance_shortcut.dart';
import 'package:promediacao/features/insurances/presentation/insurances_copy.dart';

import '../../auth/auth_test_helpers.dart';
import '../../notifications/fake_notifications_repository.dart';
import '../../requests/fake_client_requests_repository.dart';
import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart';
import '../application/fake_insurances_repository.dart';

Future<GoRouter> _pump(
  WidgetTester tester,
  String location,
  FakeInsurancesRepository repo, {
  Size size = const Size(390, 844),
}) async {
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
            email: 'cliente@exemplo.pt',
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
  return GoRouter.of(tester.element(find.byType(Navigator).first));
}

void main() {
  late FakeInsurancesRepository repo;

  setUp(() {
    repo = FakeInsurancesRepository();
  });

  testWidgets('lista vazia diz o que fazer', (tester) async {
    await _pump(tester, AppRoutes.clientInsurances, repo);
    expect(find.text(InsurancesCopy.emptyTitle), findsOneWidget);
    expect(find.text(InsurancesCopy.add), findsWidgets);
  });

  testWidgets('lista agrupa por janela de renovação', (tester) async {
    final today = repo.today;
    repo.sample(id: 'a', renewal: today.add(const Duration(days: 20)));
    repo.sample(
      id: 'b',
      typeCode: 'pets',
      renewal: today.add(const Duration(days: 200)),
    );
    repo.sample(
      id: 'c',
      typeCode: 'saude',
      insurer: 'medis',
      renewal: today.subtract(const Duration(days: 5)),
    );
    await _pump(tester, AppRoutes.clientInsurances, repo);
    expect(find.text(InsurancesCopy.groupSoon), findsOneWidget);
    expect(find.text(InsurancesCopy.groupLater), findsOneWidget);
    expect(find.text(InsurancesCopy.groupToUpdate), findsOneWidget);
  });

  testWidgets('detalhe: "Apagar" pede confirmação e apaga', (tester) async {
    repo.sample(id: 'a', renewal: repo.today.add(const Duration(days: 20)));
    await _pump(tester, AppRoutes.clientInsurance('a'), repo);
    expect(find.text(InsurancesCopy.editAction), findsWidgets);
    await tester.tap(find.text(InsurancesCopy.deleteAction).first);
    await tester.pumpAndSettle();
    expect(find.text(InsurancesCopy.deleteTitle), findsOneWidget);
    await tester.tap(find.text(InsurancesCopy.deleteAction).last);
    await tester.pumpAndSettle();
    expect(repo.count, 0);
  });

  testWidgets('detalhe de seguro inexistente volta à lista', (tester) async {
    await _pump(tester, AppRoutes.clientInsurance('nao-existe'), repo);
    expect(find.text(InsurancesCopy.gone), findsOneWidget);
  });

  testWidgets('formulário novo sem dados mostra erros no sítio', (
    tester,
  ) async {
    await _pump(tester, AppRoutes.clientNewInsurance, repo);
    await tester.ensureVisible(find.text(InsurancesCopy.save).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(InsurancesCopy.save).last);
    await tester.pumpAndSettle();
    expect(repo.createKeys, isEmpty);
    expect(find.text('Escolha o tipo de seguro.'), findsWidgets);
  });

  testWidgets('telemóvel: guardar volta à lista e leva a linha nova à vista '
      'em realce (BUG-4)', (tester) async {
    for (var k = 0; k < 12; k++) {
      repo.sample(
        id: 's$k',
        typeCode: k.isEven ? 'automovel' : 'pets',
        renewal: repo.today.add(Duration(days: 5 + k * 7)),
      );
    }
    // Aberto direto no formulário (link, atalho): a lista por baixo nunca
    // foi desenhada.
    final router = await _pump(
      tester,
      AppRoutes.clientNewInsuranceFor(typeCode: 'pets', insurer: 'ageas'),
      repo,
    );
    final date = find.descendant(
      of: find.byType(DateTriple),
      matching: find.byType(TextField),
    );
    // A mais distante: fica no fim da lista, fora do ecrã.
    await tester.enterText(date.at(0), '3');
    await tester.enterText(date.at(1), '2');
    await tester.enterText(date.at(2), '${repo.today.year + 2}');
    await tester.pumpAndSettle();
    final save = find.text(InsurancesCopy.save).last;
    await tester.ensureVisible(save);
    await tester.pumpAndSettle();
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(
      router.routerDelegate.currentConfiguration.uri.toString(),
      AppRoutes.clientInsurances,
    );
    expect(tester.takeException(), isNull);
    final saved = find.byWidgetPredicate(
      (w) => w is InsuranceRow && w.highlight,
    );
    expect(saved, findsOneWidget);
    expect(saved.hitTestable(), findsOneWidget);
  });

  testWidgets('tablet: o detalhe abre numa folha sobre a lista', (
    tester,
  ) async {
    repo.sample(id: 'a', renewal: repo.today.add(const Duration(days: 20)));
    await _pump(
      tester,
      AppRoutes.clientInsurance('a'),
      repo,
      size: const Size(1024, 768),
    );
    expect(find.text(InsurancesCopy.title), findsWidgets);
    expect(find.text(InsurancesCopy.editAction), findsWidgets);
  });

  group('atalho "Já tenho este seguro"', () {
    Future<void> pumpShortcut(
      WidgetTester tester, {
      InsuranceShortcut shortcut = const InsuranceShortcut(
        typeCode: 'automovel',
        insurer: 'fidelidade',
      ),
    }) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProMediacaoApp(
          services: AppServices(
            auth: FakeAuthRepository(
              session: const AppSession(
                userId: 'u-cliente',
                role: AppRole.cliente,
                email: 'cliente@exemplo.pt',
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
          initialLocation: AppRoutes.clientInsurances,
          builders: RouteBuilders(
            clientInsurances: (c) => Scaffold(body: shortcut),
            clientNewInsurance: (c, a) =>
                Text('novo: ${a.typeCode} ${a.insurer}'),
            clientInsurance: (c, id) => Text('seguro: $id'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
    }

    testWidgets('sem seguro igual abre o formulário preenchido', (
      tester,
    ) async {
      await pumpShortcut(tester);
      expect(find.text(InsurancesCopy.shortcutText), findsOneWidget);
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      expect(find.text('novo: automovel fidelidade'), findsOneWidget);
    });

    testWidgets('com seguro igual pergunta e abre o existente', (tester) async {
      repo.sample(id: 'a', renewal: repo.today.add(const Duration(days: 20)));
      await pumpShortcut(tester);
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      expect(find.text(InsurancesCopy.existsTitle), findsOneWidget);
      expect(find.text(InsurancesCopy.existsRegisterOther), findsOneWidget);
      await tester.tap(find.text(InsurancesCopy.existsOpen));
      await tester.pumpAndSettle();
      expect(find.text('seguro: a'), findsOneWidget);
    });

    testWidgets('"Registar outro" abre o formulário', (tester) async {
      repo.sample(id: 'a', renewal: repo.today.add(const Duration(days: 20)));
      await pumpShortcut(tester);
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      await tester.tap(find.text(InsurancesCopy.existsRegisterOther));
      await tester.pumpAndSettle();
      expect(find.text('novo: automovel fidelidade'), findsOneWidget);
    });

    testWidgets('BUG-3: "Outra" com nome só pergunta por um seguro com esse '
        'nome', (tester) async {
      repo.sample(
        id: 'bairro',
        insurer: otherInsurerCode,
        insurerOther: 'Seguros do Bairro',
        renewal: repo.today.add(const Duration(days: 20)),
      );
      repo.sample(
        id: 'mutua',
        insurer: otherInsurerCode,
        insurerOther: 'Mútua dos Pescadores',
        renewal: repo.today.add(const Duration(days: 30)),
      );
      await pumpShortcut(
        tester,
        shortcut: const InsuranceShortcut(
          typeCode: 'automovel',
          insurer: otherInsurerCode,
          insurerOther: '  Mútua   dos Pescadores ',
        ),
      );
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      expect(find.text(InsurancesCopy.existsTitle), findsOneWidget);
      await tester.tap(find.text(InsurancesCopy.existsOpen));
      await tester.pumpAndSettle();
      expect(find.text('seguro: mutua'), findsOneWidget);
    });

    testWidgets('BUG-3: "Outra" sem nome não pergunta por qualquer "Outra"', (
      tester,
    ) async {
      repo.sample(
        id: 'bairro',
        insurer: otherInsurerCode,
        insurerOther: 'Seguros do Bairro',
        renewal: repo.today.add(const Duration(days: 20)),
      );
      await pumpShortcut(
        tester,
        shortcut: const InsuranceShortcut(
          typeCode: 'automovel',
          insurer: otherInsurerCode,
        ),
      );
      await tester.tap(find.text(InsurancesCopy.shortcutAction));
      await tester.pumpAndSettle();
      expect(find.text(InsurancesCopy.existsTitle), findsNothing);
      expect(find.text('novo: automovel outra'), findsOneWidget);
      expect(repo.calls, isNot(contains('find')));
    });

    testWidgets('BUG-3: o formulário abre com "Outra" e o nome da oferta', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProMediacaoApp(
          services: AppServices(
            auth: FakeAuthRepository(
              session: const AppSession(
                userId: 'u-cliente',
                role: AppRole.cliente,
                email: 'cliente@exemplo.pt',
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
          initialLocation: AppRoutes.clientNewInsurance,
          builders: RouteBuilders(
            clientNewInsurance: (c, a) => const InsuranceFormPage(
              typeCode: 'automovel',
              insurer: otherInsurerCode,
              insurerOther: 'Seguros do Bairro',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
      final field = find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'Seguros do Bairro',
      );
      expect(field, findsOneWidget);
    });
  });
}
