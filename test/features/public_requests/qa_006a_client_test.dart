// QA 006a (tarefa 5), lado do cliente: rascunho no dispositivo ao sair da
// conta (computador partilhado) e o texto do erro de rede depois de o
// servidor ter publicado. Os testes marcados com `skip` documentam bugs
// abertos (BUG-1 e BUG-2 de docs/features/006-pedido-publico/05-qa.md):
// tirar o `skip` quando o dono corrigir.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/app_scope.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/auth/data/password_prompt_store.dart';
import 'package:promediacao/features/auth/domain/auth_models.dart';
import 'package:promediacao/features/public_requests/presentation/public_requests_copy.dart';
import 'package:promediacao/features/requests/application/public_request_drafts.dart';
import 'package:promediacao/features/requests/application/public_request_form_controller.dart';
import 'package:promediacao/features/requests/application/public_request_preview_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_handoff.dart';
import 'package:promediacao/features/requests/data/public_request_draft_store.dart';

import '../auth/auth_test_helpers.dart';
import '../requests/fake_client_requests_repository.dart';
import '../requests/fake_public_requests_repository.dart';

const _client = AppSession(
  userId: 'u-cliente',
  role: AppRole.cliente,
  email: 'maria@exemplo.pt',
  method: SignInMethod.link,
);

Future<(AppServices, MemoryPublicRequestDraftStore)> _services() async {
  final store = MemoryPublicRequestDraftStore();
  final auth = FakeAuthRepository(session: _client);
  final services = AppServices(
    auth: auth,
    prompts: MemoryPasswordPromptStore(),
    connectivity: AppConnectivity(probe: auth.isReachable),
    publicRequestDraftStore: store,
  );
  await services.session.start();
  addTearDown(services.dispose);
  return (services, store);
}

void main() {
  group('rascunho no dispositivo', () {
    test('com sessão: as respostas ficam guardadas por pessoa', () async {
      final (s, store) = await _services();
      await s.publicRequestDrafts.load();
      s.publicRequestDrafts.save(
        const PublicRequestDraft(
          typeCode: 'automovel',
          answers: {
            'automovel': {'district': 'braga', 'age': '30_39'},
          },
        ),
      );
      await pumpEventQueue();
      expect(store.values.keys, ['u-cliente']);
    });

    test(
      'BUG-1: "Sair" apaga o rascunho guardado neste dispositivo',
      () async {
        final (s, store) = await _services();
        await s.publicRequestDrafts.load();
        s.publicRequestDrafts.save(
          const PublicRequestDraft(
            typeCode: 'automovel',
            answers: {
              'automovel': {'district': 'braga', 'age': '30_39'},
            },
          ),
        );
        await pumpEventQueue();
        await s.session.signOut();
        await pumpEventQueue();
        // Hoje só a memória é esquecida (`forget`); o guardado fica no
        // armazenamento do navegador com o id da pessoa na chave.
        expect(store.values, isEmpty);
      },
      skip:
          'BUG-1 aberto (tarefa 2: app_scope.dart / public_request_drafts.dart)',
    );
  });

  group('publicar com a resposta perdida', () {
    late MemoryPublicRequestDraftStore store;
    late PublicRequestDrafts drafts;
    late FakePublicRequestsRepository repo;
    late AppConnectivity connectivity;
    var keys = 0;

    setUp(() {
      store = MemoryPublicRequestDraftStore();
      drafts = PublicRequestDrafts(
        store,
        () => 'u1',
        newKey: () => 'k${++keys}',
      );
      repo = FakePublicRequestsRepository();
      connectivity = AppConnectivity();
      addTearDown(connectivity.dispose);
    });

    Future<PublicRequestPreviewController> ready() async {
      final f = PublicRequestFormController(
        repo,
        FakeClientRequestsRepository(),
        drafts,
        connectivity,
      );
      addTearDown(f.dispose);
      await f.start();
      f.chooseType('automovel');
      autoAnswers.forEach(f.setAnswer);
      expect(f.submit(), isTrue);
      final p = PublicRequestPreviewController(
        repo,
        drafts,
        connectivity,
        PublicRequestsHandoff(),
      );
      addTearDown(p.dispose);
      await p.start();
      return p;
    }

    test('o servidor publicou e a resposta perdeu-se: o pedido existe, '
        'a repetição com a mesma chave não duplica', () async {
      final p = await ready();
      repo.loseNextResponse = true;
      expect(await p.publish(), isNull);
      expect(p.error, PublicPublishError.network);
      expect(repo.createdCount, 1, reason: 'o servidor gravou');
      connectivity.reportReachable();
      expect((await p.publish())!.replayed, isTrue);
      expect(repo.createdCount, 1);
    });

    test(
      'BUG-2: o texto do erro de rede não afirma "Nada foi publicado"',
      () async {
        final p = await ready();
        repo.loseNextResponse = true;
        await p.publish();
        expect(p.error, PublicPublishError.network);
        expect(repo.createdCount, 1);
        // Com a resposta perdida não se sabe se publicou: o texto não pode
        // dizer que nada foi publicado (lição da 005a, BUG-7/R2).
        expect(
          PublicRequestsCopy.publishNetwork,
          isNot(contains('Nada foi publicado')),
        );
        expect(
          PublicRequestsCopy.publishUnknown,
          isNot(contains('Nada foi publicado')),
        );
      },
      skip: 'BUG-2 aberto (designer decide o texto; tarefa 3 muda a copy)',
    );
  });
}
