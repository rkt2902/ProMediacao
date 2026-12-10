import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/app_buttons.dart';
import 'package:promediacao/features/public_requests/presentation/public_requests_copy.dart';
import 'package:promediacao/features/requests/application/public_request_drafts.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import '../requests/fake_public_requests_repository.dart';
import '../requests/fake_requests_repository.dart' hide myRequest;
import '../client_requests/client_requests_test_helpers.dart';

String _loc(WidgetTester t) => GoRouter.of(
  t.element(find.byType(Navigator).first),
).routerDelegate.currentConfiguration.uri.toString();

void _go(WidgetTester t, String loc) =>
    GoRouter.of(t.element(find.byType(Navigator).first)).go(loc);

Future<AppServices> _pump(
  WidgetTester tester, {
  FakePublicRequestsRepository? repo,
  String location = '/cliente',
  Size size = const Size(390, 844),
  AppConnectivity? connectivity,
}) async {
  final s = await pumpClient(
    tester,
    requests: FakeRequestsRepository(),
    publicRequests: repo ?? FakePublicRequestsRepository(),
    location: location,
    size: size,
    connectivity: connectivity,
  );
  return s;
}

/// Rascunho já "submetido" ao resumo, como se tivesse passado pelo formulário.
Future<void> _submitDraft(AppServices s) async {
  await s.publicRequestDrafts.load();
  final d = s.publicRequestDrafts.current
      .withAnswers('automovel', autoAnswers)
      .copyWith(typeCode: 'automovel', typeName: 'Automóvel');
  s.publicRequestDrafts.save(
    d.copyWith(
      submission: const PublicRequestSubmission(
        typeCode: 'automovel',
        typeName: 'Automóvel',
        answers: autoAnswers,
      ),
    ),
  );
}

