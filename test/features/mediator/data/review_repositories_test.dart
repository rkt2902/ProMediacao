// Tarefa 3 da 004a: repositórios do mediador contra o contrato da migração
// 004a (nomes e parâmetros das RPC, leitura das linhas) e cada código de
// erro estável → ReviewFailure.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/mediator/data/review_errors.dart';
import 'package:promediacao/features/mediator/data/supabase_review_repositories.dart';
import 'package:promediacao/features/mediator/domain/form_models.dart';
import 'package:promediacao/features/mediator/domain/review_failure.dart';
import 'package:promediacao/features/mediator/domain/review_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake_db_gateway.dart';

ReviewFailure _pg(String code, {Object? details}) =>
    mapReviewError(PostgrestException(message: code, details: details));

Map<String, dynamic> _field(
  String key, {
  Map<String, dynamic> extra = const {},
}) => {
  'field_key': key,
  'block': 'tomador',
  'label': 'NIF',
  'required': true,
  'validator': 'nif',
  'max_len': 500,
  'position': 104,
  'value': null,
  'value_valid': null,
  'origin': null,
  'status': 'a_confirmar',
  'chosen': false,
  'in_conflict': false,
  'candidates': <Object>[],
  ...extra,
};

void main() {
  group('erros do contrato', () {
    const table = {
      'request_not_found': ReviewFailureKind.requestNotFound,
      'item_not_found': ReviewFailureKind.itemNotFound,
      'wrong_stage': ReviewFailureKind.wrongStage,
      'item_not_reviewable': ReviewFailureKind.itemNotReviewable,
      'item_not_answered': ReviewFailureKind.itemNotAnswered,
      'item_awaiting_client': ReviewFailureKind.itemAwaitingClient,
      'invalid_action': ReviewFailureKind.invalidAction,
      'note_required': ReviewFailureKind.noteRequired,
      'note_too_long': ReviewFailureKind.noteTooLong,
      'invalid_input': ReviewFailureKind.invalidInput,
      'nothing_to_send': ReviewFailureKind.nothingToSend,
      'review_changed': ReviewFailureKind.reviewChanged,
      'file_not_found': ReviewFailureKind.fileNotFound,
      'health_document': ReviewFailureKind.healthDocument,
      'invalid_field': ReviewFailureKind.invalidField,
      'value_too_long': ReviewFailureKind.valueTooLong,
      'candidate_not_found': ReviewFailureKind.candidateNotFound,
      'invalid_candidate': ReviewFailureKind.invalidCandidate,
      'field_empty': ReviewFailureKind.fieldEmpty,
      'field_changed': ReviewFailureKind.fieldChanged,
      'coverage_not_found': ReviewFailureKind.coverageNotFound,
      'unconfirmed_read_fields': ReviewFailureKind.unconfirmedReadFields,
      'form_changed': ReviewFailureKind.formChanged,
      'not_authorized': ReviewFailureKind.notAuthorized,
      'label_looks_like_value': ReviewFailureKind.labelLooksLikeValue,
      'rule_not_found': ReviewFailureKind.ruleNotFound,
      'stage_changed': ReviewFailureKind.stageChanged,
      'items_pending': ReviewFailureKind.itemsPending,
      'export_required': ReviewFailureKind.exportRequired,
      'invalid_phone': ReviewFailureKind.invalidPhone,
    };
    for (final e in table.entries) {
      test('${e.key} → ${e.value.name}', () {
        expect(_pg(e.key).kind, e.value);
      });
    }

    test('details: etapa, contagens, chave e limites', () {
      expect(_pg('wrong_stage', details: '1').stage, 1);
      expect(_pg('stage_changed', details: '3').stage, 3);
      expect(_pg('review_changed', details: '2').count, 2);
      expect(_pg('items_pending', details: '4').count, 4);
      expect(_pg('unconfirmed_read_fields', details: '7').count, 7);
      expect(_pg('form_changed', details: '1').count, 1);
      expect(_pg('invalid_field', details: 'tomador.nif').key, 'tomador.nif');
      expect(_pg('invalid_field', details: '3').key, '3');
      expect(_pg('value_too_long', details: '500').limit, 500);
      expect(_pg('note_too_long').limit, 500);
    });

    test('código desconhecido, rede e respostas estragadas', () {
      expect(_pg('boom').kind, ReviewFailureKind.unknown);
      expect(
        mapReviewError(TimeoutException('x')).kind,
        ReviewFailureKind.network,
      );
      expect(
        mapReviewError(AuthRetryableFetchException()).kind,
        ReviewFailureKind.network,
      );
      expect(
        mapReviewError(const FormatException('x')).kind,
        ReviewFailureKind.unknown,
      );
    });

    test('cada RPC traduz o erro do servidor', () async {
      final db = FakeDbGateway();
      final review = SupabaseReviewRepository(db);
      final form = SupabaseFormRepository(db);
      final rules = SupabaseInsurerRulesRepository(db);
      final profile = SupabaseMediatorProfileRepository(db);
      final calls = <String, Future<Object?> Function()>{
        'get_request_review': () => review.review('r1'),
        'review_item': () => review.reviewItem('i1', ReviewAction.aceitar),
        'accept_pending_items': () => review.acceptPending('r1', ['i1']),
        'send_reopen_requests': () => review.sendReopenRequests('r1', 1),
        'start_review': () => review.startReview('r1'),
        'mark_sent_to_insurers': () => review.markSentToInsurers('r1'),
        'get_form': () => form.form('r1'),
        'get_form_status': () => form.status('r1'),
        'save_document_reading': () =>
            form.saveDocumentReading('r1', 'f1', const {'status': 'lido'}),
        'copy_client_answers': () => form.copyClientAnswers('r1', const []),
        'save_form_field': () => form.saveField('r1', 'tomador.nif', '1'),
        'choose_form_candidate': () => form.chooseCandidate('c1'),
        'confirm_form_field': () => form.confirmField('r1', 'k', 'v'),
        'confirm_form_fields_bulk': () => form.confirmFields('r1', {'k': 'v'}),
        'save_form_coverage': () => form.saveCoverage(
          'r1',
          action: CoverageAction.ignorar,
          coverageId: 'c1',
        ),
        'register_form_export': () =>
            form.registerExport('r1', ExportFormat.pdf, 0),
        'get_form_metrics': () => form.metrics('r1'),
        'list_insurer_rules': () => rules.list(),
        'create_insurer_rule': () => rules.create(
          insurerKey: 'fidelidade',
          insuranceTypeCode: 'multirriscos_habitacao',
          sourceLabel: 'Prémio Total',
          targetKind: 'campo',
          targetKey: 'apolice.premio',
        ),
        'delete_insurer_rule': () => rules.delete('rule1'),
        'set_my_phone': () => profile.setMyPhone('912345678'),
      };
      for (final e in calls.entries) {
        db.failWith(e.key, 'request_not_found');
        await expectLater(
          e.value(),
          throwsA(
            isA<ReviewFailure>().having(
              (f) => f.kind,
              e.key,
              ReviewFailureKind.requestNotFound,
            ),
          ),
        );
      }
      for (final t in ['form_coverages', 'file_readings', 'form_exports']) {
        db.errors[t] = TimeoutException('x');
      }
      await expectLater(form.coverages('r1'), throwsA(isA<ReviewFailure>()));
      await expectLater(form.readings('r1'), throwsA(isA<ReviewFailure>()));
      await expectLater(form.exports('r1'), throwsA(isA<ReviewFailure>()));
    });

    test('escrita sem linhas é desconhecida (nunca sucesso)', () async {
      final db = FakeDbGateway()..results['review_item'] = <Object>[];
      await expectLater(
        SupabaseReviewRepository(db).reviewItem('i1', ReviewAction.aceitar),
        throwsA(
          isA<ReviewFailure>().having(
            (f) => f.kind,
            'kind',
            ReviewFailureKind.unknown,
          ),
        ),
      );
    });
  });

  group('revisão e etapas', () {
    test('get_request_review: linhas por posição com histórico', () async {
      final db = FakeDbGateway()
        ..results['get_request_review'] = [
          {
            'request_item_id': 'i2',
            'position': 2,
            'kind': 'D',
            'label': 'Carta de condução',
            'covered': false,
            'answered': true,
            'status': 'pedido_de_novo',
            'note': 'Foto ilegível',
            'reopened_at': null,
            'round': 1,
            'decided_by_name': 'Ana Martins',
            'decided_at': '2026-12-01T10:00:00Z',
            'history': [
              {
                'action': 'aceite',
                'note': null,
                'actor_name': 'Ana Martins',
                'created_at': '2026-12-01T09:00:00Z',
              },
              {'action': 'x'},
            ],
          },
          {
            'request_item_id': 'i1',
            'position': 1,
            'kind': 'I',
            'label': 'Morada',
            'covered': false,
            'answered': true,
            'status': 'por_rever',
            'round': 0,
            'history': <Object>[],
          },
        ];
      final rows = await SupabaseReviewRepository(db).review('r1');
      expect(db.paramsOf('get_request_review'), {'p_request_id': 'r1'});
      expect([for (final r in rows) r.requestItemId], ['i1', 'i2']);
      expect(rows[0].acceptable, isTrue);
      expect(rows[1].reopenPending, isTrue);
      expect(rows[1].awaitingClient, isFalse);
      expect(rows[1].history.single.actorName, 'Ana Martins');
      expect(rows[1].kind, ItemKind.document);
    });

    test('review_item, aceitar tudo, pedir de novo e etapas', () async {
      final db = FakeDbGateway()
        ..results['review_item'] = [
          {
            'request_item_id': 'i1',
            'status': 'pedido_de_novo',
            'note': 'Falta o verso',
            'reopened_at': null,
            'decided_at': '2026-12-01T10:00:00Z',
          },
        ]
        ..results['accept_pending_items'] = [
          {'request_item_id': 'i1'},
          {'request_item_id': 'i3'},
        ]
        ..results['send_reopen_requests'] = [
          {'reopened_count': 2, 'notified': true},
        ]
        ..results['start_review'] = [
          {
            'request_id': 'r1',
            'stage': 3,
            'review_started_at': '2026-12-01T11:00:00Z',
          },
        ]
        ..results['mark_sent_to_insurers'] = [
          {
            'request_id': 'r1',
            'stage': 4,
            'sent_to_insurers_at': '2026-12-02T11:00:00Z',
          },
        ];
      final repo = SupabaseReviewRepository(db);
      final d = await repo.reviewItem(
        'i1',
        ReviewAction.pedirDeNovo,
        note: 'Falta o verso',
      );
      expect(db.paramsOf('review_item'), {
        'p_request_item_id': 'i1',
        'p_action': 'pedir_de_novo',
        'p_note': 'Falta o verso',
      });
      expect(d.status, ReviewStatus.pedidoDeNovo);
      expect(await repo.acceptPending('r1', ['i1', 'i2', 'i3']), ['i1', 'i3']);
      expect(db.paramsOf('accept_pending_items')!['p_item_ids'], [
        'i1',
        'i2',
        'i3',
      ]);
      await expectLater(
        repo.acceptPending('r1', List.filled(201, 'x')),
        throwsA(isA<ReviewFailure>()),
      );
      final sent = await repo.sendReopenRequests('r1', 2);
      expect(db.paramsOf('send_reopen_requests'), {
        'p_request_id': 'r1',
        'p_expected_count': 2,
      });
      expect(sent.reopenedCount, 2);
      expect((await repo.startReview('r1')).stage, RequestStage.inReview);
      final four = await repo.markSentToInsurers('r1');
      expect(four.stage, RequestStage.sentToInsurers);
      expect(four.at, DateTime.utc(2026, 12, 2, 11));
    });
  });

  group('ficha', () {
    test('get_form: campos com candidatos e estados', () async {
      final db = FakeDbGateway()
        ..results['get_form'] = [
          _field(
            'tomador.nif',
            extra: {
              'candidates': [
                {
                  'id': 'c1',
                  'value': '213456780',
                  'origin': 'documento',
                  'source_method': 'ocr_mrz',
                  'source_doc_type': 'cc_verso',
                  'source_file_id': 'f1',
                  'page': 1,
                  'box': {'x': 0.1, 'y': 0.2, 'w': 0.3, 'h': 0.05},
                  'label': null,
                  'is_valid': false,
                },
              ],
            },
          ),
          _field(
            'tomador.data_nascimento',
            extra: {
              'position': 105,
              'in_conflict': true,
              'candidates': [
                {
                  'id': 'c2',
                  'value': '14/03/1958',
                  'origin': 'documento',
                  'source_method': 'ocr_mrz',
                  'is_valid': true,
                },
                {
                  'id': 'c3',
                  'value': '14/08/1958',
                  'origin': 'documento',
                  'source_method': 'ocr_mrz',
                  'is_valid': true,
                },
              ],
            },
          ),
          _field(
            'veiculo.matricula',
            extra: {
              'position': 301,
              'block': 'especificos',
              'value': 'AA-12-BC',
              'value_valid': true,
              'origin': 'documento',
              'source_method': 'ocr_photo',
              'source_file_id': 'f2',
              'box': {'x': 0.1, 'y': 0.1, 'w': 0.2, 'h': 0.1},
            },
          ),
          _field(
            'tomador.morada',
            extra: {
              'position': 106,
              'value': 'Rua das Flores',
              'origin': 'cliente',
              'source_method': 'client',
            },
          ),
        ];
      final rows = await SupabaseFormRepository(db).form('r1');
      expect([for (final r in rows) r.position], [104, 105, 106, 301]);
      expect(rows[0].state, FieldState.invalidCandidate);
      expect(
        rows[0].candidates.single.box,
        const FieldBox(0.1, 0.2, 0.3, 0.05),
      );
      expect(rows[1].state, FieldState.conflict);
      expect(rows[1].conflictOptions, hasLength(2));
      expect(rows[3].readUnconfirmed, isTrue);
      expect(rows[3].bulkConfirmableRead, isFalse); // ocr_photo (4.25)
      expect(rows[3].block, FormBlock.especificos);
      expect(rows[2].state, FieldState.clientToConfirm);
      expect(rows[2].bulkConfirmableClient, isTrue);
    });

    test('leituras diretas: coberturas, leituras e exportações', () async {
      final db = FakeDbGateway()
        ..results['form_coverages'] = [
          {
            'id': 'cov1',
            'canonical_key': null,
            'read_label': 'Fenómenos Sísmicos Plus',
            'capital': '185000,00',
            'origin': 'documento',
            'source_file_id': 'f1',
            'source_page': 2,
            'box_x': 0.1,
            'box_y': 0.5,
            'box_w': 0.6,
            'box_h': 0.03,
            'status': 'a_confirmar',
          },
        ]
        ..results['file_readings'] = [
          {'file_id': 'f1', 'status': 'lido', 'field_count': 9},
          {'file_id': 'f2', 'status': '???'},
        ]
        ..results['form_exports'] = [
          {
            'id': 'e1',
            'format': 'pdf',
            'unresolved_count': 1,
            'exported_at': '2026-12-01T15:42:00Z',
          },
        ];
      final repo = SupabaseFormRepository(db);
      final cov = (await repo.coverages('r1')).single;
      expect(cov.unassociated, isTrue);
      expect(cov.readUnconfirmed, isFalse);
      expect(cov.box, const FieldBox(0.1, 0.5, 0.6, 0.03));
      final readings = await repo.readings('r1');
      expect(readings.single.fieldCount, 9);
      expect(readings.single.status, ReadingOutcome.lido);
      final exports = await repo.exports('r1');
      expect(exports.single.format, ExportFormat.pdf);
      expect(db.selects.last.$4, 'exported_at');
      expect(db.selects.last.$5, isFalse);
      expect(db.selects.first.$3, {'request_id': 'r1'});
    });

    test('escritas: parâmetros do contrato', () async {
      final db = FakeDbGateway()
        ..results['save_document_reading'] = [
          {
            'file_id': 'f1',
            'status': 'lido',
            'field_count': 3,
            'filled_count': 2,
            'conflict_count': 1,
            'invalid_count': 0,
            'coverage_count': 0,
          },
        ]
        ..results['copy_client_answers'] = [
          {'field_key': 'tomador.morada', 'value': 'Rua', 'in_conflict': false},
        ]
        ..results['save_form_field'] = [
          {
            'field_key': 'tomador.nif',
            'value': '213456789',
            'value_valid': true,
            'origin': 'mediador',
            'status': 'confirmado',
            'updated_at': '2026-12-01T15:24:00Z',
          },
        ]
        ..results['choose_form_candidate'] = [
          {
            'field_key': 'tomador.data_nascimento',
            'value': '14/03/1958',
            'value_valid': true,
            'origin': 'documento',
            'status': 'confirmado',
            'chosen': true,
          },
        ]
        ..results['confirm_form_field'] = [
          {
            'field_key': 'tomador.nome_completo',
            'status': 'confirmado',
            'confirmed_at': '2026-12-01T15:33:00Z',
          },
        ]
        ..results['confirm_form_fields_bulk'] = [
          {'field_key': 'a', 'result': 'confirmado'},
          {'field_key': 'b', 'result': 'ocr_foto'},
          {'field_key': 'c', 'result': 'alterado'},
        ]
        ..results['save_form_coverage'] = [
          {
            'coverage_id': 'cov1',
            'canonical_key': 'fenomenos_sismicos',
            'origin': 'documento',
            'status': 'confirmado',
          },
        ]
        ..results['register_form_export'] = [
          {
            'export_id': 'e1',
            'exported_at': '2026-12-01T15:42:00Z',
            'unresolved_count': 1,
          },
        ]
        ..results['get_form_metrics'] = [
          {
            'doc_type': 'cc_verso',
            'method': 'ocr_mrz',
            'auto_filled': 6,
            'confirmed_unchanged': 5,
            'corrected': 1,
          },
        ]
        ..results['get_form_status'] = [
          {
            'stage': 3,
            'items_total': 6,
            'items_accepted': 6,
            'required_total': 12,
            'required_confirmed': 3,
            'read_unconfirmed': 7,
            'unresolved_count': 2,
            'export_count': 0,
          },
        ];
      final repo = SupabaseFormRepository(db);
      final saved = await repo.saveDocumentReading('r1', 'f1', const {
        'status': 'lido',
        'method': 'ocr_mrz',
        'fields': <Object>[],
      });
      expect(saved.conflictCount, 1);
      expect(db.paramsOf('save_document_reading')!['p_file_id'], 'f1');
      await repo.copyClientAnswers('r1', const [
        ClientAnswerMapping('i3', 'tomador.morada'),
      ]);
      expect(db.paramsOf('copy_client_answers')!['p_map'], [
        {'item_id': 'i3', 'key': 'tomador.morada'},
      ]);
      expect(
        (await repo.saveField('r1', 'tomador.nif', '213456789')).origin,
        FieldOrigin.mediador,
      );
      expect((await repo.chooseCandidate('c2')).chosen, isTrue);
      expect(
        (await repo.confirmField(
          'r1',
          'tomador.nome_completo',
          'Maria',
        )).status,
        FieldStatus.confirmado,
      );
      expect(db.paramsOf('confirm_form_field')!['p_value'], 'Maria');
      final bulk = await repo.confirmFields('r1', {'a': '1', 'b': '2'});
      expect(
        [for (final r in bulk) r.outcome],
        [
          BulkConfirmOutcome.confirmado,
          BulkConfirmOutcome.ocrFoto,
          BulkConfirmOutcome.alterado,
        ],
      );
      expect(db.paramsOf('confirm_form_fields_bulk')!['p_fields'], [
        {'key': 'a', 'value': '1'},
        {'key': 'b', 'value': '2'},
      ]);
      await expectLater(
        repo.confirmFields('r1', {for (var i = 0; i < 301; i++) 'k$i': 'v'}),
        throwsA(isA<ReviewFailure>()),
      );
      await repo.saveCoverage(
        'r1',
        action: CoverageAction.confirmar,
        coverageId: 'cov1',
        canonicalKey: 'fenomenos_sismicos',
      );
      expect(db.paramsOf('save_form_coverage'), {
        'p_request_id': 'r1',
        'p_coverage_id': 'cov1',
        'p_action': 'confirmar',
        'p_canonical_key': 'fenomenos_sismicos',
        'p_capital': null,
        'p_franchise': null,
      });
      final ex = await repo.registerExport('r1', ExportFormat.xlsx, 1);
      expect(ex.unresolvedCount, 1);
      expect(db.paramsOf('register_form_export'), {
        'p_request_id': 'r1',
        'p_format': 'xlsx',
        'p_expected_unresolved': 1,
      });
      expect((await repo.metrics('r1')).single.corrected, 1);
      final st = (await repo.status('r1'))!;
      expect(st.exportBlocked, isTrue);
      expect(st.exported, isFalse);
    });

    test('get_form_status sem linhas = sem acesso (null)', () async {
      final db = FakeDbGateway()..results['get_form_status'] = <Object>[];
      expect(await SupabaseFormRepository(db).status('r1'), isNull);
    });
  });

  group('regras e telefone', () {
    test('regras: listar, criar e apagar', () async {
      final rule = {
        'rule_id': 'rule1',
        'insurer_key': 'fidelidade',
        'insurance_type_code': 'multirriscos_habitacao',
        'source_label': 'Prémio Total',
        'target_kind': 'campo',
        'target_key': 'apolice.premio',
        'created_by_name': 'Ana Martins',
        'created_at': '2026-11-30T10:00:00Z',
      };
      final db = FakeDbGateway()
        ..results['list_insurer_rules'] = [rule]
        ..results['create_insurer_rule'] = [rule]
        ..results['delete_insurer_rule'] = true;
      final repo = SupabaseInsurerRulesRepository(db);
      expect((await repo.list()).single.isField, isTrue);
      await repo.create(
        insurerKey: 'fidelidade',
        insuranceTypeCode: 'multirriscos_habitacao',
        sourceLabel: 'Prémio Total',
        targetKind: 'campo',
        targetKey: 'apolice.premio',
      );
      expect(
        db.paramsOf('create_insurer_rule')!['p_source_label'],
        'Prémio Total',
      );
      expect(await repo.delete('rule1'), isTrue);
      db.failWith('create_insurer_rule', 'label_looks_like_value');
      await expectLater(
        repo.create(
          insurerKey: 'fidelidade',
          insuranceTypeCode: 'vida',
          sourceLabel: '185 000 €',
          targetKind: 'campo',
          targetKey: 'vida.capital',
        ),
        throwsA(
          isA<ReviewFailure>().having(
            (f) => f.kind,
            'kind',
            ReviewFailureKind.labelLooksLikeValue,
          ),
        ),
      );
    });

    test('telefone: lê o próprio perfil e guarda', () async {
      final db = FakeDbGateway()
        ..results['profiles'] = [
          {'phone': '+351912345678'},
        ]
        ..results['set_my_phone'] = '912345678';
      final repo = SupabaseMediatorProfileRepository(db);
      expect(await repo.myPhone(), '+351912345678');
      expect(db.selects.single.$3, {'id': 'u-ana'});
      expect(await repo.setMyPhone('912 345 678'), '912345678');
      db.failWith('set_my_phone', 'invalid_phone');
      await expectLater(
        repo.setMyPhone('12'),
        throwsA(
          isA<ReviewFailure>().having(
            (f) => f.kind,
            'kind',
            ReviewFailureKind.invalidPhone,
          ),
        ),
      );
      db.userId = null;
      expect(await repo.myPhone(), isNull);
    });
  });
}
