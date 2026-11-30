// Tarefa 2 da 003: leitura das linhas das RPC e classificação dos erros do
// contrato (pelo código estável em `message`, nunca mostrado ao utilizador).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:promediacao/features/requests/application/file_upload.dart';
import 'package:promediacao/features/requests/data/supabase_file_storage.dart';
import 'package:promediacao/features/requests/data/supabase_responses_repository.dart';
import 'package:promediacao/features/requests/domain/file_storage.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

ResponseFailure _pg(String message, {String? code, Object? details}) =>
    SupabaseResponsesRepository.mapError(
      PostgrestException(message: message, code: code, details: details),
    );

void main() {
  group('modelos', () {
    test('linha de item com ficheiros por data e removido pelo cliente', () {
      final r = ResponseRow.fromRow({
        'row_kind': 'item',
        'request_item_id': 'i1',
        'position': 2,
        'kind': 'D',
        'label': 'Carta de condução',
        'state': 'removido_pelo_cliente',
        'text_value': null,
        'text_updated_at': null,
        'files': [
          {
            'link_id': 'l2',
            'file_id': 'f2',
            'name': null,
            'mime_type': null,
            'size_bytes': null,
            'added_at': '2026-11-29T10:00:00Z',
            'from_archive': false,
            'storage_path': null,
            'sent': true,
            'removed_at': '2026-11-30T09:00:00Z',
          },
          {
            'link_id': 'l1',
            'file_id': 'f1',
            'name': 'carta.pdf',
            'mime_type': 'application/pdf',
            'size_bytes': 1887436,
            'added_at': '2026-11-28T10:00:00Z',
            'from_archive': true,
            'storage_path': 'u/a.pdf',
            'sent': true,
            'removed_at': null,
          },
        ],
      });
      expect(r.state, ItemResponseState.removedByClient);
      expect(r.itemKind, ItemKind.document);
      expect([for (final f in r.files) f.linkId], ['l1', 'l2']);
      expect(r.files.first.isPdf, isTrue);
      expect(r.files.first.removed, isFalse);
      expect(r.files.last.removed, isTrue);
      expect(r.files.last.name, isNull);
    });

    test('item coberto esconde os ficheiros guardados (sent=false)', () {
      final r = ResponseRow.fromRow({
        'row_kind': 'item',
        'request_item_id': 'i1',
        'position': 1,
        'kind': 'D',
        'label': 'DUA',
        'state': 'coberto',
        'files': [
          {
            'link_id': 'l1',
            'file_id': 'f1',
            'name': 'dua.jpg',
            'added_at': '2026-11-28T10:00:00Z',
            'storage_path': 'u/a.jpg',
            'sent': false,
          },
        ],
      });
      expect(r.files, hasLength(1));
      expect(r.visibleFiles, isEmpty);
    });

    test('linha das condições particulares não tem item', () {
      final r = ResponseRow.fromRow({
        'row_kind': 'condicoes',
        'request_item_id': null,
        'position': 0,
        'kind': null,
        'state': 'por_responder',
        'files': [],
      });
      expect(r.isConditions, isTrue);
      expect(r.requestItemId, isNull);
    });

    test('estado desconhecido é recusado', () {
      expect(
        () => ResponseRow.fromRow({
          'row_kind': 'item',
          'request_item_id': 'i',
          'state': 'outro',
        }),
        throwsFormatException,
      );
    });

    test('progresso: falta nunca negativo, completo só com N > 0', () {
      final p = RequestProgress.fromRow({
        'request_id': 'r1',
        'stage': 1,
        'item_count': 6,
        'required_count': 2,
        'answered_count': 2,
        'covered': true,
        'file_count': null,
        'byte_count': null,
      });
      expect(p.missingCount, 0);
      expect(p.isComplete, isTrue);
      expect(p.covered, isTrue);
      expect(p.fileCount, isNull);
      final empty = RequestProgress.fromRow({
        'request_id': 'r2',
        'stage': 1,
        'required_count': 0,
        'answered_count': 0,
      });
      expect(empty.isComplete, isFalse);
    });

    test('uso do armazenamento com limites do servidor', () {
      final u = StorageUsage.fromRow({
        'used_bytes': 1024,
        'file_count': 3,
        'client_limit_bytes': 209715200,
        'request_limit_bytes': 52428800,
        'file_limit_bytes': 10485760,
        'files_per_item': 5,
      });
      expect(u.filesPerItem, 5);
      expect(u.fileLimitBytes, 10485760);
    });

    test('resultado do envio, ligação, remoção e apagar', () {
      final s = SubmitResult.fromRow({
        'request_id': 'r1',
        'stage': 2,
        'documents_sent_at': '2026-11-30T10:00:00Z',
        'file_count': 7,
        'byte_count': 9000,
        'notified_count': 2,
      });
      expect(s.stage, RequestStage.documentsSent);
      final a = AttachedFile.fromRow({
        'link_id': 'l',
        'file_id': 'f',
        'original_name': 'x.jpg',
        'mime_type': 'image/jpeg',
        'size_bytes': 10,
        'added_at': '2026-11-30T10:00:00Z',
        'from_archive': false,
        'slot_file_count': 2,
        'request_bytes': 10,
        'client_bytes': 10,
      });
      expect(a.slotFileCount, 2);
      final rm = RemovedLink.fromRow({
        'link_id': 'l',
        'file_deleted': false,
        'delete_object_path': null,
      });
      expect(rm.deleteObjectPath, isNull);
      final d = DeletedFile.fromRow({
        'file_id': 'f',
        'delete_object_path': 'u/f.jpg',
        'sent_request_count': 1,
        'draft_request_count': 0,
      });
      expect(d.deleteObjectPath, 'u/f.jpg');
    });
  });

  group('erros do contrato', () {
    test('cada código estável tem o seu tipo', () {
      final cases = {
        'request_not_found': ResponseFailureKind.notFound,
        'item_not_found': ResponseFailureKind.notFound,
        'request_locked': ResponseFailureKind.requestLocked,
        'access_withdrawn': ResponseFailureKind.accessWithdrawn,
        'wrong_item_kind': ResponseFailureKind.wrongItemKind,
        'text_too_long': ResponseFailureKind.textTooLong,
        'policy_conditions_not_allowed':
            ResponseFailureKind.policyConditionsNotAllowed,
        'file_not_found': ResponseFailureKind.fileNotFound,
        'link_not_found': ResponseFailureKind.linkNotFound,
        'invalid_file_type': ResponseFailureKind.invalidFileType,
        'file_too_large': ResponseFailureKind.fileTooLarge,
        'too_many_files': ResponseFailureKind.tooManyFiles,
        'request_quota_exceeded': ResponseFailureKind.requestQuotaExceeded,
        'client_quota_exceeded': ResponseFailureKind.clientQuotaExceeded,
        'incomplete': ResponseFailureKind.incomplete,
        'file_missing': ResponseFailureKind.fileMissing,
        'already_submitted': ResponseFailureKind.alreadySubmitted,
      };
      cases.forEach((message, kind) {
        expect(_pg(message, code: 'P0001').kind, kind, reason: message);
      });
    });

    test('limites vêm de details', () {
      expect(_pg('text_too_long', details: '1000').limit, 1000);
      expect(_pg('file_too_large', details: '10485760').limit, 10485760);
      expect(_pg('too_many_files', details: '5').limit, 5);
      expect(
        _pg('request_quota_exceeded', details: '52428800').limit,
        52428800,
      );
      expect(
        _pg('client_quota_exceeded', details: '209715200').limit,
        209715200,
      );
    });

    test('incomplete e file_missing trazem os itens por ordem', () {
      expect(_pg('incomplete', details: 'i3, i1').itemIds, ['i3', 'i1']);
      expect(_pg('file_missing', details: 'condicoes').itemIds, ['condicoes']);
    });

    test('already_submitted traz a data do envio', () {
      final f = _pg('already_submitted', details: '2026-11-28T18:20:00+00:00');
      expect(f.sentAt, DateTime.utc(2026, 11, 28, 18, 20));
    });

    test('limites: o objeto deve ser apagado; acesso e rede não', () {
      expect(_pg('too_many_files').kind.isLimit, isTrue);
      expect(_pg('invalid_file_type').kind.isLimit, isTrue);
      expect(_pg('client_quota_exceeded').kind.isLimit, isTrue);
      expect(_pg('access_withdrawn').kind.isLimit, isFalse);
      expect(_pg('file_not_found').kind.isLimit, isFalse);
    });

    test('código desconhecido, rede e formato', () {
      expect(_pg('boom').kind, ResponseFailureKind.unknown);
      expect(
        SupabaseResponsesRepository.mapError(
          const SocketException('sem rede'),
        ).kind,
        ResponseFailureKind.network,
      );
      expect(
        SupabaseResponsesRepository.mapError(const FormatException('x')).kind,
        ResponseFailureKind.unknown,
      );
    });
  });

  group('Storage', () {
    test('objeto que já existe conta como carregado (sem duplicar)', () {
      expect(
        SupabaseRequestFileStorage.mapError(
          const StorageException(
            'The resource already exists',
            error: 'Duplicate',
            statusCode: '409',
          ),
        ),
        isNull,
      );
    });

    test('recusa da política = quota ou uploads por registar', () {
      final f = SupabaseRequestFileStorage.mapError(
        const StorageException(
          'new row violates row-level security policy',
          error: 'Unauthorized',
          statusCode: '403',
        ),
      );
      expect(f?.kind, ResponseFailureKind.storageRejected);
    });

    test('tamanho e tipo recusados pelo bucket', () {
      expect(
        SupabaseRequestFileStorage.mapError(
          const StorageException('Payload too large', statusCode: '413'),
        )?.kind,
        ResponseFailureKind.fileTooLarge,
      );
      expect(
        SupabaseRequestFileStorage.mapError(
          const StorageException('mime type not supported', statusCode: '415'),
        )?.kind,
        ResponseFailureKind.invalidFileType,
      );
    });

    test('sem rede', () {
      expect(
        SupabaseRequestFileStorage.mapError(const SocketException('x'))?.kind,
        ResponseFailureKind.network,
      );
    });

    test('URL assinada expira aos 60 s', () {
      final at = DateTime.utc(2026, 11, 30, 10);
      final u = SignedFileUrl(
        url: Uri.parse('https://x.test/a'),
        expiresAt: at.add(signedUrlLifetime),
      );
      expect(u.isExpired(at.add(const Duration(seconds: 59))), isFalse);
      expect(u.isExpired(at.add(const Duration(seconds: 60))), isTrue);
    });
  });

  group('caminho do objeto', () {
    test('uid/uuid v4.ext, minúsculas, só identificadores', () {
      final p = newObjectPath('0F6A2C1E-AAAA-4BBB-8CCC-DDDDEEEEFFFF', 'JPG');
      expect(
        p,
        matches(
          RegExp(
            r'^0f6a2c1e-aaaa-4bbb-8ccc-ddddeeeeffff/'
            r'[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-'
            r'[0-9a-f]{12}\.jpg$',
          ),
        ),
      );
      expect(newObjectPath('u', 'pdf'), isNot(newObjectPath('u', 'pdf')));
    });

    test('extensão fora de pdf/jpg/png é recusada', () {
      expect(() => newObjectPath('u', 'heic'), throwsArgumentError);
    });
  });
}
