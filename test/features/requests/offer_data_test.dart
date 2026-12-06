// Tarefa 2 da 006b: leitura das linhas das RPC, parâmetros enviados, cada
// código de erro do contrato (cabeçalho de
// `supabase/migrations/20261206120000_006b_offers.sql`) e as regras iguais
// às do servidor (dinheiro, teto de 1,35x, percentagem acima do máximo,
// contactos na nota, decisão 3).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/data/supabase_offers_repository.dart';
import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/offer_models.dart';
import 'package:promediacao/features/requests/domain/offer_rules.dart';
import 'package:promediacao/features/requests/domain/public_request_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_offers_repository.dart';

OfferFailure _pg(String message, {String? code, Object? details}) =>
    SupabaseOffersRepository.mapError(
      PostgrestException(message: message, code: code, details: details),
    );

class _Rpc {
  _Rpc(this.reply);

  final Object? Function(String fn, Map<String, dynamic>? params) reply;
  final calls = <({String fn, Map<String, dynamic>? params})>[];

  Future<Object?> call(String fn, Map<String, dynamic>? params) async {
    calls.add((fn: fn, params: params));
    final r = reply(fn, params);
    if (r is Exception) throw r;
    return r;
  }
}

SupabaseOffersRepository _repo(_Rpc rpc) =>
    SupabaseOffersRepository.withRpc(rpc.call);

EuroAmount _e(String s) => EuroAmount.parse(s)!;

Map<String, dynamic> _officeRow({
  String status = 'enviada',
  Object? editedAt,
  bool replayed = false,
}) => {
  'offer_id': 'of1',
  'public_request_id': 'pr1',
  'ref': '7KQ-4M2',
  'type_code': 'automovel',
  'type_name': 'Automóvel',
  'district': 'braga',
  'district_label': 'Braga',
  'office_name': 'Ribeira Seguros',
  'office_district': 'porto',
  'office_district_label': 'Porto',
  'asf_number': '407285113',
  'insurer': 'fidelidade',
  'insurer_label': 'Fidelidade',
  'insurer_other': null,
  'premium_min': 410,
  'premium_max': '520.00',
  'monthly_min': 34,
  'monthly_max': 43,
  'coverages': [
    {'value': 'rc', 'label': 'Responsabilidade civil', 'included': true},
    {
      'value': 'veiculo_substituicao',
      'label': 'Veículo de substituição',
      'included': false,
    },
  ],
  'deductible': 'pct_2',
  'deductible_label': '2% do valor do veículo',
  'valid_days': 14,
  'valid_until': '2026-12-18',
  'note': null,
  'created_at': '2026-12-04T11:02:00+00:00',
  'edited_at': editedAt,
  'can_edit': editedAt == null,
  'status': status,
  'status_at': '2026-12-04T11:02:00+00:00',
  'request_id': status == 'escolhida' ? 'q1' : null,
  'replayed': replayed,
};

Map<String, dynamic> _clientStateRow({
  String status = 'escolhido',
  String? choiceState = 'a_confirmar',
}) => {
  'public_request_id': 'pr1',
  'ref': '7KQ-4M2',
  'type_code': 'automovel',
  'type_name': 'Automóvel',
  'district': 'braga',
  'district_label': 'Braga',
  'status': status,
  'published_at': '2026-12-03T10:40:00+00:00',
  'open_until': '2026-12-08T10:40:00+00:00',
  'offers_count': 3,
  'offers_max': 3,
  'offers_until': '2026-12-05T09:20:00+00:00',
  'choose_until': '2026-12-19T09:20:00+00:00',
  'can_choose': false,
  'choose_block': 'choice_pending',
  'choice_state': choiceState,
  'chosen_offer_id': choiceState == null ? null : 'of1',
  'chosen_office_id': choiceState == null ? null : 'o1',
  'chosen_office_name': 'Ribeira Seguros',
  'chosen_at': '2026-12-05T18:20:00+00:00',
  'confirm_until': '2026-12-10',
  'chosen_request_id': 'q1',
  'chosen_batch_id': 'b1',
  'chosen_premium_min': 410,
  'chosen_premium_max': 520,
  'confirmed_premium': null,
  'above_max_pct': null,
  'over_threshold': false,
  'confirm_until_if_chosen_now': '2026-12-10',
};

