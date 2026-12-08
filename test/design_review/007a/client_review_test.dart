@Tags(['design-review'])
library;

// Goldens de revisão de design da 007a (tarefa 4, designer): apagar a conta,
// lado do cliente. Ecrãs 1 a 5 do `03-design.md` e os estados da matriz:
// entrada em "A sua conta", consequências, confirmação em dois passos, link
// enviado, carência, depois de cancelar, cancelado pelo link, link inválido,
// conta apagada e "A sua sessão terminou" em Entrar. Os nomes seguem os
// renders de `docs/features/007-apagar-conta/renders/` para comparar lado a
// lado. Fora da regressão:
//   flutter test --tags design-review test/design_review/007a --update-goldens

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/core/widgets/widgets.dart';
import 'package:promediacao/features/account/domain/account_deletion_models.dart';
import 'package:promediacao/features/account/presentation/account_copy.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/account_deletion_http_client.dart';
import 'package:promediacao/features/auth/data/deletion_marker_store.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/consent/application/consent_scope.dart';
import 'package:promediacao/features/consent/domain/consent_models.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';

import '../../features/account/account_test_helpers.dart';
import '../../features/auth/auth_test_helpers.dart';
import '../../features/consent/consent_test_helpers.dart';
import '../../features/notifications/fake_notifications_repository.dart';
import '../005_pedidos_cliente/review_fixtures.dart'
    show prepare, shoot, growToFullPage, scrollToTop, skipReview;

// --- Tamanhos ---------------------------------------------------------------

const _v3 = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
};

/// Os três tamanhos e o telemóvel a 1.3 (ecrãs principais).
const _v4 = <String, (Size, double)>{
  ..._v3,
  'telemovel-1.3': (Size(390, 844), 1.3),
};

/// Só telemóvel e desktop (estados secundários).
const _v2 = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'desktop': (Size(1280, 800), 1.0),
};

/// A coluna mais estreita, para os rótulos dos botões.
const _v320 = <String, (Size, double)>{'320': (Size(320, 700), 1.0)};

// --- Fixtures (03-design.md) -------------------------------------------------

const _gabinete =
    'Gabinete de Mediação de Seguros Vale do Sousa & Filhos, Lda.';

ConsentGrant _grant(
  String id,
  String office,
  DateTime since, {
  DateTime? withdrawnAt,
}) => ConsentGrant(
  id: id,
  officeId: 'o-$id',
  officeName: office,
  mediatorName: 'Ana Martins',
  status: withdrawnAt == null ? GrantStatus.ativa : GrantStatus.retirada,
  consentVersion: 'v0',
  createdAt: since.subtract(const Duration(days: 1)),
  acceptedAt: since,
  withdrawnAt: withdrawnAt,
);

/// Maria: Ribeira Seguros desde 14 nov 2026, 16:40 e o Gabinete desde
/// 20 nov 2026, 09:05.
List<ConsentGrant> _mariaGrants({DateTime? withdrawnAt}) => [
  _grant(
    'g-ribeira',
    'Ribeira Seguros',
    DateTime.utc(2026, 11, 14, 16, 40),
    withdrawnAt: withdrawnAt,
  ),
  _grant(
    'g-gabinete',
    _gabinete,
    DateTime.utc(2026, 11, 20, 9, 5),
    withdrawnAt: withdrawnAt,
  ),
];

RouteBuilders _sharing(FakeConsentRepository consent) => RouteBuilders(
  clientSharing: (c) =>
      ConsentScope(repository: consent, child: const ClientHomePage()),
  clientHome: (c) => const Text('Os meus pedidos'),
);

/// Relógio fixo: 7 dez 2026 (durante a carência) por omissão.
final _during = DateTime.utc(2026, 12, 7, 10, 30);
final _after = DateTime.utc(2026, 12, 13, 10, 30);

