import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/reopen_models.dart';
import '../domain/response_models.dart';
import '../domain/responses_repository.dart';

/// Implementação sobre as RPC da migração 003 (contrato no topo de
/// `supabase/migrations/20261129120000_003_responses.sql`). Os erros do
/// servidor chegam com um código estável em `message`; são traduzidos para
/// [ResponseFailure] e a `message` nunca chega à UI.
class SupabaseResponsesRepository implements ResponsesRepository {
  SupabaseResponsesRepository(this._client) : _rpcOverride = null;

  /// Para testes: as RPC passam por [rpc] em vez do cliente do Supabase.
  SupabaseResponsesRepository.withRpc(
    Future<Object?> Function(String fn, Map<String, dynamic>? params) rpc,
  ) : _client = null,
      _rpcOverride = rpc;

  final SupabaseClient? _client;
  final Future<Object?> Function(String fn, Map<String, dynamic>? params)?
  _rpcOverride;

  /// Máximo de ids por chamada a `get_requests_progress`.
  static const progressBatch = 200;

  @override
  Future<List<ResponseRow>> responses(String requestId) => _guard(() async {
    final rows = await _rpc('get_request_responses', {
      'p_request_id': requestId,
    });
    return [for (final r in rows) ResponseRow.fromRow(r)]..sort(_byPosition);
  });

  @override
  Future<Map<String, RequestProgress>> progress(List<String> requestIds) =>
      _guard(() async {
        final out = <String, RequestProgress>{};
        final ids = requestIds.toSet().toList();
        for (var i = 0; i < ids.length; i += progressBatch) {
          final end = i + progressBatch > ids.length
              ? ids.length
              : i + progressBatch;
          final rows = await _rpc('get_requests_progress', {
            'p_request_ids': ids.sublist(i, end),
          });
          for (final r in rows) {
            final p = RequestProgress.fromRow(r);
            out[p.requestId] = p;
          }
        }
        return out;
      });

  @override
  Future<SavedAnswer> saveItemAnswer(String requestItemId, String text) =>
      _guard(() async {
        final row = await _one('save_item_answer', {
          'p_request_item_id': requestItemId,
          'p_text': text,
        });
        return SavedAnswer.fromRow(row);
      });

  @override
  Future<AttachedFile> attachNewFile({
    required String requestId,
    required String? requestItemId,
    required String objectName,
    required String originalName,
  }) => _guard(() async {
    final row = await _one('attach_new_file', {
      'p_request_id': requestId,
      'p_request_item_id': requestItemId,
      'p_object_name': objectName,
      'p_original_name': originalName,
    });
    return AttachedFile.fromRow(row);
  });

  @override
  Future<AttachedFile> attachArchiveFile({
    required String requestId,
    required String? requestItemId,
    required String fileId,
  }) => _guard(() async {
    final row = await _one('attach_archive_file', {
      'p_request_id': requestId,
      'p_request_item_id': requestItemId,
      'p_file_id': fileId,
    });
    return AttachedFile.fromRow(row);
  });

  @override
  Future<ReplacedFile> replaceRequestFile({
    required String linkId,
    required String objectName,
    required String originalName,
  }) => _guard(() async {
    final row = await _one('replace_request_file', {
      'p_link_id': linkId,
      'p_object_name': objectName,
      'p_original_name': originalName,
    });
    return ReplacedFile.fromRow(row);
  });

  @override
  Future<RemovedLink> removeRequestFile(String linkId) => _guard(() async {
    final row = await _one('remove_request_file', {'p_link_id': linkId});
    return RemovedLink.fromRow(row);
  });

  @override
  Future<DeletedFile> deleteMyFile(String fileId) => _guard(() async {
    final row = await _one('delete_my_file', {'p_file_id': fileId});
    return DeletedFile.fromRow(row);
  });

  @override
  Future<List<FileUsage>> fileUsage(String fileId) => _guard(() async {
    final rows = await _rpc('get_file_usage', {'p_file_id': fileId});
    return [for (final r in rows) FileUsage.fromRow(r)];
  });

  @override
  Future<List<ArchiveSuggestion>> archiveSuggestions(String requestId) =>
      _guard(() async {
        final rows = await _rpc('list_archive_suggestions', {
          'p_request_id': requestId,
        });
        return [for (final r in rows) ArchiveSuggestion.fromRow(r)];
      });

  @override
  Future<SubmitResult> submit(String requestId) => _guard(() async {
    final row = await _one('submit_request', {'p_request_id': requestId});
    return SubmitResult.fromRow(row);
  });

  @override
  Future<StorageUsage> storageUsage() => _guard(() async {
    final rows = await _rpc('my_storage_usage', null);
    return rows.isEmpty
        ? const StorageUsage(usedBytes: 0, fileCount: 0)
        : StorageUsage.fromRow(rows.first);
  });

  @override
  Future<List<String>> pendingFileDeletions() => _guard(() async {
    final rows = await _rpc('my_pending_file_deletions', null);
    return [
      for (final r in rows)
        if (r['storage_path'] is String) r['storage_path'] as String,
    ];
  });

  @override
  Future<List<ReopenedItem>> reopenedItems(String requestId) =>
      _guard(() async {
        final rows = await _rpc('get_my_reopened_items', {
          'p_request_id': requestId,
        });
        return [for (final r in rows) ReopenedItem.fromRow(r)]
          ..sort((a, b) => a.position.compareTo(b.position));
      });

  @override
  Future<ResubmitResult> resubmit(String requestId) => _guard(() async {
    final row = await _one('resubmit_request', {'p_request_id': requestId});
    return ResubmitResult.fromRow(row);
  });

