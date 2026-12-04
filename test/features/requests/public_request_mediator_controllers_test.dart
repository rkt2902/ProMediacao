// Tarefa 2 da 006a: máquinas de estado do mediador. Adesão (validação, n.º
// ASF de 9 dígitos, distrito por omissão, ligar, alterar, termos novos,
// suspenso, deixar de receber), a linha de Clientes (realce uma vez,
// contagem), a lista (vazia, a carregar, erro, offline, limite por hora,
// filtros, "Mostrar mais") e o resumo (indisponível, limite).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/requests/application/public_request_summary_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_adhesion_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_entry_controller.dart';
import 'package:promediacao/features/requests/application/public_requests_handoff.dart';
import 'package:promediacao/features/requests/application/public_requests_list_controller.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';

import 'fake_public_requests_repository.dart';

const _enabled = OfficePublicSettings(
  officeId: 'office-1',
  enabled: true,
  officeDistrict: 'porto',
  officeDistrictLabel: 'Porto',
  asfNumber: '407285113',
  typeCodes: ['automovel'],
  districts: ['porto', 'braga'],
  termsVersion: '2026-12-03',
  termsCurrentVersion: '2026-12-03',
  termsOutdated: false,
);

class _H {
  _H() {
    addTearDown(connectivity.dispose);
  }

  final repo = FakePublicRequestsRepository();
  final connectivity = AppConnectivity();
  final handoff = PublicRequestsHandoff();

  PublicRequestsAdhesionController adhesion() {
    final c = PublicRequestsAdhesionController(repo, connectivity, handoff);
    addTearDown(c.dispose);
    return c;
  }

  PublicRequestsEntryController entry() {
    final c = PublicRequestsEntryController(repo, connectivity, handoff);
    addTearDown(c.dispose);
    return c;
  }

  PublicRequestsListController list({int pageSize = 25}) {
    final c = PublicRequestsListController(
      repo,
      connectivity,
      pageSize: pageSize,
      now: () => DateTime.utc(2026, 12, 4, 15, 30),
    );
    addTearDown(c.dispose);
    return c;
  }

  PublicRequestSummaryController summary(String id) {
    final c = PublicRequestSummaryController(
      repo,
      connectivity,
      publicRequestId: id,
    );
    addTearDown(c.dispose);
    return c;
  }
}

