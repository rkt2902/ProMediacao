import '../domain/form_models.dart';
import '../domain/review_failure.dart';
import '../domain/review_models.dart';
import '../domain/review_repository.dart';
import 'db_gateway.dart';
import 'review_errors.dart';

/// Revisão por item e etapas (RPC da migração 004a).
class SupabaseReviewRepository implements ReviewRepository {
  SupabaseReviewRepository(this._db);

  final DbGateway _db;

  /// Máximo de ids em "Aceitar tudo" (contrato: > 200 = `invalid_input`).
  static const maxAcceptIds = 200;

  @override
  Future<List<ReviewItemRow>> review(String requestId) => guardReview(() async {
    final rows = rpcRows(
      await _db.rpc('get_request_review', {'p_request_id': requestId}),
    );
    return [for (final r in rows) ReviewItemRow.fromRow(r)]
      ..sort((a, b) => a.position.compareTo(b.position));
  });

  @override
  Future<ReviewDecision> reviewItem(
    String requestItemId,
    ReviewAction action, {
    String? note,
  }) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('review_item', {
        'p_request_item_id': requestItemId,
        'p_action': action.code,
        'p_note': note,
      }),
    );
    return ReviewDecision.fromRow(row);
  });

  @override
  Future<List<String>> acceptPending(String requestId, List<String> itemIds) =>
      guardReview(() async {
        if (itemIds.length > maxAcceptIds) {
          throw const ReviewFailure(ReviewFailureKind.invalidInput);
        }
        final rows = rpcRows(
          await _db.rpc('accept_pending_items', {
            'p_request_id': requestId,
            'p_item_ids': itemIds,
          }),
        );
        return [
          for (final r in rows)
            if (r['request_item_id'] is String) r['request_item_id'] as String,
        ];
      });

  @override
  Future<ReopenSent> sendReopenRequests(String requestId, int expectedCount) =>
      guardReview(() async {
        final row = oneRow(
          await _db.rpc('send_reopen_requests', {
            'p_request_id': requestId,
            'p_expected_count': expectedCount,
          }),
        );
        return ReopenSent.fromRow(row);
      });

  @override
  Future<StageChange> startReview(String requestId) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('start_review', {'p_request_id': requestId}),
    );
    return StageChange.fromRow(row);
  });

  @override
  Future<StageChange> markSentToInsurers(String requestId) =>
      guardReview(() async {
        final row = oneRow(
          await _db.rpc('mark_sent_to_insurers', {'p_request_id': requestId}),
        );
        return StageChange.fromRow(row);
      });
}

/// Ficha, leituras, coberturas, exportação e métricas.
class SupabaseFormRepository implements FormRepository {
  SupabaseFormRepository(this._db);

  final DbGateway _db;

  /// Máximo de campos em "Confirmar todos" (contrato: 300).
  static const maxBulk = 300;

  @override
  Future<List<FormFieldRow>> form(String requestId) => guardReview(() async {
    final rows = rpcRows(
      await _db.rpc('get_form', {'p_request_id': requestId}),
    );
    return [for (final r in rows) FormFieldRow.fromRow(r)]
      ..sort((a, b) => a.position.compareTo(b.position));
  });

  @override
  Future<FormStatus?> status(String requestId) => guardReview(() async {
    final rows = rpcRows(
      await _db.rpc('get_form_status', {'p_request_id': requestId}),
    );
    return rows.isEmpty ? null : FormStatus.fromRow(rows.first);
  });

  @override
  Future<List<FormCoverage>> coverages(String requestId) =>
      guardReview(() async {
        final rows = await _db.select(
          'form_coverages',
          FormCoverage.columns,
          eq: {'request_id': requestId},
          orderBy: 'created_at',
        );
        return [for (final r in rows) FormCoverage.fromRow(r)];
      });

  @override
  Future<List<FileReadingRow>> readings(String requestId) =>
      guardReview(() async {
        final rows = await _db.select(
          'file_readings',
          FileReadingRow.columns,
          eq: {'request_id': requestId},
        );
        return [for (final r in rows) ?FileReadingRow.fromRow(r)];
      });

  @override
  Future<List<ExportRow>> exports(String requestId) => guardReview(() async {
    final rows = await _db.select(
      'form_exports',
      ExportRow.columns,
      eq: {'request_id': requestId},
      orderBy: 'exported_at',
      ascending: false,
    );
    return [for (final r in rows) ?ExportRow.fromRow(r)];
  });

