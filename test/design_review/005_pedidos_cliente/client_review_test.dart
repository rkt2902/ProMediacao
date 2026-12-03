@Tags(['design-review'])
library;

// Goldens de revisão de design da 005a (tarefa 6, designer): Novo pedido nos
// estados principais, confirmação, ecrã por pedido (sem "Propostas"), Os meus
// pedidos com "Pedido feito" e a resposta a um pedido da cliente. Fora da
// regressão:
//   flutter test --update-goldens --tags design-review test/design_review/005_pedidos_cliente

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/app/routes.dart';
import 'package:promediacao/features/consent/presentation/client_home_page.dart';
import 'package:promediacao/features/requests/application/client_request_result.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../features/client_requests/client_requests_test_helpers.dart';
import '../../features/requests/fake_client_requests_repository.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import 'review_fixtures.dart';

Future<void> _tap(WidgetTester tester, String text) async {
  final f = find.text(text).last;
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f, warnIfMissed: false);
  await tester.pumpAndSettle();
}

Future<void> _newRequest(
  WidgetTester tester,
  (Size, double) v, {
  FakeClientRequestsRepository? repo,
  AppConnectivity? connectivity,
}) async {
  await prepare(tester, v.$1, v.$2);
  await pumpClient(
    tester,
    requests: catalogRepo(),
    clientRequests: repo ?? offices(),
    size: v.$1,
    connectivity: connectivity,
    location: AppRoutes.clientNewRequest,
  );
}

/// 2 escritórios, Acidentes Pessoais e Pets, e a nota.
Future<void> _fill(WidgetTester tester, {bool two = true}) async {
  await _tap(tester, 'Ribeira Seguros');
  if (two) await _tap(tester, longOffice);
  await _tap(tester, 'Acidentes Pessoais');
  await _tap(tester, 'Pets');
  await tester.enterText(find.byType(EditableText), note);
  await tester.pumpAndSettle();
}

Future<void> _openConfirm(WidgetTester tester, (Size, double) v,
    {FakeClientRequestsRepository? repo}) async {
  await _newRequest(tester, v, repo: repo);
  await _fill(tester);
  await _tap(tester, 'Pedir a 2 escritórios');
}

