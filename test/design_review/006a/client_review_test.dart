@Tags(['design-review'])
library;

// Goldens de revisão de design da 006a (tarefa 6, designer), lado do cliente:
// criar conta (e o bloco novo em Entrar), escolher o caminho, formulário,
// pré-visualização, pedido publicado "À espera de ofertas", sem ofertas,
// cancelar, e Os meus pedidos com a secção "Pedidos públicos". Fora da
// regressão:
//   flutter test --tags design-review test/design_review/006a --update-goldens

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/presentation/public_registration_page.dart';
import 'package:promediacao/features/auth/presentation/registration_copy.dart';
import 'package:promediacao/features/public_requests/presentation/public_requests_copy.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/auth/auth_test_helpers.dart';
import '../../features/auth/fake_registration_repository.dart';
import '../../features/consent/consent_test_helpers.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import 'review_fixtures.dart';

// --- Turnstile (externo: representação aproximada, 300 × 65) ---------------

class _Turnstile extends StatefulWidget {
  const _Turnstile({required this.onToken});
  final ValueChanged<String> onToken;
  @override
  State<_Turnstile> createState() => _TurnstileState();
}

class _TurnstileState extends State<_Turnstile> {
  bool done = false;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: GestureDetector(
      onTap: () {
        setState(() => done = true);
        widget.onToken('tok');
      },
      child: Container(
        key: const ValueKey('turnstile'),
        width: 300,
        height: 65,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          border: Border.all(color: const Color(0xFFE0E0E0)),
        ),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.check_box_outline_blank,
              color: done ? const Color(0xFF038127) : const Color(0xFF6D6D6D),
              size: 28,
            ),
            const SizedBox(width: 10),
            Text(
              done ? 'Sucesso!' : 'Confirme que é humano',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(fontSize: 14, color: Color(0xFF232323)),
            ),
            const Spacer(),
            const Text(
              'CLOUDFLARE',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Color(0xFFF38020),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _turnstile(
  BuildContext context, {
  required String siteKey,
  required int generation,
  required ValueChanged<String> onToken,
  required VoidCallback onExpired,
  required VoidCallback onError,
}) => SizedBox(height: 65, child: _Turnstile(onToken: onToken));

Future<void> _pumpRegister(WidgetTester tester, (Size, double) v) async {
  await prepare(tester, v.$1, v.$2);
  tester.view.physicalSize = v.$1;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository();
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    registration: FakeRegistrationRepository(),
  );
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: AppRoutes.register,
      builders: RouteBuilders(
        adminHome: stubRouteBuilders.adminHome,
        mediatorHome: stubRouteBuilders.mediatorHome,
        clientHome: stubRouteBuilders.clientHome,
        consent: stubRouteBuilders.consent,
        register: (c) =>
            const PublicRegistrationPage(turnstileBuilder: _turnstile),
      ),
    ),
  );
  await tester.pumpAndSettle();
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
}

