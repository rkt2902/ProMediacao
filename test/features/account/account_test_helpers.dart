import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/app.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/route_builders.dart';
import 'package:promediacao/features/account/domain/account_deletion_models.dart';
import 'package:promediacao/features/account/domain/account_deletion_repository.dart';
import 'package:promediacao/features/auth/application/session_controller.dart';
import 'package:promediacao/features/auth/data/account_deletion_http_client.dart';
import 'package:promediacao/features/auth/data/deletion_marker_store.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';

import '../auth/auth_test_helpers.dart';
import '../notifications/fake_notifications_repository.dart';
import '../insurances/application/fake_insurances_repository.dart';

/// Servidor de teste do apagamento (contrato da 007a): falhas, atrasos e
/// chamadas controláveis.
class FakeAccountDeletionRepository implements AccountDeletionRepository {
  FakeAccountDeletionRepository({DeletionPreview? preview, this.deletion})
    : previewValue = preview ?? mariaPreview();

  DeletionPreview previewValue;
  AccountDeletion? deletion;

  AccountDeletionFailure? previewFailure;
  AccountDeletionFailure? requestFailure;
  AccountDeletionFailure? mineFailure;
  AccountDeletionFailure? cancelFailure;
  AccountDeletionFailure? reauthFailure;
  AccountDeletionFailure? linkFailure;

  /// Se não nulos, as chamadas esperam por eles.
  Completer<void>? previewGate;
  Completer<void>? requestGate;
  Completer<void>? cancelGate;
  Completer<void>? reauthGate;
  Completer<void>? linkGate;

  DeletionRequestOutcome outcome = DeletionRequestOutcome.requested;
  LinkCancelResult linkResult = const LinkCancelResult(
    LinkCancelOutcome.cancelled,
    email: 'maria.figueiredo@exemplo.pt',
  );
  DateTime? nextAllowedAt;

  final List<String> calls = [];

  /// Chaves de idempotência de cada pedido (pela ordem).
  final List<String> keys = [];
  final List<String> confirmations = [];
  final List<String> versions = [];

  @override
  Future<DeletionPreview> preview() async {
    calls.add('preview');
    if (previewGate != null) await previewGate!.future;
    if (previewFailure != null) throw previewFailure!;
    return previewValue;
  }

  @override
  Future<DeletionRequestResult> request({
    required String idempotencyKey,
    required String confirmation,
    required String consequencesVersion,
  }) async {
    calls.add('request');
    keys.add(idempotencyKey);
    confirmations.add(confirmation);
    versions.add(consequencesVersion);
    if (requestGate != null) await requestGate!.future;
    final f = requestFailure;
    if (f != null) throw f;
    deletion = mariaDeletion();
    return DeletionRequestResult(
      deletionId: 'd-1',
      outcome: outcome,
      requestedAt: deletion!.requestedAt,
      scheduledFor: deletion!.scheduledFor,
    );
  }

  @override
  Future<AccountDeletion?> mine() async {
    calls.add('mine');
    if (mineFailure != null) throw mineFailure!;
    return deletion;
  }

  @override
  Future<DeletionCancelResult> cancel() async {
    calls.add('cancel');
    if (cancelGate != null) await cancelGate!.future;
    if (cancelFailure != null) throw cancelFailure!;
    deletion = null;
    return const DeletionCancelResult(deletionId: 'd-1');
  }

  @override
  Future<ReauthReceipt> sendReauthLink() async {
    calls.add('reauth');
    if (reauthGate != null) await reauthGate!.future;
    if (reauthFailure != null) throw reauthFailure!;
    return ReauthReceipt(nextAllowedAt: nextAllowedAt);
  }

  @override
  Future<LinkCancelResult> cancelByLink(String token) async {
    calls.add('link:$token');
    if (linkGate != null) await linkGate!.future;
    if (linkFailure != null) throw linkFailure!;
    return linkResult;
  }
}