/// App completa (router real), com o relógio da sessão fixo.
Future<(AppServices, FakeAuthRepository)> _pump(
  WidgetTester tester,
  (Size, double) v,
  FakeAccountDeletionRepository repo, {
  String location = AppRoutes.clientDeleteAccount,
  AppSession? session,
  bool signedIn = true,
  AppConnectivity? connectivity,
  DeletionMarkerStore? marker,
  RouteBuilders builders = const RouteBuilders(),
  DateTime? now,
  bool settle = true,
}) async {
  await prepare(tester, v.$1, v.$2);
  tester.view.physicalSize = v.$1;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = FakeAuthRepository(
    session: signedIn
        ? (session ?? linkClient(passwordSetAt: DateTime.utc(2026, 11, 20, 9)))
        : null,
  );
  final m = marker ?? MemoryDeletionMarkerStore();
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    session: SessionController(
      auth,
      prompts: MemoryPasswordPromptStore(),
      deletionMarker: m,
      now: () => now ?? _during,
    ),
    connectivity: connectivity ?? AppConnectivity(),
    notifications: FakeNotificationsRepository(),
    accountDeletion: repo,
    deletionMarker: m,
    deletionSignal: AccountDeletionSignal(),
  );
  await tester.pumpWidget(
    ProMediacaoApp(
      services: services,
      initialLocation: location,
      builders: builders,
    ),
  );
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump();
  }
  addTearDown(() => tester.pumpWidget(const SizedBox.shrink()));
  return (services, auth);
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
}

final _delBtn = find.descendant(
  of: find.byType(DestructiveButton),
  matching: find.text(AccountCopy.deleteAccount),
);

/// Leva a folha de confirmação ao topo da janela (como a âncora
/// `#confirmar` dos renders).
Future<void> _toSheet(WidgetTester tester, {bool settle = true}) async {
  // Com um spinner a rodar não se espera pelo fim das animações.
  if (settle) await scrollToTop(tester);
  await tester.ensureVisible(find.byType(WorkSheet));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
  }
}

/// Página inteira sem esperar que as animações acabem (skeleton a pulsar).
Future<void> _growNoSettle(WidgetTester tester) async {
  var extra = 0.0;
  for (final s in tester.stateList<ScrollableState>(find.byType(Scrollable))) {
    if (s.position.axis == Axis.vertical &&
        s.position.maxScrollExtent > extra) {
      extra = s.position.maxScrollExtent;
    }
  }
  if (extra == 0) return;
  final size = tester.view.physicalSize;
  tester.view.physicalSize = Size(size.width, size.height + extra);
  await tester.pump();
  await tester.pump();
}

