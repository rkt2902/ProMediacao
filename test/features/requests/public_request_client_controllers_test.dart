// Tarefa 2 da 006a: máquinas de estado do cliente. Rascunho (respostas
// guardadas por pessoa e chave de idempotência), formulário (tipo, erros no
// sítio, limites antes, offline), pré-visualização ("a gerar", erro) e
// publicar ("A publicar…", limite no servidor, rede, offline, duplo toque,
// autorização nova), o pedido (aviso uma vez, cancelar), "Os meus pedidos"
// e a escolha do caminho.
import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/my_public_requests_controller.dart';
import 'package:promediacao/features/requests/application/new_request_choice_controller.dart';
import 'package:promediacao/features/requests/application/public_request_controller.dart';
import 'package:promediacao/features/requests/application/public_request_drafts.dart';
import 'package:promediacao/features/requests/application/public_request_form_controller.dart';
import 'package:promediacao/features/requests/application/public_request_preview_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_handoff.dart';
import 'package:promediacao/features/requests/data/public_request_draft_store.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import 'fake_client_requests_repository.dart';
import 'fake_public_requests_repository.dart';

typedef _Offices = FakeClientRequestsRepository;

class _H {
  _H({List<RequestableOffice>? offices, String user = 'u1'})
    : offices = _Offices(offices: offices) {
    userId = user;
    drafts = PublicRequestDrafts(
      store,
      () => userId,
      newKey: () => 'k${++keys}',
    );
    addTearDown(connectivity.dispose);
  }

  final repo = FakePublicRequestsRepository();
  final _Offices offices;
  final store = MemoryPublicRequestDraftStore();
  final connectivity = AppConnectivity();
  final handoff = PublicRequestsHandoff();
  late final PublicRequestDrafts drafts;
  String? userId;
  int keys = 0;

  PublicRequestFormController form({String? type}) {
    final c = PublicRequestFormController(
      repo,
      offices,
      drafts,
      connectivity,
      initialTypeCode: type,
    );
    addTearDown(c.dispose);
    return c;
  }

  PublicRequestPreviewController preview() {
    final c = PublicRequestPreviewController(
      repo,
      drafts,
      connectivity,
      handoff,
    );
    addTearDown(c.dispose);
    return c;
  }

  /// Formulário de Automóvel preenchido e submetido; devolve a
  /// pré-visualização já com o resumo.
  Future<PublicRequestPreviewController> readyPreview() async {
    final f = form();
    await f.start();
    f.chooseType('automovel');
    autoAnswers.forEach(f.setAnswer);
    expect(f.submit(), isTrue);
    final p = preview();
    await p.start();
    expect(p.load, PublicPreviewLoad.ready);
    return p;
  }
}