  @override
  Future<SavedReading> saveDocumentReading(
    String requestId,
    String fileId,
    Map<String, Object?> reading,
  ) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('save_document_reading', {
        'p_request_id': requestId,
        'p_file_id': fileId,
        'p_reading': reading,
      }),
    );
    return SavedReading.fromRow(row);
  });

  @override
  Future<List<CopiedAnswer>> copyClientAnswers(
    String requestId,
    List<ClientAnswerMapping> map,
  ) => guardReview(() async {
    final rows = rpcRows(
      await _db.rpc('copy_client_answers', {
        'p_request_id': requestId,
        'p_map': [for (final m in map) m.toJson()],
      }),
    );
    return [for (final r in rows) CopiedAnswer.fromRow(r)];
  });

  @override
  Future<SavedField> saveField(
    String requestId,
    String fieldKey,
    String value,
  ) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('save_form_field', {
        'p_request_id': requestId,
        'p_field_key': fieldKey,
        'p_value': value,
      }),
    );
    return SavedField.fromRow(row);
  });

  @override
  Future<SavedField> chooseCandidate(String candidateId) => guardReview(
    () async {
      final row = oneRow(
        await _db.rpc('choose_form_candidate', {'p_candidate_id': candidateId}),
      );
      return SavedField.fromRow(row);
    },
  );

  @override
  Future<ConfirmedField> confirmField(
    String requestId,
    String fieldKey,
    String seenValue,
  ) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('confirm_form_field', {
        'p_request_id': requestId,
        'p_field_key': fieldKey,
        'p_value': seenValue,
      }),
    );
    return ConfirmedField.fromRow(row);
  });

  @override
  Future<List<BulkConfirmResult>> confirmFields(
    String requestId,
    Map<String, String> seen,
  ) => guardReview(() async {
    if (seen.length > maxBulk) {
      throw const ReviewFailure(ReviewFailureKind.invalidInput);
    }
    final rows = rpcRows(
      await _db.rpc('confirm_form_fields_bulk', {
        'p_request_id': requestId,
        'p_fields': [
          for (final e in seen.entries) {'key': e.key, 'value': e.value},
        ],
      }),
    );
    return [for (final r in rows) BulkConfirmResult.fromRow(r)];
  });

  @override
  Future<SavedCoverage> saveCoverage(
    String requestId, {
    required CoverageAction action,
    String? coverageId,
    String? canonicalKey,
    String? capital,
    String? franchise,
  }) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('save_form_coverage', {
        'p_request_id': requestId,
        'p_coverage_id': coverageId,
        'p_action': action.code,
        'p_canonical_key': canonicalKey,
        'p_capital': capital,
        'p_franchise': franchise,
      }),
    );
    return SavedCoverage.fromRow(row);
  });

  @override
  Future<ExportRecord> registerExport(
    String requestId,
    ExportFormat format,
    int expectedUnresolved,
  ) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('register_form_export', {
        'p_request_id': requestId,
        'p_format': format.code,
        'p_expected_unresolved': expectedUnresolved,
      }),
    );
    return ExportRecord.fromRow(row);
  });

  @override
  Future<List<FormMetric>> metrics(String requestId) => guardReview(() async {
    final rows = rpcRows(
      await _db.rpc('get_form_metrics', {'p_request_id': requestId}),
    );
    return [for (final r in rows) FormMetric.fromRow(r)];
  });
}

/// Regras de leitura do escritório.
class SupabaseInsurerRulesRepository implements InsurerRulesRepository {
  SupabaseInsurerRulesRepository(this._db);

  final DbGateway _db;

  @override
  Future<List<OfficeRule>> list() => guardReview(() async {
    final rows = rpcRows(await _db.rpc('list_insurer_rules'));
    return [for (final r in rows) OfficeRule.fromRow(r)];
  });

  @override
  Future<OfficeRule> create({
    required String insurerKey,
    required String insuranceTypeCode,
    required String sourceLabel,
    required String targetKind,
    required String targetKey,
  }) => guardReview(() async {
    final row = oneRow(
      await _db.rpc('create_insurer_rule', {
        'p_insurer_key': insurerKey,
        'p_insurance_type_code': insuranceTypeCode,
        'p_source_label': sourceLabel,
        'p_target_kind': targetKind,
        'p_target_key': targetKey,
      }),
    );
    return OfficeRule.fromRow(row);
  });

  @override
  Future<bool> delete(String ruleId) => guardReview(() async {
    final v = await _db.rpc('delete_insurer_rule', {'p_rule_id': ruleId});
    return v == true || (v is List && v.isNotEmpty && v.first == true);
  });
}

/// Telefone do mediador (D6).
class SupabaseMediatorProfileRepository implements MediatorProfileRepository {
  SupabaseMediatorProfileRepository(this._db);

  final DbGateway _db;

  @override
  Future<String?> myPhone() => guardReview(() async {
    final id = _db.userId;
    if (id == null) return null;
    final rows = await _db.select('profiles', 'phone', eq: {'id': id});
    final v = rows.isEmpty ? null : rows.first['phone'];
    return v is String && v.isNotEmpty ? v : null;
  });

  @override
  Future<String?> setMyPhone(String phone) => guardReview(() async {
    final v = await _db.rpc('set_my_phone', {'p_phone': phone});
    final s = v is List && v.isNotEmpty ? v.first : v;
    return s is String && s.isNotEmpty ? s : null;
  });
}