Future<void> _fillRegister(WidgetTester tester) async {
  final fields = find.byType(EditableText);
  await tester.enterText(fields.at(0), 'Joana Rebelo Antunes');
  await tester.enterText(fields.at(1), 'joana.antunes@exemplo.pt');
  await tester.pumpAndSettle();
  final t = find.byKey(const ValueKey('turnstile'));
  await tester.ensureVisible(t);
  await tester.pumpAndSettle();
  await tester.tap(t);
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void _go(WidgetTester tester, String location) =>
    GoRouter.of(tester.element(find.byType(Navigator).first)).go(location);

// --- Pedidos da Maria (005a) para "Os meus pedidos" ----------------------------

FakeRequestsRepository _mariaRequests() {
  final r = FakeRequestsRepository();
  r.mine.addAll([
    MyRequest(
      id: 'r-auto',
      typeCode: 'automovel',
      typeName: 'Automóvel',
      officeId: 'o-ribeira',
      officeName: 'Ribeira Seguros',
      stage: RequestStage.created,
      origin: RequestOrigin.mediador,
      allowPolicyConditions: true,
      createdAt: DateTime.utc(2026, 11, 27, 10, 14),
      documentCount: 2,
      dataCount: 1,
      accessWithdrawn: false,
    ),
  ]);
  return r;
}

ReviewPublicRepo _mariaPublic() {
  final repo = ReviewPublicRepo();
  final porto = summaryOf(autoType, {...joanaAuto, 'district': 'porto'});
  repo.stored['p-3'] = MyPublicRequestDetail(
    request: mine(
      'p-3',
      'Z4N-8QE',
      type: 'multirriscos_habitacao',
      district: 'porto',
      districtLabel: 'Porto',
      status: PublicRequestStatus.cancelled,
      at: DateTime.utc(2026, 11, 24, 9, 12),
      closedAt: DateTime.utc(2026, 11, 25, 18, 3),
    ),
    consentVersion: '2026-12-03',
    summary: summaryOf(homeType, {...homeAnswers, 'district': 'porto'}),
  );
  repo.stored['p-2'] = MyPublicRequestDetail(
    request: mine(
      'p-2',
      'B6W-7LD',
      district: 'porto',
      districtLabel: 'Porto',
      status: PublicRequestStatus.noOffers,
      at: DateTime.utc(2026, 12, 3, 9, 30),
      until: DateTime.utc(2026, 12, 8, 9, 30),
      closedAt: DateTime.utc(2026, 12, 8, 9, 30),
    ),
    consentVersion: '2026-12-03',
    summary: porto,
  );
  repo.stored['p-1'] = MyPublicRequestDetail(
    request: mine('p-1', 'M8T-2HC', district: 'porto', districtLabel: 'Porto'),
    consentVersion: '2026-12-03',
    summary: porto,
  );
  return repo;
}

void main() {
  // --- 1. Criar conta e Entrar ---------------------------------------------

  for (final v in sizes3plus.entries) {
    testWidgets('registo-${v.key}', (tester) async {
      await _pumpRegister(tester, v.value);
      await _fillRegister(tester);
      await growToFullPage(tester);
      await shoot(tester, 'registo-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('registo-enviado-${v.key}', (tester) async {
      await _pumpRegister(tester, v.value);
      await _fillRegister(tester);
      await tapText(tester, RegistrationCopy.submit);
      await scrollToTop(tester);
      await shoot(tester, 'registo-enviado-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes3.entries) {
    testWidgets('entrar-${v.key}', (tester) async {
      await prepare(tester, v.value.$1, v.value.$2);
      await pumpAuthApp(
        tester,
        FakeAuthRepository(),
        width: v.value.$1.width,
        height: v.value.$1.height,
        location: AppRoutes.entry,
      );
      await growToFullPage(tester);
      await shoot(tester, 'entrar-${v.key}');
    }, skip: skipReview);
  }

  // --- 2. Escolher o caminho -------------------------------------------------

  for (final v in sizes3plus.entries) {
    testWidgets('novo-pedido-${v.key}', (tester) async {
      await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: ReviewPublicRepo(),
        clientRequests: mariaOffices(),
        location: AppRoutes.clientRequestChoice,
      );
      await growToFullPage(tester);
      await shoot(tester, 'novo-pedido-${v.key}');
    }, skip: skipReview);
  }

  // --- 3. Formulário ---------------------------------------------------------

  for (final v in sizes3plus.entries) {
    testWidgets('formulario-${v.key}', (tester) async {
      final s = await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: ReviewPublicRepo(),
        clientRequests: mariaOffices(),
      );
      await putDraft(s, autoType, joanaAuto);
      _go(tester, AppRoutes.clientPublicRequestFormFor(fromChoice: true));
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'formulario-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('formulario-casa-${v.key}', (tester) async {
      final s = await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: ReviewPublicRepo(),
        clientRequests: mariaOffices(),
      );
      await putDraft(s, homeType, homeAnswers);
      _go(tester, AppRoutes.clientPublicRequestFormFor(fromChoice: true));
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'formulario-casa-${v.key}');
    }, skip: skipReview);

    testWidgets('formulario-inicio-${v.key}', (tester) async {
      await pumpClient006(
        tester,
        session: joana(),
        variant: v.value,
        publicRequests: ReviewPublicRepo(),
        consent: FakeConsentRepository(grants: const []),
        clientRequests: FakeClientRequestsRepository(offices: const []),
        location: AppRoutes.clientPublicRequestForm,
      );
      await shoot(tester, 'formulario-inicio-${v.key}');
    }, skip: skipReview);

    testWidgets('formulario-incompleto-${v.key}', (tester) async {
      final s = await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: ReviewPublicRepo(),
        clientRequests: mariaOffices(),
      );
      await putDraft(
        s,
        autoType,
        Map.of(joanaAuto)
          ..remove('plate_year')
          ..remove('fuel'),
      );
      _go(tester, AppRoutes.clientPublicRequestFormFor(fromChoice: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text(PublicRequestsCopy.viewSummary).last);
      await tester.pumpAndSettle();
      await shoot(tester, 'formulario-incompleto-${v.key}');
    }, skip: skipReview);
  }

  // --- 4. Pré-visualização ---------------------------------------------------

  Future<AppServices> openPreview(
    WidgetTester tester,
    (Size, double) v, {
    ReviewPublicRepo? repo,
    PublicRequestType? type,
    Map<String, String>? answers,
  }) async {
    final s = await pumpClient006(
      tester,
      session: joana(),
      variant: v,
      publicRequests: repo ?? ReviewPublicRepo(),
      consent: FakeConsentRepository(grants: const []),
      clientRequests: FakeClientRequestsRepository(offices: const []),
    );
    await putDraft(s, type ?? autoType, answers ?? joanaAuto, submitted: true);
    _go(tester, AppRoutes.clientPublicRequestPreview);
    await tester.pumpAndSettle();
    return s;
  }

  for (final v in sizes3plus.entries) {
    testWidgets('previa-${v.key}', (tester) async {
      await openPreview(tester, v.value);
      await growToFullPage(tester);
      await shoot(tester, 'previa-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('previa-casa-${v.key}', (tester) async {
      await openPreview(tester, v.value, type: homeType, answers: homeAnswers);
      await growToFullPage(tester);
      await shoot(tester, 'previa-casa-${v.key}');
    }, skip: skipReview);

    testWidgets('previa-a-publicar-${v.key}', (tester) async {
      final repo = ReviewPublicRepo();
      await openPreview(tester, v.value, repo: repo);
      final gate = repo.gate = Completer<void>();
      releaseAtEnd(gate);
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await pumpFrames(tester);
      await shoot(tester, 'previa-a-publicar-${v.key}');
      gate.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);

    testWidgets('previa-erro-publicar-${v.key}', (tester) async {
      final repo = ReviewPublicRepo();
      await openPreview(tester, v.value, repo: repo);
      repo.failNext['publish'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      await shoot(tester, 'previa-erro-publicar-${v.key}');
    }, skip: skipReview);
  }

  // --- 5. Pedido público -----------------------------------------------------

  for (final v in sizes3plus.entries) {
    testWidgets('pedido-publicado-${v.key}', (tester) async {
      await openPreview(tester, v.value);
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'pedido-publicado-${v.key}');
    }, skip: skipReview);
  }

  for (final v in sizes2.entries) {
    testWidgets('pedido-sem-ofertas-${v.key}', (tester) async {
      await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: _mariaPublic(),
        clientRequests: mariaOffices(),
        location: AppRoutes.clientPublicRequest('p-2'),
      );
      await growToFullPage(tester);
      await shoot(tester, 'pedido-sem-ofertas-${v.key}');
    }, skip: skipReview);

    testWidgets('pedido-cancelar-${v.key}', (tester) async {
      await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: _mariaPublic(),
        clientRequests: mariaOffices(),
        location: AppRoutes.clientPublicRequest('p-1'),
      );
      await tapText(tester, PublicRequestsCopy.cancelRequest);
      await shoot(tester, 'pedido-cancelar-${v.key}');
    }, skip: skipReview);
  }

  // --- 6. Os meus pedidos ----------------------------------------------------

  for (final v in sizes3plus.entries) {
    testWidgets('meus-pedidos-${v.key}', (tester) async {
      await pumpClient006(
        tester,
        session: maria(),
        variant: v.value,
        publicRequests: _mariaPublic(),
        clientRequests: mariaOffices(),
        requests: _mariaRequests(),
      );
      await growToFullPage(tester);
      await shoot(tester, 'meus-pedidos-${v.key}');
    }, skip: skipReview);
  }

  testWidgets('meus-pedidos-vazio-telemovel', (tester) async {
    await pumpClient006(
      tester,
      session: joana(),
      variant: sizes3['telemovel']!,
      publicRequests: ReviewPublicRepo(),
      consent: FakeConsentRepository(grants: const []),
      clientRequests: FakeClientRequestsRepository(offices: const []),
    );
    await growToFullPage(tester);
    await shoot(tester, 'meus-pedidos-vazio-telemovel');
  }, skip: skipReview);
}
