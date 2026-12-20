// 008 F1: controladores da lista, do detalhe e do formulário (estados, 1.2,
// 1.4, 2.2, 3.3, 3.4, 4.5, offline).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/app/connectivity.dart';
import 'package:promediacao/features/insurances/application/insurance_detail_controller.dart';
import 'package:promediacao/features/insurances/application/insurance_form_controller.dart';
import 'package:promediacao/features/insurances/application/insurances_controller.dart';
import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';

import '../../requests/fake_public_requests_repository.dart';
import '../../requests/fake_requests_repository.dart';
import 'fake_insurances_repository.dart';

const _network = InsuranceFailure(InsuranceFailureKind.network);

class _H {
  _H() {
    list = InsurancesController(
      repo,
      connectivity,
      now: () => DateTime(2026, 12, 16, 10, 32),
    );
    addTearDown(list.dispose);
    addTearDown(connectivity.dispose);
  }

  final repo = FakeInsurancesRepository();
  final connectivity = AppConnectivity();
  late final InsurancesController list;
  int keys = 0;

  /// Os 5 seguros da Maria (03-design): Pets já passada.
  void seed() {
    repo.sample(id: 'auto', renewal: DateTime(2027, 1, 9));
    repo.sample(
      id: 'casa',
      typeCode: 'multirriscos_habitacao',
      insurer: 'ageas',
      renewal: DateTime(2027, 2, 3),
    );
    repo.sample(
      id: 'saude',
      typeCode: 'saude',
      insurer: 'medis',
      renewal: DateTime(2027, 4, 1),
    );
    repo.sample(
      id: 'outra',
      typeCode: 'vida',
      insurer: otherInsurerCode,
      insurerOther: 'Mútua dos Pescadores',
      renewal: DateTime(2027, 6, 30),
    );
    repo.sample(
      id: 'pets',
      typeCode: 'pets',
      insurer: 'allianz',
      renewal: DateTime(2026, 12, 4),
    );
  }

  InsuranceFormController form({String? type, String? insurer}) {
    final c = InsuranceFormController.create(
      list,
      connectivity,
      typeCode: type,
      insurer: insurer,
      newKey: () => 'k${++keys}',
    );
    addTearDown(c.dispose);
    return c;
  }

  void fill(
    InsuranceFormController c, {
    String type = 'automovel',
    String insurer = 'fidelidade',
    String day = '9',
    String month = '1',
    String year = '2027',
  }) {
    c
      ..setType(type)
      ..setInsurer(insurer)
      ..setDay(day)
      ..setMonth(month)
      ..setYear(year);
  }
}