  @override
  Future<FileCheckMark> setFileCheck(String linkId, String? checkKind) =>
      _guard(() async {
        final row = await _one('set_file_check', {
          'p_link_id': linkId,
          'p_check_kind': checkKind,
        });
        return FileCheckMark.fromRow(row);
      });

  @override
  Future<bool> recordUploadCheck(
    String requestId,
    UploadCheckOutcome outcome,
    String reason,
    UploadCheckChoice choice,
  ) => _guard(() async {
    final v = await _call('record_upload_check', {
      'p_request_id': requestId,
      'p_outcome': outcome.code,
      'p_reason': reason,
      'p_choice': choice.code,
    });
    return v == true || (v is List && v.isNotEmpty && v.first == true);
  });

  @override
  Future<RequestContacts?> requestContacts(String requestId) =>
      _guard(() async {
        final rows = await _rpc('get_request_contacts', {
          'p_request_id': requestId,
        });
        return rows.isEmpty ? null : RequestContacts.fromRow(rows.first);
      });

  Future<Object?> _call(String fn, Map<String, dynamic>? params) =>
      _rpcOverride != null
      ? _rpcOverride(fn, params)
      : _client!.rpc<dynamic>(fn, params: params);

  Future<List<Map<String, dynamic>>> _rpc(
    String fn,
    Map<String, dynamic>? params,
  ) async => _rows(await _call(fn, params));

  /// RPC de escrita: uma linha. Sem linhas não se sabe o que aconteceu.
  Future<Map<String, dynamic>> _one(
    String fn,
    Map<String, dynamic> params,
  ) async {
    final rows = await _rpc(fn, params);
    if (rows.isEmpty) throw const ResponseFailure(ResponseFailureKind.unknown);
    return rows.first;
  }

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ResponseFailure {
      rethrow;
    } on Object catch (e) {
      throw mapError(e);
    }
  }

  /// Classificação das falhas das RPC (pública para teste). Decide pelo
  /// código estável em `message`; `details` traz o contexto indicado.
  static ResponseFailure mapError(Object e) {
    if (e is ResponseFailure) return e;
    if (e is PostgrestException) {
      final details = e.details is String ? e.details as String : null;
      ResponseFailure limit(ResponseFailureKind k) =>
          ResponseFailure(k, limit: int.tryParse(details?.trim() ?? ''));
      return switch (e.message) {
        'request_not_found' ||
        'item_not_found' => const ResponseFailure(ResponseFailureKind.notFound),
        'request_locked' => const ResponseFailure(
          ResponseFailureKind.requestLocked,
        ),
        'access_withdrawn' => const ResponseFailure(
          ResponseFailureKind.accessWithdrawn,
        ),
        'wrong_item_kind' => const ResponseFailure(
          ResponseFailureKind.wrongItemKind,
        ),
        'text_too_long' => limit(ResponseFailureKind.textTooLong),
        'policy_conditions_not_allowed' => const ResponseFailure(
          ResponseFailureKind.policyConditionsNotAllowed,
        ),
        'file_not_found' => const ResponseFailure(
          ResponseFailureKind.fileNotFound,
        ),
        'link_not_found' => const ResponseFailure(
          ResponseFailureKind.linkNotFound,
        ),
        'invalid_file_type' => const ResponseFailure(
          ResponseFailureKind.invalidFileType,
        ),
        'file_too_large' => limit(ResponseFailureKind.fileTooLarge),
        'too_many_files' => limit(ResponseFailureKind.tooManyFiles),
        'request_quota_exceeded' => limit(
          ResponseFailureKind.requestQuotaExceeded,
        ),
        'client_quota_exceeded' => limit(
          ResponseFailureKind.clientQuotaExceeded,
        ),
        'incomplete' => ResponseFailure(
          ResponseFailureKind.incomplete,
          itemIds: _ids(details),
        ),
        'file_missing' => ResponseFailure(
          ResponseFailureKind.fileMissing,
          itemIds: _ids(details),
        ),
        'file_already_sent' => const ResponseFailure(
          ResponseFailureKind.fileAlreadySent,
        ),
        'nothing_to_resubmit' => const ResponseFailure(
          ResponseFailureKind.nothingToResubmit,
        ),
        'invalid_check_kind' => const ResponseFailure(
          ResponseFailureKind.invalidCheckKind,
        ),
        'invalid_input' => const ResponseFailure(
          ResponseFailureKind.invalidInput,
        ),
        'already_submitted' => ResponseFailure(
          ResponseFailureKind.alreadySubmitted,
          sentAt: DateTime.tryParse(details?.trim() ?? ''),
        ),
        _ => const ResponseFailure(ResponseFailureKind.unknown),
      };
    }
    if (e is AuthRetryableFetchException) {
      return const ResponseFailure(ResponseFailureKind.network);
    }
    if (e is AuthException || e is FormatException || e is TypeError) {
      return const ResponseFailure(ResponseFailureKind.unknown);
    }
    // ClientException, SocketException, TimeoutException...: sem rede.
    return const ResponseFailure(ResponseFailureKind.network);
  }

  static List<String> _ids(String? details) => [
    if (details != null)
      for (final c in details.split(','))
        if (c.trim().isNotEmpty) c.trim(),
  ];

  static int _byPosition(ResponseRow a, ResponseRow b) {
    // As condições particulares abrem o grupo Documentos.
    if (a.isConditions != b.isConditions) return a.isConditions ? -1 : 1;
    return a.position.compareTo(b.position);
  }
}

List<Map<String, dynamic>> _rows(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
  if (v is Map) Map<String, dynamic>.from(v),
];