void main() {
  group('dinheiro', () {
    test('o que se escreve no campo', () {
      expect(_e('410').cents, 41000);
      expect(_e('410,5').cents, 41050);
      expect(_e('553,50').cents, 55350);
      expect(_e('410.50').cents, 41050);
      expect(_e('1.234,56').cents, 123456);
      expect(_e('1 234').cents, 123400);
      expect(_e('1.234').cents, 123400);
      expect(_e(' 520 € ').cents, 52000);
      for (final bad in [
        '',
        'abc',
        '410,555',
        '1,2,3',
        '-5',
        '12.34.5',
        '4 1,0.0',
      ]) {
        expect(EuroAmount.parse(bad), isNull, reason: bad);
      }
    });

    test('do servidor e para o servidor', () {
      expect(EuroAmount.fromJson(410)!.cents, 41000);
      expect(EuroAmount.fromJson(553.35)!.cents, 55335);
      expect(EuroAmount.fromJson('520.00')!.cents, 52000);
      expect(EuroAmount.fromJson(null), isNull);
      expect(_e('410').apiValue, 410);
      expect(_e('553,35').apiValue, 553.35);
    });

    test('formato', () {
      expect(_e('410').format(), '410');
      expect(_e('553,5').format(), '553,50');
      expect(_e('1234').format(), '1234');
      expect(_e('12345,6').format(), '12 345,60');
    });
  });

  group('regras iguais às do servidor', () {
    test('teto de 1,35x, arredondado a 2 casas', () {
      expect(offerMaxAllowed(_e('410')), _e('553,50'));
      expect(offerMaxAllowed(_e('100,01')), _e('135,01'));
      expect(offerMaxAllowed(_e('380')), _e('513'));
    });

    test('mensal arredondado à unidade', () {
      expect(offerMonthly(_e('410')), 34);
      expect(offerMonthly(_e('520')), 43);
      expect(offerMonthly(_e('18')), 2, reason: '1,5 arredonda para cima');
    });

    test('percentagem acima do máximo arredonda para cima (ceil)', () {
      expect(premiumAboveMaxPct(_e('590'), _e('520')), 14);
      expect(premiumAboveMaxPct(_e('572'), _e('520')), 10);
      expect(premiumAboveMaxPct(_e('520,01'), _e('520')), 1);
      expect(premiumAboveMaxPct(_e('520'), _e('520')), isNull);
      expect(premiumAboveMaxPct(_e('498'), _e('520')), isNull);
    });

    test('mais de 10% acima', () {
      expect(premiumOverThreshold(_e('572'), _e('520')), isFalse);
      expect(premiumOverThreshold(_e('572,01'), _e('520')), isTrue);
    });

    test('contactos na nota', () {
      for (final t in [
        'Ligue-me amanhã',
        'liga-nos',
        '912 345 678',
        '+351 912345678',
        'ana@ribeira.pt',
        'ana (arroba) ribeira',
        'www.ribeira.pt',
        'ribeira.pt',
        'Fale comigo',
        'Telemóvel disponível',
        'WhatsApp',
        'whats app',
        'mande e-mail',
      ]) {
        expect(offerTextHasContact(t), isTrue, reason: t);
      }
      for (final t in [
        'Com garagem e sem sinistros, o valor final deve ficar perto do '
            'mínimo.',
        'Franquia de 2% do valor do veículo.',
        'Matrícula de 2019 a 2020.',
        '',
        null,
      ]) {
        expect(offerTextHasContact(t), isFalse, reason: '$t');
      }
      expect(offerTextHasMarkup('a <b>'), isTrue);
    });

    test('decisão 3: só depois do prazo ou da recusa, com o acesso ativo', () {
      final others = [
        clientOffer('of1', access: OfferAccess.active),
        clientOffer('of2', position: 2, officeId: 'o2'),
      ];
      bool needs(ChoiceState s, {List<ClientOffer>? offers}) =>
          previousAccessDecisionNeeded(
            choiceOf('of1', state: s),
            offers ?? others,
            'of2',
          );
      expect(needs(ChoiceState.deadlinePassed), isTrue);
      expect(needs(ChoiceState.refused), isTrue);
      expect(needs(ChoiceState.accessWithdrawn), isFalse);
      expect(needs(ChoiceState.awaitingConfirmation), isFalse);
      expect(
        needs(
          ChoiceState.refused,
          offers: [
            clientOffer('of1', access: OfferAccess.withdrawn),
            others[1],
          ],
        ),
        isFalse,
        reason: 'acesso já retirado',
      );
      expect(
        needs(ChoiceState.refused, offers: [others[1]]),
        isTrue,
        reason: 'sem a linha, pergunta-se',
      );
      expect(previousAccessDecisionNeeded(null, others, 'of2'), isFalse);
      expect(
        previousAccessDecisionNeeded(
          choiceOf('of2', state: ChoiceState.refused),
          others,
          'of2',
        ),
        isFalse,
      );
    });
  });

  group('linhas', () {
    test('pedido do cliente com o estado da 006b', () {
      final r = MyPublicRequest.fromRow(_clientStateRow());
      expect(r.phase, PublicRequestPhase.chosen);
      expect(r.status, PublicRequestStatus.closed, reason: '006a igual');
      expect(r.chooseBlock, ChooseBlock.choicePending);
      expect(r.canChoose, isFalse);
      expect(r.choice!.state, ChoiceState.awaitingConfirmation);
      expect(r.choice!.officeName, 'Ribeira Seguros');
      expect(r.choice!.confirmUntil, DateTime(2026, 12, 10));
      expect(r.choice!.requestId, 'q1');
      expect(r.choice!.premiumMax, _e('520'));
      expect(r.choice!.confirmed, isFalse);
      expect(r.confirmUntilIfChosenNow, DateTime(2026, 12, 10));
      expect(r.phase.canCancel, isFalse);
      expect(r.isOngoingAt(DateTime.utc(2026, 12, 18)), isTrue);
      expect(r.isOngoingAt(DateTime.utc(2026, 12, 20)), isFalse);

      final open = MyPublicRequest.fromRow(
        _clientStateRow(status: 'com_ofertas', choiceState: null),
      );
      expect(open.choice, isNull);
      expect(open.phase.canCancel, isTrue);
      for (final s in ['a_espera', 'com_ofertas', 'para_escolher']) {
        expect(PublicRequestPhase.parse(s).canCancel, isTrue, reason: s);
      }
      expect(PublicRequestPhase.parse('xyz'), PublicRequestPhase.unknown);
      expect(PublicRequestPhase.unknown.isClosed, isTrue);
    });

    test('sem o estado da 006b (construído à mão) segue o da 006a', () {
      final r = myRequestWith('p', phase: PublicRequestPhase.waiting);
      expect(r.phase, PublicRequestPhase.waiting);
      final legacy = MyPublicRequest(
        id: 'p',
        ref: 'R',
        typeCode: 'automovel',
        typeName: 'Automóvel',
        district: 'braga',
        districtLabel: 'Braga',
        status: PublicRequestStatus.cancelled,
        publishedAt: DateTime.utc(2026),
        openUntil: DateTime.utc(2026),
      );
      expect(legacy.phase, PublicRequestPhase.cancelled);
    });

    test('oferta do escritório', () {
      final o = OfficeOffer.fromRow(_officeRow());
      expect(o.content.premiumMin, _e('410'));
      expect(o.content.premiumMax, _e('520'));
      expect(o.content.coverages.first.included, isTrue);
      expect(o.content.coverages.last.included, isFalse);
      expect(o.content.validUntil, DateTime(2026, 12, 18));
      expect(o.status, OfficeOfferStatus.sent);
      expect(o.canEdit, isTrue);
      expect(o.edited, isFalse);
      final chosen = OfficeOffer.fromRow(
        _officeRow(status: 'escolhida', editedAt: '2026-12-04T18:00:00Z'),
      );
      expect(chosen.status, OfficeOfferStatus.chosen);
      expect(chosen.requestId, 'q1');
      expect(chosen.edited, isTrue);
      expect(OfficeOfferStatus.parse('xyz'), OfficeOfferStatus.notChosen);
      expect(OfficeOfferStatus.parse('cancelado'), OfficeOfferStatus.cancelled);
    });

    test('oferta "Já não disponível" sem valores, nunca escolhível', () {
      final o = ClientOffer.fromRow({
        'offer_id': 'of2',
        'position': 2,
        'office_id': 'o2',
        'office_name': 'Minho Seguros Mediação',
        'premium_min': 380,
        'premium_max': 495,
        'note': 'x',
        'status': 'indisponivel',
        'can_choose': true,
      });
      expect(o.status, ClientOfferStatus.unavailable);
      expect(o.content.premiumMin, isNull);
      expect(o.content.note, isNull);
      expect(o.content.hasValues, isFalse);
      expect(o.canChoose, isFalse);
      expect(o.officeName, 'Minho Seguros Mediação');
    });

    test('catálogo, contexto, recusa, bloqueio', () {
      final c = OfferCatalogType.fromRow({
        'type_code': 'automovel',
        'type_name': 'Automóvel',
        'insurers': [
          {'value': 'fidelidade', 'label': 'Fidelidade'},
          {'value': 'outra', 'label': 'Outra'},
        ],
        'coverages': [],
        'deductibles': [],
        'confirm_reasons': [
          {'value': 'outro', 'label': 'Outro'},
        ],
        'ratio_max': '1.35',
        'valid_days_min': 7,
        'valid_days_max': 30,
        'note_max': 200,
        'premium_cap': 1000000,
      });
      expect(c.ratioMaxHundredths, 135);
      expect(c.insurerLabel('outra'), 'Outra');
      expect(c.reasonLabel('outro'), 'Outro');
      expect(c.premiumCap, EuroAmount.euros(1000000));

      final ctx = RequestPublicContext.fromRow({
        'request_id': 'q1',
        'public_request_id': 'pr1',
        'ref': '7KQ-4M2',
        'type_code': 'automovel',
        'summary': [
          {'key': 'district', 'label': 'Distrito', 'value': 'braga'},
        ],
        'offer': {
          'offer_id': 'of1',
          'office_name': 'Ribeira Seguros',
          'premium_min': 410,
          'premium_max': 520,
          'coverages': [],
        },
        'confirm_until': '2026-12-10',
        'confirm_deadline_passed': true,
        'is_current': false,
        'can_confirm': false,
        'confirmed_premium': 590,
        'above_max_pct': 14,
        'over_threshold': true,
      });
      expect(ctx.offerId, 'of1');
      expect(ctx.offer.officeName, 'Ribeira Seguros');
      expect(ctx.confirmDeadlinePassed, isTrue);
      expect(ctx.isCurrent, isFalse);
      expect(ctx.confirmed, isTrue);
      expect(ctx.aboveMaxPct, 14);
      expect(ctx.summary.single.key, 'district');
      expect(
        () => RequestPublicContext.fromRow({'request_id': 'q'}),
        throwsFormatException,
      );
    });

    test('pedido do envio nascido de uma escolha', () {
      final row = ClientRequestBatchRow.fromRow({
        'batch_id': 'b1',
        'batch_created_at': '2026-12-05T18:20:00Z',
        'request_id': 'q1',
        'office_id': 'o1',
        'office_name': 'Ribeira Seguros',
        'type_code': 'automovel',
        'type_name': 'Automóvel',
        'added_via': 'oferta',
        'stage': 1,
        'status': 'recusado',
        'access_withdrawn': false,
      });
      expect(row.fromOffer, isTrue);
      expect(row.status, ClientRequestStatus.declined);
    });
  });

  group('repositório', () {
    test('enviar oferta: parâmetros do contrato', () async {
      final rpc = _Rpc((fn, p) => [_officeRow()]);
      final saved = await _repo(rpc).createOffer(
        idempotencyKey: 'k1',
        publicRequestId: 'pr1',
        input: OfferInput(
          insurer: 'fidelidade',
          insurerOther: 'ignorado',
          premiumMin: _e('410,5'),
          premiumMax: _e('520'),
          coverages: const ['rc', 'danos_proprios'],
          deductible: 'pct_2',
          validDays: 14,
        ),
      );
      expect(saved.replayed, isFalse);
      expect(rpc.calls.single.fn, 'create_public_request_offer');
      expect(rpc.calls.single.params, {
        'p_idempotency_key': 'k1',
        'p_public_request_id': 'pr1',
        'p_insurer': 'fidelidade',
        'p_insurer_other': null,
        'p_premium_min': 410.5,
        'p_premium_max': 520,
        'p_coverages': ['rc', 'danos_proprios'],
        'p_deductible': 'pct_2',
        'p_valid_days': 14,
        'p_note': null,
      });
    });

    test('alterar oferta, "Outra" seguradora e replayed', () async {
      final rpc = _Rpc((fn, p) => [_officeRow(replayed: true)]);
      final saved = await _repo(rpc).updateOffer(
        idempotencyKey: 'k2',
        offerId: 'of1',
        input: OfferInput(
          insurer: 'outra',
          insurerOther: 'Seguradora X',
          premiumMin: _e('410'),
          premiumMax: _e('520'),
          coverages: const ['rc'],
          deductible: 'pct_2',
          validDays: 7,
          note: 'Nota',
        ),
      );
      expect(saved.replayed, isTrue);
      final p = rpc.calls.single.params!;
      expect(rpc.calls.single.fn, 'update_public_request_offer');
      expect(p['p_offer_id'], 'of1');
      expect(p['p_insurer_other'], 'Seguradora X');
      expect(p['p_note'], 'Nota');
    });

    test('escrita sem linha: nunca "feito"', () async {
      final rpc = _Rpc((fn, p) => <Object>[]);
      final repo = _repo(rpc);
      Future<void> expectUnknown(Future<Object?> f) => expectLater(
        f,
        throwsA(
          isA<OfferFailure>().having(
            (f) => f.kind,
            'kind',
            OfferFailureKind.unknown,
          ),
        ),
      );
      await expectUnknown(
        repo.choose(idempotencyKey: 'k', offerId: 'o', consentVersion: 'v'),
      );
      await expectUnknown(
        repo.confirmPremium(requestId: 'q', premium: _e('1')),
      );
      await expectUnknown(repo.refuse('q'));
      await expectUnknown(repo.block('p'));
      await expectUnknown(repo.unblock('b'));
    });

    test('escolher: decisão 3 no parâmetro', () async {
      final rpc = _Rpc(
        (fn, p) => [
          {
            'public_request_id': 'pr1',
            'offer_id': 'of2',
            'office_id': 'o2',
            'office_name': 'Minho Seguros Mediação',
            'request_id': 'q2',
            'batch_id': 'b2',
            'grant_id': 'g2',
            'chosen_at': '2026-12-11T10:00:00Z',
            'confirm_until': '2026-12-16',
            'reaccess': true,
            'previous_office_id': 'o1',
            'previous_access': 'retirado',
            'replayed': false,
          },
        ],
      );
      final c = await _repo(rpc).choose(
        idempotencyKey: 'k',
        offerId: 'of2',
        consentVersion: 'v0',
        previousAccess: PreviousAccessDecision.withdraw,
      );
      expect(rpc.calls.single.fn, 'choose_public_request_offer');
      expect(rpc.calls.single.params, {
        'p_idempotency_key': 'k',
        'p_offer_id': 'of2',
        'p_consent_version': 'v0',
        'p_previous_access': 'retirar',
      });
      expect(c.requestId, 'q2');
      expect(c.reaccess, isTrue);
      expect(c.previousAccess, PreviousAccessDecision.withdraw);
      expect(c.confirmUntil, DateTime(2026, 12, 16));
    });

    test('ofertas por ordem de chegada; leituras vazias', () async {
      final rpc = _Rpc((fn, p) {
        if (fn == 'list_my_public_request_offers') {
          return [
            {'offer_id': 'b', 'position': 2, 'office_id': 'o2'},
            {'offer_id': 'a', 'position': 1, 'office_id': 'o1'},
          ];
        }
        return <Object>[];
      });
      final repo = _repo(rpc);
      expect([for (final o in await repo.offers('pr1')) o.offerId], ['a', 'b']);
      expect(await repo.myOffer('pr1'), isNull);
      expect(await repo.requestContext('q1'), isNull);
      expect((await repo.myOffers()).items, isEmpty);
      expect(await repo.blocks(), isEmpty);
    });

    test('ids em blocos de 200, sem repetidos', () async {
      final rpc = _Rpc((fn, p) {
        final ids =
            p!['p_public_request_ids'] as List? ?? p['p_request_ids'] as List;
        return [
          for (final id in ids.take(1))
            {'public_request_id': id, 'offer_id': 'o-$id', 'request_id': id},
        ];
      });
      final ids = [for (var i = 0; i < 250; i++) 'p$i', 'p0'];
      final found = await _repo(rpc).myOfferIds(ids);
      expect(rpc.calls.length, 2);
      expect(
        (rpc.calls[0].params!['p_public_request_ids'] as List).length,
        200,
      );
      expect((rpc.calls[1].params!['p_public_request_ids'] as List).length, 50);
      expect(found, {'p0': 'o-p0', 'p200': 'o-p200'});
      final refused = await _repo(rpc).refusals(const []);
      expect(refused, isEmpty);
    });

    test('as minhas ofertas com o total', () async {
      final rpc = _Rpc(
        (fn, p) => [
          {..._officeRow(), 'total_count': 5},
        ],
      );
      final page = await _repo(rpc).myOffers(limit: 1, offset: 2);
      expect(page.totalCount, 5);
      expect(rpc.calls.single.params, {'p_limit': 1, 'p_offset': 2});
    });

    test('confirmar o prémio: motivo e valor', () async {
      final rpc = _Rpc(
        (fn, p) => [
          {
            'request_id': 'q1',
            'public_request_id': 'pr1',
            'type_code': 'automovel',
            'offer': {'office_name': 'Ribeira Seguros', 'premium_max': 520},
            'confirmed_premium': 590,
            'replayed': true,
          },
        ],
      );
      final out = await _repo(rpc).confirmPremium(
        requestId: 'q1',
        premium: _e('590'),
        reason: 'dados_diferem',
      );
      expect(out.replayed, isTrue);
      expect(out.context.confirmedPremium, _e('590'));
      expect(rpc.calls.single.params, {
        'p_request_id': 'q1',
        'p_premium': 590,
        'p_reason': 'dados_diferem',
      });
    });
  });

  group('erros', () {
    test('cada código do contrato', () {
      final cases = {
        'not_authorized': OfferFailureKind.notAuthorized,
        'email_not_confirmed': OfferFailureKind.emailNotConfirmed,
        'invalid_input': OfferFailureKind.invalidInput,
        'invalid_premium': OfferFailureKind.invalidPremium,
        'note_too_long': OfferFailureKind.noteTooLong,
        'note_has_contact': OfferFailureKind.noteHasContact,
        'offers_closed': OfferFailureKind.offersClosed,
        'idempotency_key_reused': OfferFailureKind.idempotencyKeyReused,
        'offer_not_found': OfferFailureKind.offerNotFound,
        'offer_already_edited': OfferFailureKind.offerAlreadyEdited,
        'consent_outdated': OfferFailureKind.consentOutdated,
        'offer_not_available': OfferFailureKind.offerNotAvailable,
        'choice_pending': OfferFailureKind.choicePending,
        'choice_confirmed': OfferFailureKind.choiceConfirmed,
        'previous_access_required': OfferFailureKind.previousAccessRequired,
        'request_not_found': OfferFailureKind.requestNotFound,
        'reason_required': OfferFailureKind.reasonRequired,
        'choice_superseded': OfferFailureKind.choiceSuperseded,
        'request_refused': OfferFailureKind.requestRefused,
        'already_confirmed': OfferFailureKind.alreadyConfirmed,
        'request_closed': OfferFailureKind.requestClosed,
        'premium_confirmed': OfferFailureKind.premiumConfirmed,
        'block_not_found': OfferFailureKind.blockNotFound,
      };
      for (final MapEntry(:key, :value) in cases.entries) {
        expect(_pg(key).kind, value, reason: key);
      }
      expect(_pg('invalid_premium', details: 'ratio').detail, 'ratio');
      expect(_pg('note_has_contact', details: 'note').detail, 'note');
      expect(
        _pg('permission denied', code: '42501').kind,
        OfferFailureKind.notAuthorized,
      );
      final unknown = _pg('boom', code: 'XX000', details: 'segredo');
      expect(unknown.kind, OfferFailureKind.unknown);
      expect(unknown.detail, isNull, reason: 'nada técnico passa');
    });

    test('rede e outras', () async {
      expect(
        SupabaseOffersRepository.mapError(const SocketException('x')).kind,
        OfferFailureKind.network,
      );
      expect(
        SupabaseOffersRepository.mapError(const FormatException('x')).kind,
        OfferFailureKind.unknown,
      );
      final rpc = _Rpc((fn, p) => const SocketException('x'));
      await expectLater(
        _repo(rpc).offers('pr1'),
        throwsA(
          isA<OfferFailure>().having(
            (f) => f.kind,
            'kind',
            OfferFailureKind.network,
          ),
        ),
      );
    });
  });
}