void main() {
  group('rascunho', () {
    test('guardado por pessoa no dispositivo; outra pessoa não o vê', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      f.setAnswer('district', 'braga');
      await pumpEventQueue();
      expect(h.store.values.keys, ['u1']);
      final saved = jsonDecode(h.store.values['u1']!) as Map;
      expect(saved['type'], 'automovel');
      expect((saved['answers'] as Map)['automovel'], {'district': 'braga'});

      h.userId = 'u2';
      h.drafts.forget();
      expect(h.drafts.current.typeCode, isNull);
      expect((await h.drafts.load()).typeCode, isNull);

      h.userId = 'u1';
      h.drafts.forget();
      final back = await h.drafts.load();
      expect(back.currentAnswers, {'district': 'braga'});
    });

    test('chave de idempotência: a mesma para as mesmas respostas (também '
        'depois de recarregar), nova quando mudam', () async {
      final h = _H();
      await h.drafts.load();
      final k1 = h.drafts.keyFor('automovel', {'a': '1', 'b': '2'});
      expect(h.drafts.keyFor('automovel', {'b': '2', 'a': '1'}), k1);
      await pumpEventQueue();
      h.drafts.forget();
      await h.drafts.load();
      expect(h.drafts.keyFor('automovel', {'a': '1', 'b': '2'}), k1);
      final k2 = h.drafts.keyFor('automovel', {'a': '1', 'b': '3'});
      expect(k2, isNot(k1));
      h.drafts.dropKey();
      expect(h.drafts.keyFor('automovel', {'a': '1', 'b': '3'}), isNot(k2));
    });

    test('rascunho estranho no dispositivo: começa vazio', () async {
      final h = _H();
      h.store.values['u1'] = 'não é json';
      expect((await h.drafts.load()).typeCode, isNull);
      expect(PublicRequestDraft.fromJson({'v': 9}).typeCode, isNull);
    });

    test('secções do formulário: ordem por assunto e campo condicional', () {
      expect(
        [for (final f in publicFormOrder(automovel, const {})) f.key],
        [
          'district',
          'age',
          'licence_years',
          'vehicle',
          'plate_year',
          'fuel',
          'use',
          'garage',
          'claims',
          'cover',
          'renewal_month',
        ],
      );
      final casa = publicFormSections(multirriscos, {'tenure': 'arrendatario'});
      expect(
        [for (final s in casa) s.section],
        [
          PublicFormSection.home,
          PublicFormSection.policyholder,
          PublicFormSection.capitals,
        ],
      );
      expect([for (final f in casa.last.fields) f.key], ['contents_capital']);
      final other = PublicRequestType(
        code: 'novo',
        name: 'Novo',
        sortOrder: 9,
        fields: automovel.fields.take(2).toList(),
      );
      expect(
        publicFormSections(other, const {}).single.section,
        PublicFormSection.other,
      );
    });
  });

  group('formulário', () {
    test('a carregar, sem tipo, com tipo e contagem', () async {
      final h = _H(offices: const []);
      final f = h.form();
      expect(f.block, PublicFormBlock.loading);
      await f.start();
      expect(f.types.length, 2);
      expect(f.hasOffices, isFalse, reason: 'variante sem escritórios');
      expect(f.block, PublicFormBlock.noType);
      expect(f.submit(), isFalse);

      f.chooseType('automovel');
      expect(f.block, isNull);
      expect(f.questionCount, 11);
      expect(f.answeredCount, 0);
      f.setAnswer('district', 'braga');
      f.setAnswer('fuel', 'diesel inventado');
      expect(f.answeredCount, 1, reason: 'só valores da lista');
    });

    test('incompleto: erros no sítio, pela ordem do formulário', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      expect(f.hasOffices, isTrue);
      f.chooseType('automovel');
      for (final MapEntry(:key, :value) in autoAnswers.entries) {
        if (key != 'plate_year' && key != 'fuel') f.setAnswer(key, value);
      }
      expect(f.hasError('fuel'), isFalse, reason: 'antes de carregar');
      expect(f.submit(), isFalse);
      expect(
        [for (final m in f.missing) m.label],
        ['Ano da matrícula', 'Combustível'],
      );
      expect(f.firstMissing?.key, 'plate_year');
      expect(f.hasError('fuel'), isTrue);
      f.setAnswer('fuel', 'gasolina');
      expect(f.hasError('fuel'), isFalse);
      f.setAnswer('plate_year', '2019_2020');
      expect(f.submit(), isTrue);
      final sub = h.drafts.current.submission!;
      expect(sub.typeCode, 'automovel');
      expect(sub.answers['fuel'], 'gasolina');
      expect(sub.answers.containsKey('renewal_month'), isFalse);
    });

    test('mudar uma resposta esquece a submissão', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      autoAnswers.forEach(f.setAnswer);
      expect(f.submit(), isTrue);
      expect(h.drafts.current.submission, isNotNull);
      f.setAnswer('fuel', 'gasolina');
      expect(h.drafts.current.submission, isNull);
    });

    test('Multirriscos: o capital do edifício só para proprietários; volta '
        'se mudar de novo', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('multirriscos_habitacao');
      f.setAnswer('tenure', 'proprietario');
      f.setAnswer('building_capital', '150000');
      expect(f.questionCount, 11);
      f.setAnswer('tenure', 'arrendatario');
      expect(f.questionCount, 10);
      expect(f.answersToSend.containsKey('building_capital'), isFalse);
      f.setAnswer('tenure', 'proprietario');
      expect(f.answersToSend['building_capital'], '150000');
    });

    test('trocar de tipo guarda as respostas do outro', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      f.setAnswer('district', 'braga');
      f.chooseType('multirriscos_habitacao');
      expect(f.answers, isEmpty);
      f.chooseType('automovel');
      expect(f.answerFor('district'), 'braga');
    });

    test('respostas guardadas voltam ao abrir de novo; ?tipo= escolhe o '
        'tipo', () async {
      final h = _H();
      final f1 = h.form();
      await f1.start();
      f1.chooseType('automovel');
      f1.setAnswer('age', '40_49');
      final f2 = h.form();
      await f2.start();
      expect(f2.typeCode, 'automovel');
      expect(f2.answerFor('age'), '40_49');
      final f3 = h.form(type: 'multirriscos_habitacao');
      await f3.start();
      expect(f3.typeCode, 'multirriscos_habitacao');
      final f4 = h.form(type: 'vida');
      await f4.start();
      expect(f4.typeCode, 'multirriscos_habitacao', reason: 'tipo não público');
    });

    test('limite antes: botão desativado com a data', () async {
      final h = _H();
      h.repo.quotas = [
        PublicRequestQuota(
          typeCode: 'automovel',
          typeName: 'Automóvel',
          openCount: 2,
          retryAt: DateTime.utc(2026, 12, 18),
          canPublish: false,
        ),
      ];
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      expect(f.block, PublicFormBlock.limit);
      expect(f.retryAt, DateTime.utc(2026, 12, 18));
      f.chooseType('multirriscos_habitacao');
      expect(f.block, isNull);
    });

    test('perguntas não carregaram: erro, as respostas ficam; offline e '
        'volta da ligação', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      f.setAnswer('district', 'braga');

      h.repo.failNext['catalog'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      final g = h.form();
      await g.start();
      expect(g.catalogLoad, RequestsLoad.error);
      expect(g.block, PublicFormBlock.loading);
      expect(g.answerFor('district'), isNull, reason: 'sem catálogo');
      expect(h.drafts.current.currentAnswers, {'district': 'braga'});
      await g.retry();
      expect(g.catalogLoad, RequestsLoad.ready);
      expect(g.answerFor('district'), 'braga');

      // Offline: continua a responder; só o botão fica desativado.
      h.connectivity.reportNetworkFailure();
      f.setAnswer('age', '30_39');
      expect(f.answerFor('age'), '30_39');
      expect(f.block, PublicFormBlock.offline);
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(f.block, isNull);
    });
  });

  group('pré-visualização e publicar', () {
    test('sem submissão: volta ao formulário', () async {
      final h = _H();
      final p = h.preview();
      await p.start();
      expect(p.load, PublicPreviewLoad.noSubmission);
      expect(p.block, PublicPublishBlock.noSummary);
    });

    test('"A gerar o resumo…", depois a folha com as marcas', () async {
      final h = _H();
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      autoAnswers.forEach(f.setAnswer);
      f.submit();
      final p = h.preview();
      final started = p.start();
      expect(p.load, PublicPreviewLoad.loading);
      expect(p.block, PublicPublishBlock.loading);
      await started;
      expect(p.load, PublicPreviewLoad.ready);
      expect(p.typeName, 'Automóvel');
      expect(p.districtLabel, 'Braga');
      expect(p.hasSimplifications, isTrue);
      expect(p.consentText?.version, '2026-12-03');
      expect(p.canPublish, isTrue);
      expect(h.repo.calls, containsAll(['preview', 'texts', 'quota']));
    });

    test('erro ao gerar: Publicar desativado; Tentar de novo', () async {
      final h = _H();
      h.repo.failNext['preview'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      autoAnswers.forEach(f.setAnswer);
      f.submit();
      final p = h.preview();
      await p.start();
      expect(p.load, PublicPreviewLoad.error);
      expect(p.block, PublicPublishBlock.noSummary);
      expect(await p.publish(), isNull);
      await p.retry();
      expect(p.load, PublicPreviewLoad.ready);
    });

    test('catálogo mudou: respostas recusadas, volta ao formulário', () async {
      final h = _H();
      h.repo.failNext['preview'] = const PublicRequestFailure(
        PublicRequestFailureKind.invalidAnswer,
        detail: 'fuel',
      );
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      autoAnswers.forEach(f.setAnswer);
      f.submit();
      final p = h.preview();
      await p.start();
      expect(p.error, PublicPublishError.answersRejected);
    });

    test('publicar: "A publicar…", duplo toque não duplica, depois o '
        'handoff e o rascunho limpo', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.gate = Completer<void>();
      final first = p.publish();
      await pumpEventQueue();
      expect(p.publishing, isTrue);
      expect(p.block, PublicPublishBlock.publishing);
      expect(p.canEdit, isFalse);
      expect(await p.publish(), isNull, reason: 'duplo toque');
      h.repo.gate!.complete();
      final r = await first;
      expect(r, isNotNull);
      expect(h.repo.publishCalls.length, 1);
      expect(h.repo.publishCalls.single.consentVersion, '2026-12-03');
      expect(h.repo.publishCalls.single.answers, autoAnswers);
      expect(p.result?.publicRequestId, r!.publicRequestId);
      expect(p.block, PublicPublishBlock.published);
      expect(h.handoff.takePublished('outro'), isNull);
      expect(h.handoff.takePublished(r.publicRequestId), same(r));
      expect(h.handoff.takePublished(r.publicRequestId), isNull, reason: '1x');
      expect(h.drafts.current.answersFor('automovel'), isEmpty);
      expect(h.drafts.current.submission, isNull);
      expect(h.drafts.current.publishKey, isNull);
    });

    test('rede: nada publicado, as respostas mantêm-se; Tentar de novo com '
        'a mesma chave (replayed, sem duplicar)', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.loseNextResponse = true;
      expect(await p.publish(), isNull);
      expect(p.error, PublicPublishError.network);
      expect(h.connectivity.online, isFalse);
      expect(p.block, PublicPublishBlock.offline);
      expect(h.drafts.current.submission, isNotNull);

      h.connectivity.reportReachable();
      final r = await p.publish();
      expect(r!.replayed, isTrue);
      expect(h.repo.createdCount, 1);
      expect(
        {for (final c in h.repo.publishCalls) c.key}.length,
        1,
        reason: 'a mesma chave nas duas tentativas',
      );
    });

    test('recarregar a pré-visualização mantém a chave', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.loseNextResponse = true;
      await p.publish();
      h.connectivity.reportReachable();
      await pumpEventQueue();
      h.drafts.forget();
      final p2 = h.preview();
      await p2.start();
      final r = await p2.publish();
      expect(r!.replayed, isTrue);
      expect(h.repo.createdCount, 1);
    });

    test('limite no servidor: nada criado, só "Ver os meus pedidos"', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.limitNext = PublicRequestLimited(
        PublicRequestLimit.monthly,
        retryAt: DateTime.utc(2026, 12, 18),
      );
      expect(await p.publish(), isNull);
      expect(p.error, PublicPublishError.limit);
      expect(p.limit, PublicRequestLimit.monthly);
      expect(p.retryAt, DateTime.utc(2026, 12, 18));
      expect(p.block, PublicPublishBlock.limit);
      expect(await p.publish(), isNull);
      expect(h.repo.publishCalls.length, 1);
      expect(h.drafts.current.submission, isNotNull, reason: 'guardadas');
    });

    test('limite global: erro próprio, sem bloquear Publicar', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.limitNext = const PublicRequestLimited(PublicRequestLimit.global);
      expect(await p.publish(), isNull);
      expect(p.error, PublicPublishError.globalLimit);
      expect(p.retryAt, isNull);
      expect(p.block, isNot(PublicPublishBlock.limit));
      // Tentar de novo volta a chamar o servidor.
      expect(await p.publish(), isNotNull);
      expect(h.repo.publishCalls.length, 2);
    });

    test('limite antes: Publicar desativado', () async {
      final h = _H();
      h.repo.quotas = [
        const PublicRequestQuota(
          typeCode: 'automovel',
          typeName: 'Automóvel',
          count30d: 5,
          canPublish: false,
        ),
      ];
      final f = h.form();
      await f.start();
      f.chooseType('automovel');
      // O formulário já o diz; a pré-visualização aberta por endereço também.
      expect(f.block, PublicFormBlock.limit);
      autoAnswers.forEach(f.setAnswer);
      h.drafts.save(
        h.drafts.current.copyWith(
          submission: const PublicRequestSubmission(
            typeCode: 'automovel',
            typeName: 'Automóvel',
            answers: autoAnswers,
          ),
        ),
      );
      final p = h.preview();
      await p.start();
      expect(p.block, PublicPublishBlock.limit);
    });

    test('autorização nova: lê o texto novo e publica com ele', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.textList = [
        const PublicRequestText(
          kind: PublicRequestTextKind.publication,
          version: '2026-12-10',
          content: 'Nova',
        ),
      ];
      expect(await p.publish(), isNull);
      expect(p.error, PublicPublishError.consentOutdated);
      expect(p.consentText?.version, '2026-12-10');
      final r = await p.publish();
      expect(r, isNotNull);
      expect(h.repo.publishCalls.last.consentVersion, '2026-12-10');
    });

    test('email por confirmar, sessão errada e chave reutilizada', () async {
      final h = _H();
      final p = await h.readyPreview();
      h.repo.failNext['publish'] = const PublicRequestFailure(
        PublicRequestFailureKind.emailNotConfirmed,
      );
      await p.publish();
      expect(p.error, PublicPublishError.emailNotConfirmed);
      h.repo.failNext['publish'] = const PublicRequestFailure(
        PublicRequestFailureKind.notAuthorized,
      );
      await p.publish();
      expect(p.error, PublicPublishError.notAuthorized);
      final key = h.drafts.current.publishKey;
      h.repo.failNext['publish'] = const PublicRequestFailure(
        PublicRequestFailureKind.idempotencyKeyReused,
      );
      await p.publish();
      expect(p.error, PublicPublishError.unknown);
      await p.publish();
      expect(h.repo.publishCalls.last.key, isNot(key), reason: 'chave nova');
    });
  });

  group('pedido público', () {
    Future<(FakePublicRequestsRepository, PublicRequestController, _H)> open({
      bool publish = true,
    }) async {
      final h = _H();
      final p = await h.readyPreview();
      final r = await p.publish();
      final c = PublicRequestController(
        h.repo,
        h.connectivity,
        h.handoff,
        publicRequestId: r!.publicRequestId,
        now: () => DateTime.utc(2026, 12, 4, 10, 5),
      );
      addTearDown(c.dispose);
      await c.start();
      return (h.repo, c, h);
    }

    test('aviso "Pedido publicado." só na chegada', () async {
      final (repo, c, h) = await open();
      expect(c.load, PublicRequestLoad.ready);
      expect(c.published, isNotNull);
      expect(c.detail!.summary.any((l) => l.simplified), isTrue);
      final again = PublicRequestController(
        repo,
        h.connectivity,
        h.handoff,
        publicRequestId: c.publicRequestId,
      );
      addTearDown(again.dispose);
      await again.start();
      expect(again.published, isNull);
    });

    test('não encontrado e erro', () async {
      final h = _H();
      final c = PublicRequestController(
        h.repo,
        h.connectivity,
        h.handoff,
        publicRequestId: 'outro',
      );
      addTearDown(c.dispose);
      await c.start();
      expect(c.load, PublicRequestLoad.notFound);
      h.repo.failNext['mineById'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      await c.reload();
      expect(c.load, PublicRequestLoad.error);
    });

    test(
      'cancelar: confirmação, "A cancelar…", duplo toque, cancelado',
      () async {
        final (repo, c, _) = await open();
        expect(c.showCancel, isTrue);
        expect(c.openCancel(), isTrue);
        expect(c.cancelPhase, PublicCancelPhase.confirming);
        repo.gate = Completer<void>();
        final done = c.confirmCancel();
        await pumpEventQueue();
        expect(c.cancelPhase, PublicCancelPhase.cancelling);
        expect(await c.confirmCancel(), isFalse, reason: 'duplo toque');
        c.dismissCancel();
        expect(c.cancelPhase, PublicCancelPhase.cancelling);
        repo.gate!.complete();
        expect(await done, isTrue);
        expect(repo.calls.where((n) => n == 'cancel').length, 1);
        expect(c.cancelPhase, PublicCancelPhase.idle);
        expect(c.detail!.request.status, PublicRequestStatus.cancelled);
        expect(c.showCancel, isFalse);
        expect(c.published, isNull);
      },
    );

    test('erro ao cancelar: fica publicado e a folha aberta', () async {
      final (repo, c, _) = await open();
      c.openCancel();
      repo.failNext['cancel'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      expect(await c.confirmCancel(), isFalse);
      expect(c.cancelPhase, PublicCancelPhase.confirming);
      expect(c.cancelError, PublicCancelError.failed);
      expect(c.detail!.request.status, PublicRequestStatus.waiting);
    });

    test('o prazo passou entretanto: mostra o estado real', () async {
      final (repo, c, _) = await open();
      c.openCancel();
      repo.setStatus(c.publicRequestId, PublicRequestStatus.noOffers);
      expect(await c.confirmCancel(), isFalse);
      expect(c.cancelError, PublicCancelError.closed);
      expect(c.cancelPhase, PublicCancelPhase.idle);
      expect(c.detail!.request.status, PublicRequestStatus.noOffers);
      expect(c.showCancel, isFalse);
    });

    test(
      'offline: Cancelar desativado; o pedido lido fica com a hora',
      () async {
        final (repo, c, h) = await open();
        repo.failNext['mineById'] = const PublicRequestFailure(
          PublicRequestFailureKind.network,
        );
        await c.reload(silent: true);
        expect(c.load, PublicRequestLoad.ready);
        expect(c.online, isFalse);
        expect(c.canCancel, isFalse);
        expect(c.openCancel(), isFalse);
        expect(c.loadedAt, DateTime.utc(2026, 12, 4, 10, 5));
        h.connectivity.reportReachable();
        expect(c.canCancel, isTrue);
      },
    );
  });

  group('os meus pedidos públicos', () {
    test('vazio, lista, contagens e "Mostrar mais"', () async {
      final h = _H();
      final c = MyPublicRequestsController(h.repo, h.connectivity, pageSize: 2);
      addTearDown(c.dispose);
      await c.start();
      expect(c.isEmpty, isTrue);
      for (final id in ['a', 'b', 'c']) {
        h.repo.stored[id] = MyPublicRequestDetail(
          request: myRequest(
            id,
            status: id == 'a'
                ? PublicRequestStatus.cancelled
                : PublicRequestStatus.waiting,
          ),
          consentVersion: 'v',
          summary: const [],
        );
      }
      await c.reload();
      expect(c.totalCount, 3);
      expect(c.ongoingCount, 2);
      expect(c.items.length, 2);
      expect(c.hasMore, isTrue);
      await c.loadMore();
      expect([for (final r in c.items) r.id], ['c', 'b', 'a']);
      expect(c.hasMore, isFalse);
    });

    test('erro; "Mostrar mais" falhado guarda o que havia', () async {
      final h = _H();
      final c = MyPublicRequestsController(h.repo, h.connectivity, pageSize: 1);
      addTearDown(c.dispose);
      h.repo.failNext['mine'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      await c.start();
      expect(c.load, RequestsLoad.error);
      h.repo.stored['a'] = MyPublicRequestDetail(
        request: myRequest('a'),
        consentVersion: 'v',
        summary: const [],
      );
      h.repo.stored['b'] = MyPublicRequestDetail(
        request: myRequest('b'),
        consentVersion: 'v',
        summary: const [],
      );
      await c.reload();
      h.repo.failNext['mine'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      await c.loadMore();
      expect(c.moreFailed, isTrue);
      expect(c.items.length, 1);
      expect(c.canLoadMore, isFalse, reason: 'offline');
    });
  });

  group('escolha do caminho', () {
    NewRequestChoiceController choice(_H h) {
      final c = NewRequestChoiceController(h.offices, h.connectivity);
      addTearDown(c.dispose);
      return c;
    }

    test('com escritórios ativos: os dois caminhos', () async {
      final h = _H();
      final c = choice(h);
      expect(c.state, NewRequestChoice.loading);
      await c.start();
      expect(c.state, NewRequestChoice.choose);
      expect(c.activeOfficeNames, ['Ribeira Seguros', 'Atlântico Mediação']);
      expect(c.hasNoActiveOffice, isFalse);
    });

    test(
      'só retirados ou pendentes: também a escolha (decisão do gate)',
      () async {
        final h = _H(offices: [_Offices.sintra, _Offices.porto]);
        final c = choice(h);
        await c.start();
        expect(c.state, NewRequestChoice.choose);
        expect(c.hasNoActiveOffice, isTrue);
      },
    );

    test('nunca partilhou: vai logo para o pedido público', () async {
      final h = _H(offices: const []);
      final c = choice(h);
      await c.start();
      expect(c.state, NewRequestChoice.publicOnly);
    });

    test('erro e volta da ligação', () async {
      final h = _H();
      h.offices.failNext = const ClientRequestFailure(
        ClientRequestFailureKind.network,
      );
      final c = choice(h);
      await c.start();
      expect(c.state, NewRequestChoice.error);
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(c.state, NewRequestChoice.choose);
    });
  });
}