/// Passo 2 com APAGAR escrito (ou outra palavra).
Future<void> _typeWord(WidgetTester tester, String word) async {
  await tester.enterText(find.byType(TextField), word);
  await tester.pumpAndSettle();
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

void main() {
  // --- 1. A sua conta: a entrada ---------------------------------------------

  for (final v in _v4.entries) {
    testWidgets('conta-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(),
        location: AppRoutes.clientSharing,
        builders: _sharing(FakeConsentRepository(grants: _mariaGrants())),
      );
      await growToFullPage(tester);
      await shoot(tester, 'conta-${v.key}');
    }, skip: skipReview);
  }

  // --- 2. Apagar a conta -----------------------------------------------------

  for (final v in _v4.entries) {
    testWidgets('apagar-completo-${v.key}', (tester) async {
      await _pump(tester, v.value, FakeAccountDeletionRepository());
      await growToFullPage(tester);
      await shoot(tester, 'apagar-completo-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v3.entries) {
    testWidgets('apagar-${v.key}', (tester) async {
      await _pump(tester, v.value, FakeAccountDeletionRepository());
      await shoot(tester, 'apagar-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v2.entries) {
    testWidgets('apagar-vazio-completo-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(preview: joanaPreview()),
        session: AppSession(
          userId: 'u-joana',
          role: AppRole.cliente,
          email: 'joana.antunes@exemplo.pt',
          fullName: 'Joana Rebelo Antunes',
          createdAt: DateTime.utc(2026, 12, 3, 9),
          method: SignInMethod.link,
          signedInAt: DateTime.utc(2026, 12, 7, 9),
        ),
      );
      await growToFullPage(tester);
      await shoot(tester, 'apagar-vazio-completo-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v3.entries) {
    testWidgets('apagar-a-carregar-${v.key}', (tester) async {
      final repo = FakeAccountDeletionRepository()..previewGate = Completer();
      await _pump(tester, v.value, repo, settle: false);
      // Deixa acabar o cross-fade da rota (o skeleton continua a pulsar).
      await tester.pump(const Duration(milliseconds: 400));
      await _growNoSettle(tester);
      await shoot(tester, 'apagar-a-carregar-${v.key}');
      repo.previewGate!.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);

    testWidgets('apagar-erro-abrir-${v.key}', (tester) async {
      final repo = FakeAccountDeletionRepository()
        ..previewFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.unknown,
        );
      await _pump(tester, v.value, repo);
      await growToFullPage(tester);
      await shoot(tester, 'apagar-erro-abrir-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-confirmar-email-${v.key}', (tester) async {
      await _pump(tester, v.value, FakeAccountDeletionRepository());
      await _toSheet(tester);
      await shoot(tester, 'apagar-confirmar-email-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-link-enviado-${v.key}', (tester) async {
      await _pump(tester, v.value, FakeAccountDeletionRepository());
      await _tap(tester, find.text(AccountCopy.confirmByEmail));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 13));
      await _toSheet(tester);
      await shoot(tester, 'apagar-link-enviado-${v.key}');
      await tester.pumpWidget(const SizedBox.shrink());
    }, skip: skipReview);

    testWidgets('apagar-confirmado-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(preview: mariaPreview(recent: true)),
      );
      await _toSheet(tester);
      await shoot(tester, 'apagar-confirmado-${v.key}');
    }, skip: skipReview);
  }

  for (final v in {..._v4, ..._v320}.entries) {
    testWidgets('apagar-pronto-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(preview: mariaPreview(recent: true)),
      );
      await _typeWord(tester, 'APAGAR');
      await _toSheet(tester);
      await shoot(tester, 'apagar-pronto-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v3.entries) {
    testWidgets('apagar-sem-palavra-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(preview: mariaPreview(recent: true)),
      );
      await tester.enterText(find.byType(TextField), 'apagr');
      await _tap(tester, _delBtn);
      await tester.pumpAndSettle();
      await _toSheet(tester);
      await shoot(tester, 'apagar-sem-palavra-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-a-pedir-${v.key}', (tester) async {
      final repo = FakeAccountDeletionRepository(
        preview: mariaPreview(recent: true),
      )..requestGate = Completer();
      await _pump(tester, v.value, repo);
      await _typeWord(tester, 'APAGAR');
      await _tap(tester, _delBtn);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await _toSheet(tester, settle: false);
      await tester.pump(const Duration(milliseconds: 300));
      await shoot(tester, 'apagar-a-pedir-${v.key}');
      repo.requestGate!.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);

    testWidgets('apagar-erro-${v.key}', (tester) async {
      final repo =
          FakeAccountDeletionRepository(preview: mariaPreview(recent: true))
            ..requestFailure = const AccountDeletionFailure(
              AccountDeletionFailureKind.unknown,
            );
      await _pump(tester, v.value, repo);
      await _typeWord(tester, 'APAGAR');
      await _tap(tester, _delBtn);
      await tester.pumpAndSettle();
      await _toSheet(tester);
      await shoot(tester, 'apagar-erro-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-expirou-${v.key}', (tester) async {
      final repo =
          FakeAccountDeletionRepository(preview: mariaPreview(recent: true))
            ..requestFailure = const AccountDeletionFailure(
              AccountDeletionFailureKind.reauthRequired,
            );
      await _pump(tester, v.value, repo);
      await _typeWord(tester, 'APAGAR');
      await _tap(tester, _delBtn);
      await tester.pumpAndSettle();
      await _toSheet(tester);
      await shoot(tester, 'apagar-expirou-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-offline-${v.key}', (tester) async {
      final connectivity = AppConnectivity();
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(),
        connectivity: connectivity,
      );
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await shoot(tester, 'apagar-offline-${v.key}');
    }, skip: skipReview);

    testWidgets('apagar-offline-confirmar-${v.key}', (tester) async {
      final connectivity = AppConnectivity();
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(preview: mariaPreview(recent: true)),
        connectivity: connectivity,
      );
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await _toSheet(tester);
      await shoot(tester, 'apagar-offline-confirmar-${v.key}');
    }, skip: skipReview);
  }

  // --- 3. Carência -----------------------------------------------------------

  Future<void> requestDeletion(
    WidgetTester tester,
    (Size, double) v, {
    DeletionRequestOutcome outcome = DeletionRequestOutcome.requested,
  }) async {
    final repo = FakeAccountDeletionRepository(
      preview: mariaPreview(recent: true),
    )..outcome = outcome;
    await _pump(tester, v, repo);
    await _typeWord(tester, 'APAGAR');
    await _tap(tester, _delBtn);
    await tester.pumpAndSettle();
  }

  for (final v in _v4.entries) {
    testWidgets('carencia-pedido-completo-${v.key}', (tester) async {
      await requestDeletion(tester, v.value);
      await growToFullPage(tester);
      await shoot(tester, 'carencia-pedido-completo-${v.key}');
    }, skip: skipReview);
  }

  for (final v in {..._v4, ..._v320}.entries) {
    testWidgets('carencia-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: pendingClient(),
        location: AppRoutes.client,
      );
      await growToFullPage(tester);
      await shoot(tester, 'carencia-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v2.entries) {
    testWidgets('carencia-ja-pedido-${v.key}', (tester) async {
      await requestDeletion(
        tester,
        v.value,
        outcome: DeletionRequestOutcome.alreadyPending,
      );
      await shoot(tester, 'carencia-ja-pedido-${v.key}');
    }, skip: skipReview);

    testWidgets('carencia-a-cancelar-${v.key}', (tester) async {
      final repo = FakeAccountDeletionRepository(deletion: mariaDeletion())
        ..cancelGate = Completer();
      await _pump(
        tester,
        v.value,
        repo,
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
      );
      await _tap(tester, find.text(AccountCopy.cancelDeletion));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      await shoot(tester, 'carencia-a-cancelar-${v.key}');
      repo.cancelGate!.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);

    testWidgets('carencia-offline-${v.key}', (tester) async {
      final connectivity = AppConnectivity();
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
        connectivity: connectivity,
      );
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await shoot(tester, 'carencia-offline-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v3.entries) {
    testWidgets('carencia-erro-${v.key}', (tester) async {
      final repo = FakeAccountDeletionRepository(deletion: mariaDeletion())
        ..cancelFailure = const AccountDeletionFailure(
          AccountDeletionFailureKind.unknown,
        );
      await _pump(
        tester,
        v.value,
        repo,
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
      );
      await _tap(tester, find.text(AccountCopy.cancelDeletion));
      await tester.pumpAndSettle();
      await scrollToTop(tester);
      await shoot(tester, 'carencia-erro-${v.key}');
    }, skip: skipReview);

    testWidgets('carencia-sem-email-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(
          deletion: mariaDeletion(email: DeletionEmailStatus.failed),
        ),
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
      );
      await shoot(tester, 'carencia-sem-email-${v.key}');
    }, skip: skipReview);
  }

  // --- 4. Depois de cancelar -------------------------------------------------

  for (final v in _v4.entries) {
    testWidgets('cancelado-${v.key}', (tester) async {
      final consent = FakeConsentRepository(
        grants: _mariaGrants(withdrawnAt: DateTime.utc(2026, 12, 6, 10, 14)),
      );
      final (_, auth) = await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
        builders: _sharing(consent),
      );
      // Depois de cancelar, o servidor volta a deixar ler o perfil.
      auth.session = linkClient(passwordSetAt: DateTime.utc(2026, 11, 20, 9));
      await _tap(tester, find.text(AccountCopy.cancelDeletion));
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'cancelado-${v.key}');
    }, skip: skipReview);

    testWidgets('cancelado-link-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(),
        signedIn: false,
        location: '${AppRoutes.deletionCancelLink}?t=abc',
      );
      await growToFullPage(tester);
      await shoot(tester, 'cancelado-link-${v.key}');
    }, skip: skipReview);
  }

  for (final v in _v3.entries) {
    testWidgets('link-invalido-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository()
          ..linkResult = const LinkCancelResult(LinkCancelOutcome.invalid),
        signedIn: false,
        location: '${AppRoutes.deletionCancelLink}?t=velho',
      );
      await growToFullPage(tester);
      await shoot(tester, 'link-invalido-${v.key}');
    }, skip: skipReview);

    // O link do email cancelou e terminou todas as sessões: o aparelho que
    // estava na carência cai em Entrar com "A sua sessão terminou".
    testWidgets('sessao-terminou-${v.key}', (tester) async {
      final (_, auth) = await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(deletion: mariaDeletion()),
        session: pendingClient(),
        location: AppRoutes.clientDeletionGrace,
      );
      auth.session = null;
      auth.signalsController.add(AuthSignal.sessionChanged);
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'sessao-terminou-${v.key}');
    }, skip: skipReview);
  }

  // --- 5. Conta apagada ------------------------------------------------------

  for (final v in _v4.entries) {
    testWidgets('apagada-${v.key}', (tester) async {
      await _pump(
        tester,
        v.value,
        FakeAccountDeletionRepository(),
        signedIn: false,
        location: AppRoutes.client,
        marker: MemoryDeletionMarkerStore(DateTime.utc(2026, 12, 13, 10, 14)),
        now: _after,
      );
      await growToFullPage(tester);
      await shoot(tester, 'apagada-${v.key}');
    }, skip: skipReview);
  }
}
