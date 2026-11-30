import 'package:material_ui/material_ui.dart' show FocusManager, Semantics;
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/client_requests/presentation/client_requests_copy.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/consent/presentation/consent_copy.dart';
import 'package:promediacao/features/consent/presentation/consent_page.dart';

import '../client_requests/client_requests_test_helpers.dart';
import '../requests/fake_requests_repository.dart';
import 'consent_test_helpers.dart';

/// Tarefa 7: o pedido de acesso pendente passou a ser um `InlineNotice` com as
/// ações dentro da caixa, em "Com quem partilho" e no topo de "Os meus pedidos".
Finder _inNotice(Finder f) =>
    find.descendant(of: find.byType(InlineNotice), matching: f);

FakeRequestsRepository _requests() {
  final repo = FakeRequestsRepository();
  repo.mine.add(myRequest('r-1'));
  repo.details['r-1'] = detail();
  return repo;
}

void main() {
  group('Pedido de acesso pendente (InlineNotice): Com quem partilho', () {
    testWidgets('título, explicação e Responder dentro da mesma caixa', (
      tester,
    ) async {
      final repo = FakeConsentRepository(
        grants: [
          pendingGrant(),
          pendingGrant(id: 'g-2', office: 'Douro Mediação', mediator: null),
          activeGrant(),
        ],
      );
      await pumpClientApp(tester, repo);
      expect(find.byType(PendingConsentBlock), findsOneWidget);
      final notice = find.descendant(
        of: find.byType(PendingConsentBlock),
        matching: find.byType(InlineNotice),
      );
      expect(notice, findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.pendingTitle)), findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.pendingHelp(2))), findsOneWidget);
      expect(_inNotice(find.text('Ribeira Seguros')), findsOneWidget);
      expect(_inNotice(find.text('Douro Mediação')), findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.respond)), findsNWidgets(2));
      // Ativos e retirar ficam fora da caixa.
      expect(_inNotice(find.text(ConsentCopy.withdraw)), findsNothing);
    });

    testWidgets('Responder dentro da caixa abre o pedido certo', (
      tester,
    ) async {
      final repo = FakeConsentRepository(grants: [pendingGrant(id: 'g-x')]);
      await pumpClientApp(tester, repo);
      await tester.tap(_inNotice(find.text(ConsentCopy.respond)));
      await tester.pumpAndSettle();
      expect(find.byType(ConsentPage), findsOneWidget);
      expect(find.text('Aceitar'), findsOneWidget);
      expect(find.text('Recusar'), findsOneWidget);
    });

    testWidgets('a caixa é uma região viva com o resumo anunciado', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final repo = FakeConsentRepository(grants: [pendingGrant()]);
      await pumpClientApp(tester, repo);
      expect(
        find.bySemanticsLabel(
          RegExp(RegExp.escape(ConsentCopy.pendingAnnounce(1))),
        ),
        findsWidgets,
      );
      final live = find.descendant(
        of: find.byType(PendingConsentBlock),
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.liveRegion == true,
        ),
      );
      expect(live, findsOneWidget);
      handle.dispose();
    });

    testWidgets('Responder é um nó próprio, focável e ativo', (tester) async {
      final handle = tester.ensureSemantics();
      final repo = FakeConsentRepository(grants: [pendingGrant()]);
      await pumpClientApp(tester, repo);
      final node = tester.getSemantics(find.bySemanticsLabel('Responder'));
      expect(node.label, 'Responder');
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);
      expect(node.getSemanticsData().hasAction(SemanticsAction.focus), isTrue);
      handle.dispose();
    });

    // BUG QA tarefa 7: o nó da região viva (o InlineNotice) sai marcado como
    // botão (isButton + tap) e sem o resumo `pendingAnnounce`, que ficou num
    // nó-pai. Antes (924053c) era um contentor simples com o resumo no rótulo.
    testWidgets('a caixa não é anunciada como botão', (tester) async {
      final handle = tester.ensureSemantics();
      final repo = FakeConsentRepository(grants: [pendingGrant()]);
      await pumpClientApp(tester, repo);
      final node = tester.getSemantics(
        find.bySemanticsLabel(
          RegExp(RegExp.escape(ConsentCopy.pendingAnnounce(1))),
        ),
      );
      expect(node.flagsCollection.isButton, isFalse);
      expect(node.flagsCollection.isLiveRegion, isTrue);
      expect(node.flagsCollection.isHeader, isTrue);
      expect(node.label, contains(ConsentCopy.pendingAnnounce(1)));
      handle.dispose();
    });

    testWidgets('offline: Responder dentro da caixa desativado com a razão', (
      tester,
    ) async {
      final repo = FakeConsentRepository(grants: [pendingGrant()]);
      final connectivity = AppConnectivity();
      await pumpClientApp(tester, repo, connectivity: connectivity);
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      final button = tester.widget<PrimaryButton>(
        _inNotice(find.widgetWithText(PrimaryButton, ConsentCopy.respond)),
      );
      expect(button.onPressed, isNull);
      expect(button.disabledReason, ConsentCopy.offlineShort);
      await tester.tap(_inNotice(find.text(ConsentCopy.respond)));
      await tester.pumpAndSettle();
      expect(find.byType(ConsentPage), findsNothing);
    });

    testWidgets('ao carregar, o foco vai para a caixa pendente', (
      tester,
    ) async {
      final repo = FakeConsentRepository(grants: [pendingGrant()]);
      await pumpClientApp(tester, repo);
      final focused = FocusManager.instance.primaryFocus;
      expect(focused, isNotNull);
      expect(focused!.debugLabel, 'pedidos');
    });

    testWidgets('sem pendentes não há caixa de pedido', (tester) async {
      final repo = FakeConsentRepository(grants: [activeGrant()]);
      await pumpClientApp(tester, repo);
      expect(find.byType(PendingConsentBlock), findsNothing);
      expect(find.text(ConsentCopy.pendingTitle), findsNothing);
    });
  });

  group('Pedido de acesso pendente (InlineNotice): Os meus pedidos', () {
    testWidgets('caixa no topo com as ações dentro', (tester) async {
      await pumpClient(
        tester,
        requests: _requests(),
        consent: FakeConsentRepository(grants: [pendingGrant(), activeGrant()]),
      );
      final block = find.byType(PendingConsentBlock);
      expect(block, findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.pendingTitle)), findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.pendingHelp(1))), findsOneWidget);
      expect(_inNotice(find.text(ConsentCopy.respond)), findsOneWidget);
      expect(
        tester.getTopLeft(block).dy,
        lessThan(tester.getTopLeft(find.text(ClientRequestsCopy.title)).dy),
      );
    });

    testWidgets('Responder da caixa abre o consentimento', (tester) async {
      await pumpClient(
        tester,
        requests: _requests(),
        consent: FakeConsentRepository(grants: [pendingGrant()]),
      );
      await tester.tap(_inNotice(find.text(ConsentCopy.respond)));
      await tester.pumpAndSettle();
      expect(find.byType(ConsentPage), findsOneWidget);
    });

    testWidgets('offline: Responder da caixa desativado com a razão', (
      tester,
    ) async {
      final connectivity = AppConnectivity();
      await pumpClient(
        tester,
        requests: _requests(),
        consent: FakeConsentRepository(grants: [pendingGrant()]),
        connectivity: connectivity,
      );
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      final button = tester.widget<PrimaryButton>(
        _inNotice(find.widgetWithText(PrimaryButton, ConsentCopy.respond)),
      );
      expect(button.onPressed, isNull);
      expect(button.disabledReason, ConsentCopy.offlineShort);
    });

    testWidgets('a caixa é uma região viva com o resumo anunciado', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpClient(
        tester,
        requests: _requests(),
        consent: FakeConsentRepository(grants: [pendingGrant()]),
      );
      expect(
        find.bySemanticsLabel(
          RegExp(RegExp.escape(ConsentCopy.pendingAnnounce(1))),
        ),
        findsWidgets,
      );
      handle.dispose();
    });
  });
}