/// Maria do Carmo (fixtures do 03-design): 2 escritórios, 17 ficheiros, 3
/// pedidos, 1 pedido público aberto, sem palavra-passe.
DeletionPreview mariaPreview({bool recent = false, bool password = false}) =>
    DeletionPreview(
      email: 'maria.figueiredo@exemplo.pt',
      officesWithAccess: 2,
      files: 17,
      requests: 3,
      openPublicRequests: 1,
      publicRequests: 1,
      hasPassword: password,
      sessionRecent: recent,
      sessionAuthAt: recent ? DateTime.utc(2026, 12, 6, 10, 12) : null,
      sessionRecentUntil: recent ? DateTime.utc(2026, 12, 6, 10, 22) : null,
      consequencesVersion: 'v0.1',
      graceDays: 7,
      scheduledForIfNow: DateTime.utc(2026, 12, 13, 10, 14),
    );

/// Joana: conta sem escritórios, pedidos nem ficheiros.
DeletionPreview joanaPreview() => DeletionPreview(
  email: 'joana.antunes@exemplo.pt',
  officesWithAccess: 0,
  files: 0,
  requests: 0,
  openPublicRequests: 0,
  publicRequests: 0,
  hasPassword: false,
  sessionRecent: false,
  consequencesVersion: 'v0.1',
  graceDays: 7,
  scheduledForIfNow: DateTime.utc(2026, 12, 10, 9),
);

AccountDeletion mariaDeletion({
  DeletionEmailStatus email = DeletionEmailStatus.sent,
}) => AccountDeletion(
  deletionId: 'd-1',
  email: 'maria.figueiredo@exemplo.pt',
  requestedAt: DateTime.utc(2026, 12, 6, 10, 14),
  scheduledFor: DateTime.utc(2026, 12, 13, 10, 14),
  emailStatus: email,
  officesWithdrawn: 2,
  publicRequestsCancelled: 1,
  files: 17,
  requests: 3,
);

AppSession pendingClient() => AppSession(
  userId: 'u-cliente',
  role: AppRole.cliente,
  email: 'maria.figueiredo@exemplo.pt',
  method: SignInMethod.link,
  signedInAt: DateTime.utc(2026, 12, 6, 10, 12),
  deletionPending: true,
);

/// Os tamanhos pedidos para a 007a.
const deletionSizes = <String, Size>{
  '320': Size(320, 700),
  '390': Size(390, 844),
  '768': Size(768, 1024),
  '1280': Size(1280, 800),
};

/// App completa (router real) com uma cliente com sessão.
Future<AppServices> pumpDeletionApp(
  WidgetTester tester,
  FakeAccountDeletionRepository repo, {
  Size size = const Size(1280, 800),
  double textScale = 1,
  String location = '/cliente/conta/apagar',
  AppSession? session,
  bool signedIn = true,
  AppConnectivity? connectivity,
  DeletionMarkerStore? marker,
  AccountDeletionSignal? signal,
  RouteBuilders builders = const RouteBuilders(),
  bool settle = true,
}) async {
  final auth = FakeAuthRepository(
    session: signedIn
        ? (session ?? linkClient(passwordSetAt: DateTime.utc(2026, 11, 20, 9)))
        : null,
  );
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final services = AppServices(
    insurancesRepo: FakeInsurancesRepository(),
    auth: auth,
    // Relógio fixo na semana da carência dos dados de teste (6 a 13 dez
    // 2026): os testes não dependem do dia em que correm.
    session: SessionController(
      auth,
      prompts: MemoryPasswordPromptStore(),
      deletionMarker: marker ?? MemoryDeletionMarkerStore(),
      now: () => DateTime.utc(2026, 12, 8, 9),
    ),
    connectivity: connectivity ?? AppConnectivity(),
    notifications: FakeNotificationsRepository(),
    accountDeletion: repo,
    deletionSignal: signal ?? AccountDeletionSignal(),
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
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
  });
  return services;
}