void main() {
  // --- Novo pedido ---------------------------------------------------------

  for (final v in variants.entries) {
    testWidgets('novo-pedido-inicio-${v.key}', (tester) async {
      await _newRequest(tester, v.value);
      await shoot(tester, 'novo-pedido-inicio-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-completo-${v.key}', (tester) async {
      await _newRequest(tester, v.value);
      await _fill(tester);
      await growToFullPage(tester);
      await shoot(tester, 'novo-pedido-completo-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-confirmar-${v.key}', (tester) async {
      await _openConfirm(tester, v.value);
      await shoot(tester, 'novo-pedido-confirmar-${v.key}');
    }, skip: skipReview);
  }

  for (final v in twoVariants.entries) {
    testWidgets('novo-pedido-${v.key}', (tester) async {
      await _newRequest(tester, v.value);
      await _fill(tester);
      await scrollToTop(tester);
      await shoot(tester, 'novo-pedido-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-um-escritorio-${v.key}', (tester) async {
      await _newRequest(tester, v.value, repo: offices(single: true));
      await _tap(tester, 'Acidentes Pessoais');
      await scrollToTop(tester);
      await growToFullPage(tester);
      await shoot(tester, 'novo-pedido-um-escritorio-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-sem-escritorios-${v.key}', (tester) async {
      await _newRequest(tester, v.value, repo: offices(none: true));
      await shoot(tester, 'novo-pedido-sem-escritorios-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-limite-${v.key}', (tester) async {
      final repo = offices()
        ..quotaValue = ClientRequestQuota(
          sends24h: 5,
          sendsRetryAt: DateTime.utc(2026, 12, 4, 10, 14),
        );
      await _newRequest(tester, v.value, repo: repo);
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Acidentes Pessoais');
      await scrollToTop(tester);
      await shoot(tester, 'novo-pedido-limite-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-offline-${v.key}', (tester) async {
      final connectivity = AppConnectivity();
      await _newRequest(tester, v.value, connectivity: connectivity);
      await _tap(tester, 'Ribeira Seguros');
      await _tap(tester, 'Acidentes Pessoais');
      connectivity.reportNetworkFailure();
      await tester.pumpAndSettle();
      await scrollToTop(tester);
      await shoot(tester, 'novo-pedido-offline-${v.key}');
    }, skip: skipReview);

    testWidgets('novo-pedido-a-pedir-${v.key}', (tester) async {
      final repo = offices()..createGate = Completer<void>();
      await _openConfirm(tester, v.value, repo: repo);
      await tester.tap(find.text('Pedir').last);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await shoot(tester, 'novo-pedido-a-pedir-${v.key}');
      repo.createGate!.complete();
      await tester.pumpAndSettle();
    }, skip: skipReview);

    testWidgets('novo-pedido-erro-envio-${v.key}', (tester) async {
      final repo = offices()
        ..createFailure = const ClientRequestFailure(
          ClientRequestFailureKind.network,
        );
      await _openConfirm(tester, v.value, repo: repo);
      await tester.tap(find.text('Pedir').last);
      await tester.pumpAndSettle();
      await shoot(tester, 'novo-pedido-erro-envio-${v.key}');
    }, skip: skipReview);
  }

  // --- Ecrã por pedido -----------------------------------------------------

  for (final v in variants.entries) {
    testWidgets('pedido-${v.key}', (tester) async {
      final repo = offices()
        ..batches['b1'] = [
          batchRow('r2', 'o-vale', longOffice),
          batchRow('r1', 'o-ribeira', 'Ribeira Seguros', answered: 2),
        ];
      await prepare(tester, v.value.$1, v.value.$2);
      await pumpClient(
        tester,
        requests: catalogRepo(),
        clientRequests: repo,
        size: v.value.$1,
        location: AppRoutes.clientRequestGroup('b1', 'acidentes_pessoais'),
      );
      await growToFullPage(tester);
      await shoot(tester, 'pedido-${v.key}');
    }, skip: skipReview);
  }

  for (final v in twoVariants.entries) {
    testWidgets('pedido-estados-${v.key}', (tester) async {
      final repo = offices()
        ..batches['b1'] = [
          batchRow(
            'r1',
            'o-ribeira',
            'Ribeira Seguros',
            stage: RequestStage.documentsSent,
            answered: 4,
          ),
          batchRow('r2', 'o-vale', longOffice, withdrawn: true),
        ];
      await prepare(tester, v.value.$1, v.value.$2);
      await pumpClient(
        tester,
        requests: catalogRepo(),
        clientRequests: repo,
        size: v.value.$1,
        location: AppRoutes.clientRequestGroup('b1', 'acidentes_pessoais'),
      );
      await growToFullPage(tester);
      await shoot(tester, 'pedido-estados-${v.key}');
    }, skip: skipReview);
  }

  // --- Os meus pedidos com "Pedido feito" ----------------------------------

  for (final v in variants.entries) {
    testWidgets('meus-pedidos-pedido-feito-${v.key}', (tester) async {
      await prepare(tester, v.value.$1, v.value.$2);
      final requests = catalogRepo();
      final repo = offices();
      var n = 0;
      final rows = <ClientCreatedRequest>[];
      for (final (office, name) in [
        ('o-ribeira', 'Ribeira Seguros'),
        ('o-vale', longOffice),
      ]) {
        for (final (code, type) in [
          ('acidentes_pessoais', 'Acidentes Pessoais'),
          ('pets', 'Pets'),
        ]) {
          final id = 'r${++n}';
          rows.add(
            ClientCreatedRequest(
              batchId: 'b1',
              requestId: id,
              officeId: office,
              officeName: name,
              typeCode: code,
              typeName: type,
              createdAt: sentAt,
            ),
          );
          requests.mine.add(
            MyRequest(
              id: id,
              typeCode: code,
              typeName: type,
              officeId: office,
              officeName: name,
              stage: RequestStage.created,
              origin: RequestOrigin.cliente,
              allowPolicyConditions: false,
              createdAt: sentAt,
              documentCount: code == 'pets' ? 2 : 1,
              dataCount: code == 'pets' ? 1 : 3,
              accessWithdrawn: false,
            ),
          );
          repo.links[id] = MyRequestBatchLink(
            requestId: id,
            batchId: 'b1',
            batchCreatedAt: sentAt,
            typeCode: code,
            groupOfficeCount: 2,
            batchTypeCount: 2,
          );
        }
      }
      // Um pedido do escritório, mais antigo, para ver as duas origens.
      requests.mine.add(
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
      );
      final services = await pumpClient(
        tester,
        requests: requests,
        clientRequests: repo,
        size: v.value.$1,
        location: AppRoutes.clientSharing,
      );
      services.clientRequestsHandoff.put(ClientRequestResult(rows));
      GoRouter.of(
        tester.element(find.byType(ClientHomePage)),
      ).go(AppRoutes.client);
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'meus-pedidos-pedido-feito-${v.key}');
    }, skip: skipReview);
  }

  // --- Responder a um pedido feito pela cliente ----------------------------

  for (final v in variants.entries) {
    testWidgets('responder-pedido-feito-${v.key}', (tester) async {
      await prepare(tester, v.value.$1, v.value.$2);
      const id = FakeResponsesRepository.requestId;
      final d = detail(id: id, message: note, policy: false);
      final requests = catalogRepo()
        ..details[id] = RequestDetail(
          id: id,
          clientId: d.clientId,
          clientName: d.clientName,
          officeId: d.officeId,
          officeName: d.officeName,
          typeCode: d.typeCode,
          typeName: d.typeName,
          typeNote: d.typeNote,
          origin: RequestOrigin.cliente,
          stage: RequestStage.created,
          allowPolicyConditions: false,
          message: note,
          authorName: d.clientName,
          createdAt: sentAt,
          accessWithdrawn: false,
          items: d.items,
        );
      final services = await pumpClient(
        tester,
        requests: requests,
        size: v.value.$1,
        location: AppRoutes.clientSharing,
      );
      services.clientRequestsHandoff.put(
        ClientRequestResult([
          ClientCreatedRequest(
            batchId: 'b1',
            requestId: id,
            officeId: d.officeId,
            officeName: d.officeName,
            typeCode: d.typeCode,
            typeName: d.typeName,
            createdAt: sentAt,
          ),
        ]),
      );
      GoRouter.of(
        tester.element(find.byType(ClientHomePage)),
      ).go(AppRoutes.clientRequest(id));
      await tester.pumpAndSettle();
      await growToFullPage(tester);
      await shoot(tester, 'responder-pedido-feito-${v.key}');
    }, skip: skipReview);
  }
}