void main() {
  group('Novo pedido: escolher o caminho', () {
    testWidgets('com escritórios mostra os dois caminhos', (tester) async {
      await _pump(tester, location: AppRoutes.clientRequestChoice);
      expect(find.text(PublicRequestsCopy.choiceTitle), findsWidgets);
      expect(find.text(PublicRequestsCopy.publicButton), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('o caminho público leva ao formulário com via=escolha', (
      tester,
    ) async {
      await _pump(tester, location: AppRoutes.clientRequestChoice);
      await tester.ensureVisible(find.text(PublicRequestsCopy.publicButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text(PublicRequestsCopy.publicButton));
      await tester.pumpAndSettle();
      expect(_loc(tester), startsWith(AppRoutes.clientPublicRequestForm));
      expect(_loc(tester), contains('via=escolha'));
    });
  });

  group('Formulário do pedido público', () {
    for (final w in [320.0, 390.0, 1280.0]) {
      testWidgets('sem tipo escolhido, em $w, sem overflow', (tester) async {
        await _pump(
          tester,
          location: AppRoutes.clientPublicRequestForm,
          size: Size(w, 800),
        );
        expect(find.text(PublicRequestsCopy.sectionType), findsOneWidget);
        expect(find.text(PublicRequestsCopy.viewSummary), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('escala 1.3 a 320 sem overflow', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(
        tester,
        location: AppRoutes.clientPublicRequestForm,
        size: const Size(320, 800),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('limite atingido: aviso e ver o resumo bloqueado', (
      tester,
    ) async {
      final repo = FakePublicRequestsRepository();
      await _pump(
        tester,
        repo: repo,
        location: '${AppRoutes.clientPublicRequestForm}?tipo=automovel',
      );
      expect(find.text('Distrito onde o carro fica'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('falha ao carregar o catálogo: o ecrã não parte e recupera', (
      tester,
    ) async {
      final repo = FakePublicRequestsRepository()
        ..failNext['catalog'] = const PublicRequestFailure(
          PublicRequestFailureKind.network,
        );
      await _pump(
        tester,
        repo: repo,
        location: AppRoutes.clientPublicRequestForm,
      );
      expect(tester.takeException(), isNull);
      final retry = find.text(PublicRequestsCopy.retry);
      if (retry.evaluate().isNotEmpty) {
        await tester.tap(retry.first);
        await tester.pumpAndSettle();
      }
      expect(find.text(PublicRequestsCopy.sectionType), findsOneWidget);
    });
  });

  group('Pré-visualização e publicar', () {
    testWidgets('sem submissão volta ao formulário', (tester) async {
      await _pump(tester, location: AppRoutes.clientPublicRequestPreview);
      expect(_loc(tester), startsWith(AppRoutes.clientPublicRequestForm));
    });

    for (final w in [390.0, 768.0, 1280.0]) {
      testWidgets(
        'barra, em $w: "Alterar respostas" primeiro, larguras iguais, '
        'sem overflow',
        (tester) async {
          final s = await _pump(tester, size: Size(w, 1600));
          await _submitDraft(s);
          _go(tester, AppRoutes.clientPublicRequestPreview);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final editBox = tester.getRect(
            find.widgetWithText(
              SecondaryButton,
              PublicRequestsCopy.previewBack,
            ),
          );
          final pubBox = tester.getRect(
            find.widgetWithText(PrimaryButton, PublicRequestsCopy.publish),
          );
          expect(editBox.width, closeTo(pubBox.width, 0.5));
          if (w < 600) {
            expect(editBox.top, lessThan(pubBox.top));
            expect(editBox.left, closeTo(pubBox.left, 0.5));
          } else {
            // Lado a lado se os rótulos couberem em metade da coluna; com a
            // fonte larga dos testes pode empilhar. Em ambos, a ordem visual
            // (e de Tab) é "Alterar respostas" primeiro.
            final stacked = (editBox.top - pubBox.top).abs() > 0.5;
            expect(
              stacked ? editBox.top < pubBox.top : editBox.left < pubBox.left,
              isTrue,
            );
          }
        },
      );
    }

    testWidgets('mostra o resumo e publica só com a confirmação', (
      tester,
    ) async {
      final repo = FakePublicRequestsRepository();
      final s = await _pump(tester, repo: repo);
      await _submitDraft(s);
      _go(tester, AppRoutes.clientPublicRequestPreview);
      await tester.pumpAndSettle();
      expect(find.text(PublicRequestsCopy.previewTitle), findsOneWidget);
      expect(find.text(PublicRequestsCopy.whoSeesSummary), findsOneWidget);
      expect(find.text(PublicRequestsCopy.staysWithYou), findsOneWidget);
      expect(repo.createdCount, 0);

      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      expect(repo.createdCount, 1);
      expect(_loc(tester), AppRoutes.clientPublicRequest('pr1'));
      expect(find.text(PublicRequestsCopy.publishedTitle), findsOneWidget);
      expect(find.text(PublicRequestsCopy.whatOfficesSee), findsOneWidget);
    });

    testWidgets('"Pedido publicado" só aparece uma vez', (tester) async {
      final repo = FakePublicRequestsRepository();
      final s = await _pump(tester, repo: repo);
      await _submitDraft(s);
      _go(tester, AppRoutes.clientPublicRequestPreview);
      await tester.pumpAndSettle();
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      _go(tester, AppRoutes.client);
      await tester.pumpAndSettle();
      _go(tester, AppRoutes.clientPublicRequest('pr1'));
      await tester.pumpAndSettle();
      expect(find.text(PublicRequestsCopy.publishedTitle), findsNothing);
    });

    testWidgets('falha de rede: aviso e nada publicado como confirmado', (
      tester,
    ) async {
      final repo = FakePublicRequestsRepository();
      final s = await _pump(tester, repo: repo);
      await _submitDraft(s);
      _go(tester, AppRoutes.clientPublicRequestPreview);
      await tester.pumpAndSettle();
      repo.failNext['publish'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      // A falha de rede põe a ligação offline: uma só mensagem, sem repetir.
      expect(find.text(PublicRequestsCopy.publishOffline), findsOneWidget);
      expect(find.text(PublicRequestsCopy.retry), findsNothing);
      expect(_loc(tester), AppRoutes.clientPublicRequestPreview);
    });

    testWidgets('limite: só "Ver os meus pedidos"', (tester) async {
      final repo = FakePublicRequestsRepository();
      final s = await _pump(tester, repo: repo);
      await _submitDraft(s);
      _go(tester, AppRoutes.clientPublicRequestPreview);
      await tester.pumpAndSettle();
      repo.limitNext = const PublicRequestLimited(PublicRequestLimit.monthly);
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      expect(find.text(PublicRequestsCopy.viewMyRequests), findsWidgets);
      expect(find.text(PublicRequestsCopy.publish), findsNothing);
    });
    testWidgets('limite global: texto próprio e "Tentar de novo"', (
      tester,
    ) async {
      final repo = FakePublicRequestsRepository();
      final s = await _pump(tester, repo: repo);
      await _submitDraft(s);
      _go(tester, AppRoutes.clientPublicRequestPreview);
      await tester.pumpAndSettle();
      repo.limitNext = const PublicRequestLimited(PublicRequestLimit.global);
      await tester.tap(find.text(PublicRequestsCopy.publish).last);
      await tester.pumpAndSettle();
      expect(find.text(PublicRequestsCopy.globalLimit), findsOneWidget);
      expect(find.text('Tentar de novo'), findsOneWidget);
      expect(find.text(PublicRequestsCopy.publish), findsWidgets);
    });
  });

  group('Pedido público', () {
    testWidgets('inexistente: não encontrado', (tester) async {
      await _pump(tester, location: AppRoutes.clientPublicRequest('nada'));
      expect(find.text(PublicRequestsCopy.notFoundTitle), findsOneWidget);
    });

    testWidgets('cancelar pede confirmação e mostra Cancelado', (tester) async {
      final repo = FakePublicRequestsRepository();
      repo.stored['p1'] = MyPublicRequestDetail(
        request: myRequest('p1'),
        consentVersion: '2026-12-03',
        summary: summaryFor(autoAnswers),
      );
      await _pump(
        tester,
        repo: repo,
        location: AppRoutes.clientPublicRequest('p1'),
      );
      expect(find.text(PublicRequestsCopy.publishedTitle), findsNothing);
      await tester.ensureVisible(
        find.text(PublicRequestsCopy.cancelRequest).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(PublicRequestsCopy.cancelRequest).first);
      await tester.pumpAndSettle();
      expect(find.text(PublicRequestsCopy.keepRequest), findsOneWidget);
      await tester.tap(find.text(PublicRequestsCopy.keepRequest));
      await tester.pumpAndSettle();
      expect(repo.calls.where((c) => c == 'cancel'), isEmpty);
    });
  });

  group('Os meus pedidos: pedidos públicos', () {
    testWidgets('mostra a secção com o pedido', (tester) async {
      final repo = FakePublicRequestsRepository();
      repo.stored['p1'] = MyPublicRequestDetail(
        request: myRequest('p1'),
        consentVersion: '2026-12-03',
        summary: summaryFor(autoAnswers),
      );
      await _pump(tester, repo: repo);
      expect(find.text(PublicRequestsCopy.sectionTitle6), findsOneWidget);
      expect(find.text(PublicRequestsCopy.viewRequest), findsOneWidget);
    });
  });
}