void main() {
  group('adesão', () {
    test('n.º ASF: 9 dígitos, espaços ignorados', () {
      final n = PublicRequestsAdhesionController.normalizeAsf;
      expect(n('407 285 113'), '407285113');
      expect(n('407285113'), '407285113');
      expect(n('40728511'), isNull);
      expect(n('4072851130'), isNull);
      expect(n('40728511a'), isNull);
      expect(n(''), isNull);
    });

    test('ligar: validação no sítio, distrito por omissão, "A ligar…", '
        'duplo toque, depois o realce em Clientes', () async {
      final h = _H();
      final c = h.adhesion();
      expect(c.block, AdhesionBlock.loading);
      await c.start();
      expect(c.isEnabled, isFalse);
      expect(c.acceptsTerms, isTrue);
      expect(c.termsText?.version, '2026-12-03');
      expect(c.allDistricts.length, 3);
      expect(c.allTypes.length, 2);

      expect(await c.save(), isFalse);
      for (final f in AdhesionField.values) {
        expect(c.hasError(f), isTrue, reason: '$f');
      }
      c.setOfficeDistrict('porto');
      expect(c.selectedDistricts, ['porto'], reason: 'por omissão');
      c.setOfficeDistrict('braga');
      expect(c.selectedDistricts, ['braga'], reason: 'segue o do escritório');
      c.toggleDistrict('porto');
      c.setOfficeDistrict('lisboa');
      expect(c.selectedDistricts, ['braga', 'porto'], reason: 'já mexeu');
      c.setAsfNumber('407 285 11');
      expect(c.hasError(AdhesionField.asfNumber), isTrue);
      c.setAsfNumber('407 285 113');
      expect(c.hasError(AdhesionField.asfNumber), isFalse);
      c.toggleType('automovel');
      c.toggleType('inventado');
      expect(c.selectedTypes, ['automovel']);

      h.repo.gate = Completer<void>();
      final saving = c.save();
      await pumpEventQueue();
      expect(c.phase, AdhesionPhase.saving);
      expect(c.block, AdhesionBlock.saving);
      expect(c.canClose, isFalse);
      expect(await c.save(), isFalse, reason: 'duplo toque');
      c.toggleType('multirriscos_habitacao');
      expect(c.selectedTypes, ['automovel'], reason: 'inerte enquanto liga');
      h.repo.gate!.complete();
      expect(await saving, isTrue);
      expect(h.repo.saveCalls.length, 1);
      final call = h.repo.saveCalls.single;
      expect(call.asf, '407285113');
      expect(call.officeDistrict, 'lisboa');
      expect(call.districts, ['braga', 'porto']);
      expect(call.terms, '2026-12-03', reason: 'aceita ao ligar');
      expect(c.phase, AdhesionPhase.done);
      expect(c.isEnabled, isTrue);

      final e = h.entry();
      await e.start();
      expect(e.highlight, isTrue);
      e.clearHighlight();
      await e.refresh();
      expect(e.highlight, isFalse, reason: 'uma vez');
    });

    test(
      'alterar com os termos em dia: sem versão; termos novos: aceita',
      () async {
        final h = _H();
        h.repo.settingsValue = _enabled;
        final c = h.adhesion();
        await c.start();
        expect(c.isEnabled, isTrue);
        expect(c.officeDistrict, 'porto');
        expect(c.asfNumber, '407285113');
        expect(c.selectedDistricts, ['braga', 'porto']);
        expect(c.acceptsTerms, isFalse);
        c.toggleDistrict('lisboa');
        expect(await c.save(), isTrue);
        expect(h.repo.saveCalls.single.terms, isNull);

        // Os termos mudaram entretanto no servidor.
        h.repo.textList = [
          publicationText,
          const PublicRequestText(
            kind: PublicRequestTextKind.officeTerms,
            version: '2026-12-20',
            content: 'Novos',
          ),
        ];
        final c2 = h.adhesion();
        await c2.start();
        expect(c2.termsText?.version, '2026-12-20');
        h.repo.settingsValue = const OfficePublicSettings(
          officeId: 'office-1',
          enabled: true,
          officeDistrict: 'porto',
          asfNumber: '407285113',
          typeCodes: ['automovel'],
          districts: ['porto'],
          termsVersion: '2026-12-03',
          termsCurrentVersion: '2026-12-20',
        );
        await c2.reload();
        expect(c2.acceptsTerms, isTrue);
        expect(await c2.save(), isTrue);
        expect(h.repo.saveCalls.last.terms, '2026-12-20');
      },
    );

    test(
      'termos mudaram entre abrir e ligar: lê os novos e liga com eles',
      () async {
        final h = _H();
        final c = h.adhesion();
        await c.start();
        c.setOfficeDistrict('porto');
        c.setAsfNumber('407285113');
        c.toggleType('automovel');
        h.repo.textList = [
          publicationText,
          const PublicRequestText(
            kind: PublicRequestTextKind.officeTerms,
            version: '2026-12-20',
            content: 'Novos',
          ),
        ];
        expect(await c.save(), isFalse);
        expect(c.error, AdhesionError.termsOutdated);
        expect(c.termsText?.version, '2026-12-20');
        expect(await c.save(), isTrue);
        expect(h.repo.saveCalls.last.terms, '2026-12-20');
      },
    );

    test('erros do servidor: ASF no campo, campo recusado, rede', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      final c = h.adhesion();
      await c.start();
      h.repo.failNext['saveSettings'] = const PublicRequestFailure(
        PublicRequestFailureKind.invalidAsfNumber,
      );
      expect(await c.save(), isFalse);
      expect(c.hasError(AdhesionField.asfNumber), isTrue);
      c.setAsfNumber('407285114');
      expect(c.hasError(AdhesionField.asfNumber), isFalse);
      h.repo.failNext['saveSettings'] = const PublicRequestFailure(
        PublicRequestFailureKind.invalidInput,
        detail: 'districts',
      );
      expect(await c.save(), isFalse);
      expect(c.hasError(AdhesionField.districts), isTrue);
      h.repo.failNext['saveSettings'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      expect(await c.save(), isFalse);
      expect(c.error, AdhesionError.failed);
      expect(c.phase, AdhesionPhase.editing);
      expect(c.block, AdhesionBlock.offline);
      expect(c.asfNumber, '407285114', reason: 'nada perdido');
      h.connectivity.reportReachable();
      expect(await c.save(), isTrue);
    });

    test('suspenso: não pode ligar', () async {
      final h = _H();
      h.repo.settingsValue = const OfficePublicSettings(
        officeId: 'office-1',
        suspended: true,
      );
      final c = h.adhesion();
      await c.start();
      expect(c.block, AdhesionBlock.suspended);
      expect(await c.save(), isFalse);
      expect(h.repo.saveCalls, isEmpty);
    });

    test('suspenso entre abrir e ligar: erro e folha bloqueada', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      final c = h.adhesion();
      await c.start();
      h.repo.settingsValue = const OfficePublicSettings(
        officeId: 'office-1',
        enabled: true,
        suspended: true,
      );
      expect(await c.save(), isFalse);
      expect(c.error, AdhesionError.suspended);
      expect(c.block, AdhesionBlock.suspended);
    });

    test('deixar de receber: confirmação, efeito imediato e realce', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      final c = h.adhesion();
      await c.start();
      expect(c.openDisable(), isTrue);
      expect(c.phase, AdhesionPhase.confirmingDisable);
      c.dismissDisable();
      expect(c.phase, AdhesionPhase.editing);
      c.openDisable();
      h.repo.failNext['disable'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      expect(await c.confirmDisable(), isFalse);
      expect(c.error, AdhesionError.failed);
      expect(c.phase, AdhesionPhase.confirmingDisable);
      expect(await c.confirmDisable(), isTrue);
      expect(c.isEnabled, isFalse);
      expect(h.repo.settingsValue!.districts, [
        'porto',
        'braga',
      ], reason: 'guarda para voltar a ligar');
      expect(h.handoff.takeAdhesionSaved(), isTrue);
    });

    test('quem não é mediador com escritório: sem adesão', () async {
      final h = _H();
      h.repo.settingsValue = null;
      final c = h.adhesion();
      await c.start();
      expect(c.settings, isNull);
      expect(c.block, AdhesionBlock.loading);
    });
  });

  group('linha de Clientes', () {
    test('desligado: sem contagem; ligado: contagem e entrada', () async {
      final h = _H();
      final e = h.entry();
      await e.start();
      expect(e.enabled, isFalse);
      expect(e.showListEntry, isFalse);
      expect(h.repo.calls, isNot(contains('openCount')));
      h.repo.settingsValue = _enabled;
      h.repo.openCountValue = 6;
      await e.refresh();
      expect(e.showListEntry, isTrue);
      expect(e.openCount, 6);
      expect(e.typeCount, 1);
      expect(e.districtCount, 2);
    });
  });

  group('lista do mediador', () {
    test('sem adesão: "Ainda não recebe pedidos públicos" e não lê', () async {
      final h = _H();
      final c = h.list();
      await c.start();
      expect(c.load, PublicListLoad.notEnabled);
      expect(h.repo.listCalls, isEmpty);
    });

    test('a carregar, vazia e com linhas; filtros e "Mostrar mais"', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      final c = h.list(pageSize: 2);
      final started = c.start();
      expect(c.load, PublicListLoad.loading);
      await started;
      await pumpEventQueue();
      expect(c.isEmpty, isTrue);
      expect(c.typeOptions.single.label, 'Automóvel');
      expect([for (final o in c.districtOptions) o.label], ['Porto', 'Braga']);

      h.repo.mediatorItems = [
        for (final id in ['a', 'b', 'c']) mediatorRequest(id),
      ];
      await c.retry();
      expect(c.items.length, 2);
      expect(c.totalCount, 3);
      expect(c.loadedAt, DateTime.utc(2026, 12, 4, 15, 30));
      await c.loadMore();
      expect([for (final r in c.items) r.id], ['a', 'b', 'c']);
      expect(c.hasMore, isFalse);
      expect(h.repo.listCalls.last.offset, 2);

      c.setDistrictFilter('lisboa');
      await pumpEventQueue();
      expect(h.repo.listCalls.last.district, 'lisboa');
      expect(c.isEmpty, isTrue);
      c.setDistrictFilter(null);
      c.setTypeFilter('automovel');
      await pumpEventQueue();
      expect(h.repo.listCalls.last.type, 'automovel');
      expect(h.repo.listCalls.last.district, isNull);
      expect(c.items.length, 2);
    });

    test('erro, offline com a lista lida, volta da ligação', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      h.repo.mediatorItems = [mediatorRequest('a'), mediatorRequest('b')];
      h.repo.failNext['list'] = const PublicRequestFailure(
        PublicRequestFailureKind.unknown,
      );
      final c = h.list(pageSize: 1);
      await c.start();
      expect(c.load, PublicListLoad.error);
      await c.retry();
      expect(c.items.length, 1);
      h.repo.failNext['list'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      await c.loadMore();
      expect(c.moreFailed, isTrue);
      expect(c.items.length, 1, reason: 'o que já estava fica');
      expect(c.online, isFalse);
      expect(c.canLoadMore, isFalse);
      h.connectivity.reportReachable();
      expect(c.canLoadMore, isTrue);
    });

    test('limite por hora: aviso, sem "Mostrar mais"', () async {
      final h = _H();
      h.repo.settingsValue = _enabled;
      h.repo.mediatorItems = [mediatorRequest('a'), mediatorRequest('b')];
      final c = h.list(pageSize: 1);
      await c.start();
      h.repo.readLimitNext = MediatorPublicReadLimited(
        retryAt: DateTime.utc(2026, 12, 4, 16),
      );
      await c.loadMore();
      expect(c.readLimited, isTrue);
      expect(c.retryAt, DateTime.utc(2026, 12, 4, 16));
      expect(c.items.length, 1);
      expect(c.canLoadMore, isFalse);

      h.repo.readLimitNext = const MediatorPublicReadLimited();
      await c.reload();
      expect(c.readLimited, isTrue);
      expect(c.items, isEmpty);
      expect(c.isEmpty, isFalse, reason: 'não é "sem pedidos"');
    });
  });

  group('resumo do mediador', () {
    test('encontrado, indisponível, limite e erro', () async {
      final h = _H();
      h.repo.mediatorItems = [mediatorRequest('a')];
      final c = h.summary('a');
      await c.start();
      expect(c.load, PublicSummaryLoad.ready);
      expect(c.request!.summary.any((l) => l.simplified), isFalse);

      final gone = h.summary('x');
      await gone.start();
      expect(gone.load, PublicSummaryLoad.unavailable);

      h.repo.readLimitNext = const MediatorPublicReadLimited();
      final limited = h.summary('a');
      await limited.start();
      expect(limited.load, PublicSummaryLoad.readLimited);

      h.repo.failNext['summary'] = const PublicRequestFailure(
        PublicRequestFailureKind.network,
      );
      final failed = h.summary('a');
      await failed.start();
      expect(failed.load, PublicSummaryLoad.error);
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(failed.load, PublicSummaryLoad.ready);
      expect(
        h.repo.calls.where((n) => n == 'summary').length,
        5,
        reason: 'só lê ao abrir e quando a ligação volta',
      );
    });
  });
}
