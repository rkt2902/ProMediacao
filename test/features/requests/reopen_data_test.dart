// Tarefa 3 da 004a, lado do cliente: RPC novas da 004a (itens reabertos,
// novo envio, marca "Enviado com aviso", métrica, contactos), códigos de
// erro novos e pistas pelo rótulo do item.
import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/requests/data/supabase_responses_repository.dart';
import 'package:promediacao/features/requests/domain/document_hints.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Rpc {
  final Map<String, Object?> results = {};
  final Map<String, String> errors = {};
  final Map<String, Map<String, dynamic>?> params = {};

  Future<Object?> call(String fn, Map<String, dynamic>? p) async {
    params[fn] = p;
    final code = errors.remove(fn);
    if (code != null) throw PostgrestException(message: code, details: 'i1,i2');
    return results[fn];
  }
}

void main() {
  test('códigos novos da 004a', () {
    ResponseFailureKind k(String m) => SupabaseResponsesRepository.mapError(
      PostgrestException(message: m),
    ).kind;
    expect(k('file_already_sent'), ResponseFailureKind.fileAlreadySent);
    expect(k('nothing_to_resubmit'), ResponseFailureKind.nothingToResubmit);
    expect(k('invalid_check_kind'), ResponseFailureKind.invalidCheckKind);
    expect(k('invalid_input'), ResponseFailureKind.invalidInput);
    expect(k('request_locked'), ResponseFailureKind.requestLocked);
    expect(k('access_withdrawn'), ResponseFailureKind.accessWithdrawn);
    expect(k('link_not_found'), ResponseFailureKind.linkNotFound);
  });

  test('ficheiro com a marca "Enviado com aviso"', () {
    final f = ResponseFile.fromJson({
      'link_id': 'l1',
      'file_id': 'f1',
      'added_at': '2026-11-29T10:00:00Z',
      'check_kind': 'cc_falta_verso',
      'checked_at': '2026-11-29T10:05:00Z',
    });
    expect(f.checkKind, CheckKind.ccFaltaVerso);
    expect(f.checkedAt, DateTime.utc(2026, 11, 29, 10, 5));
  });

  group('RPC do cliente', () {
    late _Rpc rpc;
    late SupabaseResponsesRepository repo;

    setUp(() {
      rpc = _Rpc();
      repo = SupabaseResponsesRepository.withRpc(rpc.call);
    });

    test('itens reabertos por posição', () async {
      rpc.results['get_my_reopened_items'] = [
        {
          'request_item_id': 'i3',
          'position': 3,
          'kind': 'I',
          'label': 'Morada',
          'note': 'Falta o código postal.',
          'requested_by_name': 'Ana Martins',
          'reopened_at': '2026-12-01T10:00:00Z',
          'draft_text': 'Rua das Flores, 4000-001 Porto',
          'draft_updated_at': '2026-12-01T11:00:00Z',
          'new_file_count': 0,
          'ready': true,
        },
        {
          'request_item_id': 'i1',
          'position': 1,
          'kind': 'D',
          'label': 'CC',
          'note': 'Falta o verso.',
          'reopened_at': '2026-12-01T10:00:00Z',
          'new_file_count': 0,
          'ready': false,
        },
      ];
      final items = await repo.reopenedItems('r1');
      expect(rpc.params['get_my_reopened_items'], {'p_request_id': 'r1'});
      expect([for (final i in items) i.requestItemId], ['i1', 'i3']);
      expect(items.last.ready, isTrue);
      expect(items.last.draftText, startsWith('Rua'));
      expect(items.first.requestedByName, isNull);
    });

    test('novo envio devolve os objetos a apagar', () async {
      rpc.results['resubmit_request'] = [
        {
          'request_id': 'r1',
          'item_count': 2,
          'notified_count': 1,
          'delete_object_paths': ['u/a.jpg', null, 'u/b.pdf'],
        },
      ];
      final r = await repo.resubmit('r1');
      expect(r.deleteObjectPaths, ['u/a.jpg', 'u/b.pdf']);
      rpc.errors['resubmit_request'] = 'incomplete';
      await expectLater(
        repo.resubmit('r1'),
        throwsA(
          isA<ResponseFailure>()
              .having((f) => f.kind, 'kind', ResponseFailureKind.incomplete)
              .having((f) => f.itemIds, 'itens', ['i1', 'i2']),
        ),
      );
      rpc.errors['resubmit_request'] = 'nothing_to_resubmit';
      await expectLater(
        repo.resubmit('r1'),
        throwsA(
          isA<ResponseFailure>().having(
            (f) => f.kind,
            'kind',
            ResponseFailureKind.nothingToResubmit,
          ),
        ),
      );
    });

    test('marca, métrica e contactos', () async {
      rpc.results['set_file_check'] = [
        {
          'link_id': 'l1',
          'check_kind': 'desfocada',
          'checked_at': '2026-12-01T10:00:00Z',
        },
      ];
      rpc.results['record_upload_check'] = true;
      rpc.results['get_request_contacts'] = [
        {
          'office_name': 'Ribeira Seguros',
          'mediator_name': 'Ana Martins',
          'mediator_email': 'ana@ribeira.pt',
          'mediator_phone': null,
        },
      ];
      expect(
        (await repo.setFileCheck('l1', 'desfocada')).checkKind,
        'desfocada',
      );
      expect(rpc.params['set_file_check'], {
        'p_link_id': 'l1',
        'p_check_kind': 'desfocada',
      });
      expect(
        await repo.recordUploadCheck(
          'r1',
          UploadCheckOutcome.bloqueio,
          'resolucao',
          UploadCheckChoice.falarMediador,
        ),
        isTrue,
      );
      expect(rpc.params['record_upload_check'], {
        'p_request_id': 'r1',
        'p_outcome': 'bloqueio',
        'p_reason': 'resolucao',
        'p_choice': 'falar_mediador',
      });
      final c = (await repo.requestContacts('r1'))!;
      expect(c.mediatorPhone, isNull);
      expect(c.mediatorEmail, 'ana@ribeira.pt');
      rpc.results['get_request_contacts'] = <Object>[];
      expect(await repo.requestContacts('r1'), isNull);
      rpc.errors['set_file_check'] = 'invalid_check_kind';
      await expectLater(
        repo.setFileCheck('l1', 'x'),
        throwsA(
          isA<ResponseFailure>().having(
            (f) => f.kind,
            'kind',
            ResponseFailureKind.invalidCheckKind,
          ),
        ),
      );
    });
  });

  group('pistas pelo rótulo do item', () {
    test('documento pedido', () {
      expect(
        docFamilyForItem('Dados do tomador (Cartão de Cidadão)'),
        DocFamily.cc,
      );
      expect(
        docFamilyForItem('Dados do tomador (CC para particulares)'),
        DocFamily.cc,
      );
      expect(docFamilyForItem('Carta de condução'), DocFamily.cartaConducao);
      expect(
        docFamilyForItem('Documento Único Automóvel (DUA / livrete)'),
        DocFamily.dua,
      );
      expect(
        docFamilyForItem('Caderneta predial do imóvel'),
        DocFamily.cadernetaPredial,
      );
      expect(
        docFamilyForItem(null, isConditions: true),
        DocFamily.condicoesParticulares,
      );
      expect(docFamilyForItem('Plantas'), isNull);
      expect(docFamilyForItem('Dados do tomador (empresa)'), isNull);
    });

    test('itens de saúde nunca são lidos', () {
      expect(
        isHealthItem('Exames e relatórios médicos (se aplicável)'),
        isTrue,
      );
      expect(isHealthItem('Questionário clínico'), isTrue);
      expect(isHealthItem('Coberturas e capitais pretendidos'), isFalse);
      expect(isHealthItem(null), isFalse);
    });
  });
}