void main() {
  group('lista (InsurancesController)', () {
    test(
      'lê lista e opções; grupos 60 dias / mais tarde / a atualizar',
      () async {
        final h = _H()..seed();
        expect(h.list.load, InsurancesLoad.idle);
        final f = h.list.ensureLoaded();
        expect(h.list.isLoading, isTrue);
        await f;
        expect(h.list.load, InsurancesLoad.ready);
        expect(
          [for (final i in h.list.items) i.id],
          ['auto', 'casa', 'saude', 'outra', 'pets'],
        );
        expect([for (final i in h.list.soon) i.id], ['auto', 'casa']);
        expect([for (final i in h.list.later) i.id], ['saude', 'outra']);
        expect([for (final i in h.list.toUpdate) i.id], ['pets']);
        expect(h.list.next?.id, 'auto');
        expect(h.list.options?.types, isNotEmpty);
        expect(h.list.syncedAt, DateTime(2026, 12, 16, 10, 32));
      },
    );

    test('vazio (2.3)', () async {
      final h = _H();
      await h.list.ensureLoaded();
      expect(h.list.isEmpty, isTrue);
      expect(h.list.next, isNull);
    });

    test(
      'erro sem nada lido: isError; "Tentar de novo" lê outra vez',
      () async {
        final h = _H()..seed();
        h.repo.failNext['list'] = _network;
        await h.list.ensureLoaded();
        expect(h.list.isError, isTrue);
        expect(h.connectivity.online, isFalse);
        h.connectivity.reportReachable(); // ligação de volta: relê sozinho
        await pumpEventQueue();
        expect(h.list.isError, isFalse);
        expect(h.list.items, hasLength(5));
      },
    );

    test('BUG-5: a releitura automática que falha por rede não volta a '
        'declarar "sem rede" (sem ciclo com o sino)', () async {
      final h = _H()..seed();
      h.repo.failNext['list'] = _network;
      await h.list.ensureLoaded();
      expect(h.connectivity.online, isFalse);
      // Outro pedido (o contador do sino) responde: "voltou". A lista relê
      // uma vez e volta a falhar por rede.
      h.repo.failNext['list'] = _network;
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(h.list.isError, isTrue);
      expect(h.connectivity.online, isTrue);
      expect(h.repo.calls.where((m) => m == 'list'), hasLength(2));
      // Sem nova mudança de ligação, nada relê sozinho.
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(h.repo.calls.where((m) => m == 'list'), hasLength(2));
      // "Tentar de novo" continua a declarar "sem rede" se falhar.
      h.repo.failNext['list'] = _network;
      await h.list.refresh();
      expect(h.connectivity.online, isFalse);
      // E a ligação voltar relê outra vez.
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(h.list.isError, isFalse);
      expect(h.list.items, hasLength(5));
    });

    test(
      'offline depois de ler: mantém o último estado (stale), sem editar',
      () async {
        final h = _H()..seed();
        await h.list.ensureLoaded();
        h.repo.failNext['list'] = _network;
        await h.list.refresh();
        expect(h.list.stale, isTrue);
        expect(h.list.isError, isFalse);
        expect(h.list.items, hasLength(5));
        expect(h.list.canChange, isFalse);
      },
    );

    test('limite de 30: limitReached', () async {
      final h = _H();
      for (var i = 0; i < 30; i++) {
        h.repo.sample(renewal: DateTime(2027, 1, 1 + i));
      }
      await h.list.ensureLoaded();
      expect(h.list.limitReached, isTrue);
    });

    test(
      'reset (outra sessão): nada fica e respostas antigas são ignoradas',
      () async {
        final h = _H()..seed();
        final f = h.list.refresh();
        h.list.reset();
        await f;
        expect(h.list.items, isEmpty);
        expect(h.list.load, InsurancesLoad.idle);
      },
    );

    test('findExisting (6.2): mesmo tipo e seguradora', () async {
      final h = _H()..seed();
      expect(
        (await h.list.findExisting(
          typeCode: 'automovel',
          insurer: 'fidelidade',
        ))?.id,
        'auto',
      );
      expect(
        await h.list.findExisting(typeCode: 'automovel', insurer: 'ageas'),
        isNull,
      );
      expect(
        (await h.list.findExisting(
          typeCode: 'vida',
          insurer: otherInsurerCode,
          insurerOther: ' mútua dos pescadores ',
        ))?.id,
        'outra',
      );
    });
  });

  group('detalhe (InsuranceDetailController)', () {
    InsuranceDetailController detail(_H h, String id, {bool sameType = false}) {
      final requests = FakeRequestsRepository();
      if (sameType) {
        requests.mine.addAll([
          _myRequest('r1', 'automovel'),
          _myRequest('r2', 'saude'),
        ]);
      }
      final c = InsuranceDetailController(
        id,
        h.list,
        h.connectivity,
        requests: sameType ? requests : null,
        publicRequests: sameType ? FakePublicRequestsRepository() : null,
      );
      addTearDown(c.dispose);
      return c;
    }

    test('abre logo com a linha da lista e confirma no servidor', () async {
      final h = _H()..seed();
      await h.list.ensureLoaded();
      final c = detail(h, 'auto');
      final f = c.start();
      expect(c.state, InsuranceDetailState.ready);
      expect(c.insurance?.typeName, 'Automóvel');
      await f;
      expect(h.repo.calls, contains('get'));
    });

    test('3.4: seguro de outro cliente = "já não existe" e lista', () async {
      final h = _H()..seed();
      final c = detail(h, 'seguro-de-outro');
      await c.start();
      expect(c.state, InsuranceDetailState.gone);
      expect(c.insurance, isNull);
      expect(h.list.takeNotice()?.kind, InsurancesNoticeKind.gone);
    });

    test(
      '4.5: aviso de um seguro apagado (lista lida antes) sai da lista',
      () async {
        final h = _H()..seed();
        await h.list.ensureLoaded();
        await h.repo.delete('casa'); // apagado noutro dispositivo
        final c = detail(h, 'casa');
        await c.start();
        expect(c.state, InsuranceDetailState.gone);
        expect(h.list.byId('casa'), isNull);
        expect(h.list.takeNotice()?.kind, InsurancesNoticeKind.gone);
      },
    );

    test(
      'sem ligação: a linha da lista lida antes, sem editar nem apagar',
      () async {
        final h = _H()..seed();
        await h.list.ensureLoaded();
        h.repo.failNext['get'] = _network;
        final c = detail(h, 'auto');
        await c.start();
        expect(c.state, InsuranceDetailState.ready);
        expect(c.stale, isTrue);
        expect(c.canChange, isFalse);
        expect(await c.delete(), isFalse);
      },
    );

    test('BUG-5: releitura ao voltar a ligação que falha por rede não volta a '
        'declarar "sem rede"', () async {
      final h = _H()..seed();
      h.repo.failNext['get'] = _network;
      final c = detail(h, 'auto');
      await c.start();
      expect(c.state, InsuranceDetailState.error);
      expect(h.connectivity.online, isFalse);
      h.repo.failNext['get'] = _network;
      h.connectivity.reportReachable();
      await pumpEventQueue();
      expect(c.state, InsuranceDetailState.error);
      expect(h.connectivity.online, isTrue);
      expect(h.repo.calls.where((m) => m == 'get'), hasLength(2));
    });

    test('sem ligação e sem nada lido: erro com "Tentar de novo"', () async {
      final h = _H()..seed();
      h.repo.failNext['get'] = _network;
      final c = detail(h, 'auto');
      await c.start();
      expect(c.state, InsuranceDetailState.error);
      await c.load();
      expect(c.state, InsuranceDetailState.ready);
    });

    test(
      '3.3: apagar uma vez; not_found a seguir conta como apagado',
      () async {
        final h = _H()..seed();
        await h.list.ensureLoaded();
        final c = detail(h, 'auto');
        await c.start();
        h.repo.gate = Completer<void>();
        final first = c.delete();
        expect(c.deletePhase, InsuranceDeletePhase.deleting);
        expect(await c.delete(), isFalse); // toque duplo: nada
        h.repo.gate!.complete();
        expect(await first, isTrue);
        expect(h.repo.calls.where((m) => m == 'delete'), hasLength(1));
        expect(h.list.byId('auto'), isNull);
        final notice = h.list.takeNotice();
        expect(notice?.kind, InsurancesNoticeKind.deleted);
        expect(notice?.typeName, 'Automóvel');

        // Já apagado noutro sítio (rede, toque duplo noutra folha).
        final again = detail(h, 'casa');
        await again.start();
        await h.repo.delete('casa');
        expect(await again.delete(), isTrue);
      },
    );

    test('apagar falha: fica o erro e pode tentar de novo', () async {
      final h = _H()..seed();
      await h.list.ensureLoaded();
      final c = detail(h, 'auto');
      await c.start();
      h.repo.failNext['delete'] = const InsuranceFailure(
        InsuranceFailureKind.unknown,
      );
      expect(await c.delete(), isFalse);
      expect(c.deletePhase, InsuranceDeletePhase.failed);
      expect(h.list.byId('auto'), isNotNull);
      expect(await c.delete(), isTrue);
    });

    test('3.1: pedidos do mesmo tipo', () async {
      final h = _H()..seed();
      final c = detail(h, 'auto', sameType: true);
      await c.start();
      await pumpEventQueue();
      expect(c.sameTypeLoad, SameTypeLoad.ready);
      expect([for (final r in c.sameTypeRequests) r.id], ['r1']);
      expect(c.sameTypePublic.every((p) => p.typeCode == 'automovel'), isTrue);
    });
  });

  group('formulário (InsuranceFormController)', () {
    test('1.1: os 3 obrigatórios; erros só depois de "Guardar"', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      expect(c.errors, isEmpty);
      expect(await c.save(), isNull);
      expect(c.errors, {
        InsuranceFormField.type: InsuranceFieldError.typeMissing,
        InsuranceFormField.insurer: InsuranceFieldError.insurerMissing,
        InsuranceFormField.date: InsuranceFieldError.dateIncomplete,
      });
      expect(c.firstError, InsuranceFormField.type);
      expect(h.repo.calls, isNot(contains('create')));
      h.fill(c);
      expect(c.errors, isEmpty); // acompanham o que se escreve
      final saved = await c.save();
      expect(saved?.typeCode, 'automovel');
      expect(c.phase, InsuranceFormPhase.saved);
      expect(h.list.byId(saved!.id), isNotNull);
      final n = h.list.takeNotice();
      expect(n?.kind, InsurancesNoticeKind.saved);
      expect(n?.id, saved.id);
    });

    test(
      '1.2: fora de −1/+2 anos é erro; passada até 1 ano só avisa',
      () async {
        final h = _H();
        await h.list.ensureLoaded();
        final c = h.form();
        h.fill(c, day: '17', month: '12', year: '2028');
        await c.save();
        expect(
          c.errorOf(InsuranceFormField.date),
          InsuranceFieldError.dateOutOfRange,
        );
        c.setYear('2024');
        expect(
          c.errorOf(InsuranceFormField.date),
          InsuranceFieldError.dateOutOfRange,
        );
        c
          ..setDay('31')
          ..setMonth('2')
          ..setYear('2027');
        expect(
          c.errorOf(InsuranceFormField.date),
          InsuranceFieldError.dateImpossible,
        );
        c
          ..setDay('4')
          ..setMonth('12')
          ..setYear('2026');
        expect(c.errorOf(InsuranceFormField.date), isNull);
        expect(c.datePassed, isTrue);
        final saved = await c.save();
        expect(saved?.needsUpdate, isTrue);
      },
    );

    test(
      '1.4: toque duplo grava uma vez, com a mesma chave em "Tentar de novo"',
      () async {
        final h = _H();
        await h.list.ensureLoaded();
        final c = h.form();
        h.fill(c);
        h.repo.failNext['create'] = _network;
        expect(await c.save(), isNull);
        expect(c.saveError, InsuranceSaveError.failed);
        expect(c.retrying, isTrue);
        expect(c.typeCode, 'automovel'); // o que foi escrito fica
        h.connectivity.reportReachable();
        h.repo.gate = Completer<void>();
        final first = c.save();
        expect(c.isSaving, isTrue);
        final second = c.save();
        h.repo.gate!.complete();
        final a = await first;
        await second;
        expect(a, isNotNull);
        expect(h.repo.count, 1);
        expect(h.repo.createKeys, ['k1', 'k1']);
      },
    );

    test(
      'a mesma chave depois de o servidor ter gravado: replayed, sem duplicar',
      () async {
        final h = _H();
        await h.list.ensureLoaded();
        final c = h.form();
        h.fill(c);
        // O servidor grava mas a resposta perde-se: simula com a mesma chave.
        await h.repo.create(idempotencyKey: 'k1', input: c.input!);
        final saved = await c.save();
        expect(saved, isNotNull);
        expect(h.repo.count, 1);
      },
    );

    test('idempotency_key_reused: chave nova, uma vez', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      h.fill(c);
      await h.repo.create(
        idempotencyKey: 'k1',
        input: InsuranceInput(
          typeCode: 'saude',
          insurer: 'medis',
          renewalDate: DateTime(2027, 4, 1),
        ),
      );
      final saved = await c.save();
      expect(saved?.typeCode, 'automovel');
      expect(h.repo.createKeys.last, 'k2');
    });

    test(
      'limite de 30 recusado pelo servidor: a mensagem por cima do botão',
      () async {
        final h = _H();
        for (var i = 0; i < 30; i++) {
          h.repo.sample(renewal: DateTime(2027, 1, 1 + i));
        }
        await h.list.ensureLoaded();
        final c = h.form();
        h.fill(c);
        expect(await c.save(), isNull);
        expect(c.saveError, InsuranceSaveError.limit);
        expect(c.phase, InsuranceFormPhase.editing);
      },
    );

    test('offline: não grava (sem fila)', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      h.fill(c);
      h.connectivity.reportNetworkFailure();
      expect(c.canSave, isFalse);
      expect(await c.save(), isNull);
      expect(h.repo.calls, isNot(contains('create')));
    });

    test(
      '6.1: tipo e seguradora do atalho ficam preenchidos e marcados',
      () async {
        final h = _H();
        await h.list.ensureLoaded();
        final c = h.form(type: 'automovel', insurer: 'fidelidade');
        expect(c.typeCode, 'automovel');
        expect(c.insurer, 'fidelidade');
        expect(c.fromShortcut, isTrue);
        expect(c.prefilled, {
          InsuranceFormField.type,
          InsuranceFormField.insurer,
        });
        c.setInsurer('ageas');
        expect(c.prefilled, {InsuranceFormField.type});
        final unknown = h.form(type: 'nao-existe', insurer: 'nao-existe');
        expect(unknown.typeCode, isNull);
        expect(unknown.insurer, isNull);
      },
    );

    test('BUG-2: conta caracteres como o servidor (pontos de código): 60 '
        'emojis no nome e 200 na nota passam, 61 e 201 não', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      h.fill(c, insurer: otherInsurerCode);
      await c.save();
      c.setInsurerOther('😀' * 60);
      expect(c.errorOf(InsuranceFormField.insurerOther), isNull);
      c.setInsurerOther('😀' * 61);
      expect(
        c.errorOf(InsuranceFormField.insurerOther),
        InsuranceFieldError.insurerOtherTooLong,
      );
      c.setNote('🐶' * 200);
      expect(c.errorOf(InsuranceFormField.note), isNull);
      c.setNote('🐶' * 201);
      expect(
        c.errorOf(InsuranceFormField.note),
        InsuranceFieldError.noteTooLong,
      );
    });

    test('"Outra": nome obrigatório, aparado, até 60, sem < >', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      h.fill(c, insurer: otherInsurerCode);
      await c.save();
      expect(
        c.errorOf(InsuranceFormField.insurerOther),
        InsuranceFieldError.insurerOtherMissing,
      );
      c.setInsurerOther('a' * 61);
      expect(
        c.errorOf(InsuranceFormField.insurerOther),
        InsuranceFieldError.insurerOtherTooLong,
      );
      c.setInsurerOther('<b>');
      expect(
        c.errorOf(InsuranceFormField.insurerOther),
        InsuranceFieldError.insurerOtherInvalid,
      );
      c.setInsurerOther('  Mútua   dos Pescadores ');
      final saved = await c.save();
      expect(saved?.insurerLabel, 'Mútua dos Pescadores');
    });

    test('prémio e nota opcionais com as regras do servidor', () async {
      final h = _H();
      await h.list.ensureLoaded();
      final c = h.form();
      h.fill(c);
      c.setPremium('412,30');
      c.setNote('  Débito direto em março. ');
      final saved = await c.save();
      expect(saved?.annualPremiumCents, 41230);
      expect(saved?.note, 'Débito direto em março.');

      final bad = h.form();
      h.fill(bad);
      bad.setPremium('0');
      await bad.save();
      expect(
        bad.errorOf(InsuranceFormField.premium),
        InsuranceFieldError.premiumInvalid,
      );
      bad.setPremium('100 000,00');
      expect(
        bad.errorOf(InsuranceFormField.premium),
        InsuranceFieldError.premiumTooHigh,
      );
      bad
        ..setPremium('')
        ..setNote('a < b');
      expect(
        bad.errorOf(InsuranceFormField.note),
        InsuranceFieldError.noteInvalid,
      );
      bad.setNote('x' * 201);
      expect(
        bad.errorOf(InsuranceFormField.note),
        InsuranceFieldError.noteTooLong,
      );
    });

    test(
      'editar: data que não muda não é revalidada; seguro apagado = lista',
      () async {
        final h = _H();
        final old = h.repo.sample(id: 'velho', renewal: DateTime(2025, 6, 1));
        await h.list.ensureLoaded();
        final c = InsuranceFormController.edit(h.list, h.connectivity, old);
        addTearDown(c.dispose);
        expect(c.day, '1');
        c.setNote('Nota nova');
        final saved = await c.save();
        expect(saved?.note, 'Nota nova');

        final gone = InsuranceFormController.edit(
          h.list,
          h.connectivity,
          saved!,
        );
        addTearDown(gone.dispose);
        await h.repo.delete('velho');
        gone.setNote('outra');
        expect(await gone.save(), isNull);
        expect(gone.phase, InsuranceFormPhase.gone);
        expect(h.list.byId('velho'), isNull);
        expect(h.list.takeNotice()?.kind, InsurancesNoticeKind.gone);
      },
    );

    test(
      'recusa do servidor na data: "Confirme a data de renovação"',
      () async {
        final h = _H();
        // Sem opções lidas (falha que não é de rede): o servidor decide.
        h.repo.failNext['options'] = const InsuranceFailure(
          InsuranceFailureKind.unknown,
        );
        final c = h.form();
        h.fill(c, year: '2030');
        await pumpEventQueue();
        expect(await c.save(), isNull);
        expect(
          c.errorOf(InsuranceFormField.date),
          InsuranceFieldError.dateOutOfRange,
        );
      },
    );
  });

  group('prémio escrito', () {
    test('formatos aceites e recusados', () {
      int? cents(String v) => parsePremiumInput(v).cents;
      expect(cents('412,30'), 41230);
      expect(cents('412.30'), 41230);
      expect(cents('1 234,50 €'), 123450);
      expect(cents('1.234,50'), 123450);
      expect(cents('1.234'), 123400);
      expect(cents('412,3'), 41230);
      expect(parsePremiumInput(''), PremiumInput.empty);
      expect(parsePremiumInput('412,305'), PremiumInput.invalid);
      expect(parsePremiumInput('abc'), PremiumInput.invalid);
      expect(parsePremiumInput('-5'), PremiumInput.invalid);
      expect(formatPremiumInput(41230), '412,30');
    });
  });
}

MyRequest _myRequest(String id, String type) => MyRequest(
  id: id,
  typeCode: type,
  typeName: type,
  officeId: 'o-ribeira',
  officeName: 'Ribeira Seguros',
  stage: RequestStage.values.first,
  origin: RequestOrigin.values.first,
  allowPolicyConditions: false,
  createdAt: DateTime(2026, 11, 20),
  documentCount: 0,
  dataCount: 0,
  accessWithdrawn: false,
);
