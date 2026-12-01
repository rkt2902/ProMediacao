/// Modelos da 004a do lado do cliente: itens pedidos de novo, novo envio,
/// marca "Enviado com aviso", métrica da verificação no envio e contactos do
/// mediador. Espelham o contrato no topo de
/// `supabase/migrations/20261201120000_004a_review_sheet.sql`.
library;

import 'request_models.dart';

/// Tipos de aviso aceites por `set_file_check` (lista fechada do servidor).
abstract final class CheckKind {
  static const desfocada = 'desfocada';
  static const escura = 'escura';
  static const clara = 'clara';
  static const cortada = 'cortada';
  static const tipoIncerto = 'tipo_incerto';
  static const ladoIncerto = 'lado_incerto';
  static const mrzIlegivel = 'mrz_ilegivel';
  static const ccFaltaVerso = 'cc_falta_verso';
  static const ccFaltaFrente = 'cc_falta_frente';
  static const camposEmFalta = 'campos_em_falta';
  static const verificacaoNaoCorreu = 'verificacao_nao_correu';

  static const all = {
    desfocada,
    escura,
    clara,
    cortada,
    tipoIncerto,
    ladoIncerto,
    mrzIlegivel,
    ccFaltaVerso,
    ccFaltaFrente,
    camposEmFalta,
    verificacaoNaoCorreu,
  };
}

/// Item reaberto pelo mediador (`get_my_reopened_items`).
class ReopenedItem {
  const ReopenedItem({
    required this.requestItemId,
    required this.position,
    required this.label,
    required this.note,
    required this.reopenedAt,
    required this.newFileCount,
    required this.ready,
    this.kind,
    this.requestedByName,
    this.draftText,
    this.draftUpdatedAt,
  });

  final String requestItemId;
  final int position;
  final ItemKind? kind;
  final String label;

  /// Motivo do mediador ("Motivo de {mediador}").
  final String note;
  final String? requestedByName;
  final DateTime reopenedAt;

  /// Rascunho do Dado (o mediador não o vê até ao novo envio).
  final String? draftText;
  final DateTime? draftUpdatedAt;
  final int newFileCount;

  /// Tem resposta nova (rascunho ou ficheiro novo vivo).
  final bool ready;

  factory ReopenedItem.fromRow(Map<String, dynamic> row) {
    final id = row['request_item_id'];
    final at = _date(row['reopened_at']);
    if (id is! String || at == null) {
      throw const FormatException('Item reaberto inválido');
    }
    return ReopenedItem(
      requestItemId: id,
      position: _int(row['position']) ?? 0,
      kind: ItemKind.parse(row['kind']),
      label: _text(row['label']) ?? '',
      note: row['note'] is String ? row['note'] as String : '',
      requestedByName: _text(row['requested_by_name']),
      reopenedAt: at,
      draftText: row['draft_text'] is String
          ? row['draft_text'] as String
          : null,
      draftUpdatedAt: _date(row['draft_updated_at']),
      newFileCount: _int(row['new_file_count']) ?? 0,
      ready: row['ready'] == true,
    );
  }
}

/// Resposta de `resubmit_request` ("Enviar ao escritório" na etapa 2).
class ResubmitResult {
  const ResubmitResult({
    required this.requestId,
    required this.itemCount,
    required this.notifiedCount,
    this.deleteObjectPaths = const [],
  });

  final String requestId;
  final int itemCount;
  final int notifiedCount;

  /// Objetos antigos que passaram a lápide: a app apaga-os no Storage.
  final List<String> deleteObjectPaths;

  factory ResubmitResult.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    if (id is! String) throw const FormatException('Novo envio inválido');
    final paths = row['delete_object_paths'];
    return ResubmitResult(
      requestId: id,
      itemCount: _int(row['item_count']) ?? 0,
      notifiedCount: _int(row['notified_count']) ?? 0,
      deleteObjectPaths: [
        if (paths is List)
          for (final p in paths)
            if (p is String && p.isNotEmpty) p,
      ],
    );
  }
}

/// Resposta de `set_file_check`.
class FileCheckMark {
  const FileCheckMark({required this.linkId, this.checkKind, this.checkedAt});

  final String linkId;
  final String? checkKind;
  final DateTime? checkedAt;

  factory FileCheckMark.fromRow(Map<String, dynamic> row) => FileCheckMark(
    linkId: '${row['link_id'] ?? ''}',
    checkKind: _text(row['check_kind']),
    checkedAt: _date(row['checked_at']),
  );
}

/// "Fale com o seu mediador" (D6, `get_request_contacts`).
class RequestContacts {
  const RequestContacts({
    required this.officeName,
    this.mediatorName,
    this.mediatorEmail,
    this.mediatorPhone,
  });

  final String officeName;
  final String? mediatorName;
  final String? mediatorEmail;

  /// Opcional: enquanto o mediador não o tiver, só o email (D6 B).
  final String? mediatorPhone;

  factory RequestContacts.fromRow(Map<String, dynamic> row) => RequestContacts(
    officeName: _text(row['office_name']) ?? '',
    mediatorName: _text(row['mediator_name']),
    mediatorEmail: _text(row['mediator_email']),
    mediatorPhone: _text(row['mediator_phone']),
  );
}

/// `record_upload_check.p_outcome`.
enum UploadCheckOutcome {
  aviso('aviso'),
  bloqueio('bloqueio'),
  confirmacao('confirmacao');

  const UploadCheckOutcome(this.code);
  final String code;
}

/// `record_upload_check.p_choice`.
enum UploadCheckChoice {
  carregarOutra('carregar_outra'),
  manter('manter'),
  falarMediador('falar_mediador'),
  reverDocumentos('rever_documentos'),
  enviarAssim('enviar_assim');

  const UploadCheckChoice(this.code);
  final String code;
}

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;
