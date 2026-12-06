import 'request_models.dart';

// Modelos da 005a (o cliente pede um seguro). Contrato no cabeçalho de
// `supabase/migrations/20261203120000_005a_client_requests.sql`.
//
// "Envio" (batch) aqui é sempre o ENVIO DO CLIENTE
// (`client_request_batches.id`), que só o cliente vê; nunca o
// `requests.batch_id` do lado do mediador.

// ---------------------------------------------------------------------------
// Novo pedido: escritórios escolhíveis
// ---------------------------------------------------------------------------

/// Estado da concessão do cliente com um escritório
/// (`client_request_offices().access`).
enum OfficeAccess {
  /// `ativa`: escolhível.
  active,

  /// `pendente`: o escritório pediu acesso e o cliente ainda não respondeu
  /// ("Responder ao pedido de acesso", consentimento da 001).
  pending,

  /// `retirada`: o cliente retirou o acesso ("Dar acesso de novo").
  withdrawn;

  static OfficeAccess? parse(Object? value) => switch (value) {
    'ativa' => active,
    'pendente' => pending,
    'retirada' => withdrawn,
    _ => null,
  };
}

/// Porque é que um escritório não é escolhível
/// (`client_request_offices().unavailable_reason`).
enum OfficeUnavailableReason {
  withdrawn,
  pending,

  /// Reservado (005b): o escritório bloqueou o cliente. Copy: "Este
  /// escritório não está a aceitar novos pedidos seus neste momento."
  notAccepting;

  static OfficeUnavailableReason? parse(Object? value) => switch (value) {
    'retirada' => withdrawn,
    'pendente' => pending,
    'not_accepting' => notAccepting,
    _ => null,
  };
}

/// Um escritório do cliente no "Novo pedido" (`client_request_offices()`).
/// Recusados (nunca deu acesso) não chegam aqui.
class RequestableOffice {
  const RequestableOffice({
    required this.officeId,
    required this.officeName,
    required this.access,
    required this.selectable,
    required this.grantId,
    this.unavailableReason,
    this.accessSince,
    this.requestedAt,
    this.withdrawnAt,
    this.openTypeCodes = const [],
    this.previousTypeNames = const [],
  });

  final String officeId;
  final String officeName;
  final OfficeAccess access;

  /// Só `true` com acesso ativo (o servidor decide).
  final bool selectable;
  final OfficeUnavailableReason? unavailableReason;

  /// Ativa/pendente: a concessão aberta (pendente: abre-se com
  /// `AppRoutes.consentFor(grantId)`); retirada: a última retirada.
  final String grantId;

  /// "Com acesso desde {data}" (ativa).
  final DateTime? accessSince;

  /// Pendente: quando o escritório pediu acesso.
  final DateTime? requestedAt;

  /// Retirada: "Retirado a {data}" / "Retirou o acesso a {data}".
  final DateTime? withdrawnAt;

  /// Tipos com pedido em curso (etapa 1 a 3) a este escritório: "Em curso
  /// com {nome}".
  final List<String> openTypeCodes;

  /// Retirada: tipos dos pedidos antigos a este escritório ("Volta a ver o
  /// pedido que já tinha com este escritório: …"). Vazio nos outros.
  final List<String> previousTypeNames;

  factory RequestableOffice.fromRow(Map<String, dynamic> row) {
    final id = row['office_id'];
    final grant = row['grant_id'];
    final access = OfficeAccess.parse(row['access']);
    if (id is! String || grant is! String || access == null) {
      throw const FormatException('Escritório inválido');
    }
    return RequestableOffice(
      officeId: id,
      officeName: _text(row['office_name']) ?? '',
      access: access,
      // Nunca escolhível sem acesso ativo, diga o servidor o que disser.
      selectable: row['selectable'] == true && access == OfficeAccess.active,
      unavailableReason: OfficeUnavailableReason.parse(
        row['unavailable_reason'],
      ),
      grantId: grant,
      accessSince: _date(row['access_since']),
      requestedAt: _date(row['requested_at']),
      withdrawnAt: _date(row['withdrawn_at']),
      openTypeCodes: _strings(row['open_type_codes']),
      previousTypeNames: _strings(row['previous_type_names']),
    );
  }
}

/// Limites e o que já está em uso (`client_request_quota()`). Servem para
/// avisar antes de pedir; o servidor revalida sempre.
class ClientRequestQuota {
  const ClientRequestQuota({
    this.maxOffices = defaultMaxOffices,
    this.maxTypes = defaultMaxTypes,
    this.maxSends24h = 5,
    this.sends24h = 0,
    this.sendsRetryAt,
    this.maxOpen = 10,
    this.openCount = 0,
    this.noteMax = defaultNoteMax,
    this._canSend,
  });

  static const int defaultMaxOffices = 3;
  static const int defaultMaxTypes = 5;
  static const int defaultNoteMax = 500;

  final int maxOffices;
  final int maxTypes;
  final int maxSends24h;
  final int sends24h;

  /// Quando volta a poder pedir (só com o limite diário atingido).
  final DateTime? sendsRetryAt;
  final int maxOpen;

  /// Pedidos em curso de origem cliente (um envio de 2 tipos a 2
  /// escritórios conta 4).
  final int openCount;
  final int noteMax;
  final bool? _canSend;

  bool get dailyLimitReached => sends24h >= maxSends24h;
  bool get openLimitReached => openCount >= maxOpen;

  /// Igual ao `can_send` do servidor.
  bool get canSend => _canSend ?? (!dailyLimitReached && !openLimitReached);

  /// `true` se um envio de [requestCount] pedidos passa o limite de pedidos
  /// em curso (o servidor recusa com `open_limit`).
  bool exceedsOpen(int requestCount) => openCount + requestCount > maxOpen;

  /// Depois de uma recusa `daily_limit` do servidor (antes de reler).
  ClientRequestQuota withDailyLimit(DateTime? retryAt) => ClientRequestQuota(
    maxOffices: maxOffices,
    maxTypes: maxTypes,
    maxSends24h: maxSends24h,
    sends24h: sends24h > maxSends24h ? sends24h : maxSends24h,
    sendsRetryAt: retryAt ?? sendsRetryAt,
    maxOpen: maxOpen,
    openCount: openCount,
    noteMax: noteMax,
    canSend: false,
  );

  factory ClientRequestQuota.fromRow(Map<String, dynamic> row) {
    const d = ClientRequestQuota();
    final can = row['can_send'];
    return ClientRequestQuota(
      maxOffices: _int(row['max_offices']) ?? d.maxOffices,
      maxTypes: _int(row['max_types']) ?? d.maxTypes,
      maxSends24h: _int(row['max_sends_24h']) ?? d.maxSends24h,
      sends24h: _int(row['sends_24h']) ?? 0,
      sendsRetryAt: _date(row['sends_retry_at']),
      maxOpen: _int(row['max_open']) ?? d.maxOpen,
      openCount: _int(row['open_count']) ?? 0,
      noteMax: _int(row['note_max']) ?? d.noteMax,
      canSend: can is bool ? can : null,
    );
  }
}

// ---------------------------------------------------------------------------
// Pedir (`create_client_requests`)
// ---------------------------------------------------------------------------

/// Um pedido criado (1 por tipo e escritório), confirmado pelo servidor.
class ClientCreatedRequest {
  const ClientCreatedRequest({
    required this.batchId,
    required this.requestId,
    required this.officeId,
    required this.officeName,
    required this.typeCode,
    required this.typeName,
    required this.createdAt,
  });

  /// O envio do cliente (para o ecrã por pedido).
  final String batchId;
  final String requestId;
  final String officeId;
  final String officeName;
  final String typeCode;
  final String typeName;
  final DateTime createdAt;

  factory ClientCreatedRequest.fromRow(Map<String, dynamic> row) {
    final batch = row['batch_id'];
    final id = row['request_id'];
    final office = row['office_id'];
    final code = row['type_code'];
    final at = _date(row['created_at']);
    if (batch is! String ||
        id is! String ||
        office is! String ||
        code is! String ||
        at == null) {
      throw const FormatException('Pedido criado inválido');
    }
    return ClientCreatedRequest(
      batchId: batch,
      requestId: id,
      officeId: office,
      officeName: _text(row['office_name']) ?? '',
      typeCode: code,
      typeName: _text(row['type_name']) ?? code,
      createdAt: at,
    );
  }
}

/// Que limite recusou o pedido (`outcome`).
enum ClientRequestLimit {
  /// `daily_limit`: 5 envios por 24 h. Ver [ClientRequestsLimited.retryAt].
  daily,

  /// `open_limit`: 10 pedidos em curso.
  open,
}

/// Resultado de `create_client_requests`. Só [ClientRequestsCreated] é
/// "Pedido feito".
sealed class CreateClientRequestsOutcome {
  const CreateClientRequestsOutcome();
}

/// `outcome = 'created'`: os pedidos existem (ordem: escritório por nome,
/// tipo pela ordem do catálogo).
class ClientRequestsCreated extends CreateClientRequestsOutcome {
  const ClientRequestsCreated(this.requests, {this.replayed = false});

  final List<ClientCreatedRequest> requests;

  /// Repetição com a mesma chave: são as linhas do envio já feito (nada
  /// novo foi criado nem notificado).
  final bool replayed;

  String get batchId => requests.first.batchId;
}

/// Recusa por limite (não é erro; nada foi criado). Copy: "Atingiu o limite
/// de pedidos por hoje."
class ClientRequestsLimited extends CreateClientRequestsOutcome {
  const ClientRequestsLimited(this.limit, {this.retryAt});

  final ClientRequestLimit limit;

  /// `daily`: quando volta a poder pedir; `open`: nulo.
  final DateTime? retryAt;
}

// ---------------------------------------------------------------------------
// Ecrã por pedido (`get_client_request_batch`)
// ---------------------------------------------------------------------------

/// Estado de um pedido no ecrã por pedido.
enum ClientRequestStatus {
  /// Etapa 1: "Por responder".
  awaitingAnswer,

  /// Etapa 2: "Documentos enviados".
  documentsSent,

  /// Etapa 3: "Em análise".
  inReview,

  /// Etapa 4: "Enviado às seguradoras".
  sentToInsurers,

  /// A concessão já não está ativa: "Acesso retirado", sem estado (4.3).
  noAccess,

  /// Reservado (005b): "Este escritório não pode aceitar este pedido".
  declined;

  static ClientRequestStatus? parse(Object? value) => switch (value) {
    'por_responder' => awaitingAnswer,
    'documentos_enviados' => documentsSent,
    'em_analise' => inReview,
    'enviado_seguradoras' => sentToInsurers,
    'sem_acesso' => noAccess,
    'recusado' => declined,
    _ => null,
  };

  static ClientRequestStatus fromStage(RequestStage stage) => switch (stage) {
    RequestStage.created => awaitingAnswer,
    RequestStage.documentsSent => documentsSent,
    RequestStage.inReview => inReview,
    RequestStage.sentToInsurers => sentToInsurers,
  };
}

/// Uma linha do envio: um pedido a um escritório.
class ClientRequestBatchRow {
  const ClientRequestBatchRow({
    required this.batchId,
    required this.batchCreatedAt,
    required this.requestId,
    required this.officeId,
    required this.officeName,
    required this.typeCode,
    required this.typeName,
    required this.typeSort,
    required this.stage,
    required this.status,
    required this.accessWithdrawn,
    this.note,
    this.accessWithdrawnAt,
    this.documentsSentAt,
    this.itemCount = 0,
    this.requiredCount = 0,
    this.answeredCount = 0,
    this.reopenedCount = 0,
    this.fromOffer = false,
  });

  final String batchId;
  final DateTime batchCreatedAt;

  /// 006b: o pedido nasceu da escolha de uma oferta (`added_via =
  /// 'oferta'`): secção "Pedido público" no ecrã de resposta.
  final bool fromOffer;

  /// "A sua nota" (igual em todas as linhas do envio).
  final String? note;
  final String requestId;
  final String officeId;
  final String officeName;
  final String typeCode;
  final String typeName;
  final int typeSort;
  final RequestStage stage;
  final ClientRequestStatus status;
  final bool accessWithdrawn;
  final DateTime? accessWithdrawnAt;

  /// "Enviado a {data}".
  final DateTime? documentsSentAt;
  final int itemCount;
  final int requiredCount;

  /// "2 de 4 itens respondidos" (progresso da 003).
  final int answeredCount;

  /// Itens pedidos de novo (004a).
  final int reopenedCount;

  /// Sem acesso: a app não mostra o estado (4.3).
  bool get showsStatus =>
      !accessWithdrawn && status != ClientRequestStatus.noAccess;

  factory ClientRequestBatchRow.fromRow(Map<String, dynamic> row) {
    final batch = row['batch_id'];
    final at = _date(row['batch_created_at']);
    final id = row['request_id'];
    final office = row['office_id'];
    final code = row['type_code'];
    final stage = RequestStage.parse(row['stage']);
    if (batch is! String ||
        at == null ||
        id is! String ||
        office is! String ||
        code is! String ||
        stage == null) {
      throw const FormatException('Linha do envio inválida');
    }
    final withdrawn = row['access_withdrawn'] == true;
    final status = withdrawn
        ? ClientRequestStatus.noAccess
        : ClientRequestStatus.parse(row['status']) ??
              ClientRequestStatus.fromStage(stage);
    return ClientRequestBatchRow(
      batchId: batch,
      batchCreatedAt: at,
      note: _text(row['note']),
      requestId: id,
      officeId: office,
      officeName: _text(row['office_name']) ?? '',
      typeCode: code,
      typeName: _text(row['type_name']) ?? code,
      typeSort: _int(row['type_sort']) ?? 0,
      stage: stage,
      status: status,
      accessWithdrawn: withdrawn || status == ClientRequestStatus.noAccess,
      accessWithdrawnAt: _date(row['access_withdrawn_at']),
      documentsSentAt: _date(row['documents_sent_at']),
      fromOffer: row['added_via'] == 'oferta',
      itemCount: _int(row['item_count']) ?? 0,
      requiredCount: _int(row['required_count']) ?? 0,
      answeredCount: _int(row['answered_count']) ?? 0,
      reopenedCount: _int(row['reopened_count']) ?? 0,
    );
  }
}

// ---------------------------------------------------------------------------
// "Os meus pedidos" agrupados (`get_my_request_batches`)
// ---------------------------------------------------------------------------

/// Ligação de um pedido ao envio do cliente.
class MyRequestBatchLink {
  const MyRequestBatchLink({
    required this.requestId,
    required this.batchId,
    required this.batchCreatedAt,
    required this.typeCode,
    required this.groupOfficeCount,
    required this.batchTypeCount,
  });

  final String requestId;
  final String batchId;
  final DateTime batchCreatedAt;
  final String typeCode;

  /// Escritórios do envio com este tipo (2+ = uma linha agrupada).
  final int groupOfficeCount;

  /// Tipos diferentes no envio.
  final int batchTypeCount;

  /// Chave do grupo (envio e tipo).
  String get groupKey => groupKeyOf(batchId, typeCode);

  static String groupKeyOf(String batchId, String typeCode) =>
      '$batchId|$typeCode';

  factory MyRequestBatchLink.fromRow(Map<String, dynamic> row) {
    final id = row['request_id'];
    final batch = row['batch_id'];
    final code = row['type_code'];
    final at = _date(row['batch_created_at']);
    if (id is! String || batch is! String || code is! String || at == null) {
      throw const FormatException('Ligação ao envio inválida');
    }
    return MyRequestBatchLink(
      requestId: id,
      batchId: batch,
      batchCreatedAt: at,
      typeCode: code,
      groupOfficeCount: _int(row['group_office_count']) ?? 1,
      batchTypeCount: _int(row['batch_type_count']) ?? 1,
    );
  }
}

/// Um escritório de uma linha agrupada de "Os meus pedidos".
class ClientRequestGroupMember {
  const ClientRequestGroupMember({
    required this.requestId,
    required this.officeId,
    required this.officeName,
    required this.stage,
    required this.accessWithdrawn,
    this.accessWithdrawnAt,
  });

  final String requestId;
  final String officeId;
  final String officeName;
  final RequestStage stage;
  final bool accessWithdrawn;
  final DateTime? accessWithdrawnAt;

  /// Conta para "Por responder em n escritórios".
  bool get awaitingAnswer => !accessWithdrawn && stage == RequestStage.created;

  factory ClientRequestGroupMember.fromMyRequest(MyRequest r) =>
      ClientRequestGroupMember(
        requestId: r.id,
        officeId: r.officeId,
        officeName: r.officeName,
        stage: r.stage,
        accessWithdrawn: r.accessWithdrawn,
        accessWithdrawnAt: r.accessWithdrawnAt,
      );

  factory ClientRequestGroupMember.fromBatchRow(ClientRequestBatchRow r) =>
      ClientRequestGroupMember(
        requestId: r.requestId,
        officeId: r.officeId,
        officeName: r.officeName,
        stage: r.stage,
        accessWithdrawn: r.accessWithdrawn,
        accessWithdrawnAt: r.accessWithdrawnAt,
      );
}

/// Linha agrupada (spec 5.4): um envio e um tipo a 2 ou mais escritórios.
/// Abre o ecrã por pedido (`AppRoutes.clientRequestGroup`).
class MyRequestGroup {
  const MyRequestGroup({
    required this.batchId,
    required this.typeCode,
    required this.typeName,
    required this.createdAt,
    required this.officeCount,
    required this.members,
  });

  final String batchId;
  final String typeCode;
  final String typeName;

  /// "Pedido a {data}" (data do envio).
  final DateTime createdAt;

  /// "A 2 escritórios" (do servidor; vale mesmo se faltar ler algum).
  final int officeCount;

  /// Por nome do escritório. Pode ter menos do que [officeCount] se não foi
  /// possível completar o grupo.
  final List<ClientRequestGroupMember> members;

  List<String> get officeNames => [for (final m in members) m.officeName];

  /// "Por responder em {n} de {officeCount} escritórios".
  int get awaitingCount => members.where((m) => m.awaitingAnswer).length;

  /// Todos os escritórios com o acesso retirado (vai para "Com o acesso
  /// retirado").
  bool get allWithdrawn =>
      members.isNotEmpty && members.every((m) => m.accessWithdrawn);

  /// Algum escritório ainda em curso (etapa 1 a 3) e com acesso.
  bool get isOpen => members.any((m) => !m.accessWithdrawn && m.stage.isOpen);
}

// ---------------------------------------------------------------------------
// Falhas
// ---------------------------------------------------------------------------

enum ClientRequestFailureKind {
  network,

  /// `not_authorized`: quem chama não é cliente (ou sem sessão).
  notAuthorized,

  /// `email_not_confirmed` (6.4): nada sai sem email confirmado.
  emailNotConfirmed,

  /// `invalid_input`: [ClientRequestFailure.detail] = `offices`, `types`,
  /// `idempotency_key` ou o `type_code` desconhecido/inativo.
  invalidInput,

  /// `note_too_long`: nota com mais de [ClientRequestFailure.detail]
  /// caracteres.
  noteTooLong,

  /// `office_not_available`: um dos escritórios já não tem concessão ativa.
  /// [ClientRequestFailure.officeId] = o escritório. Copy: "Este escritório
  /// já não tem acesso aos seus dados." Nada foi criado.
  officeNotAvailable,

  /// Reservado (005b) `office_not_accepting`. Copy: "Este escritório não
  /// está a aceitar novos pedidos seus neste momento."
  officeNotAccepting,

  /// `idempotency_key_reused`: a mesma chave com outro conteúdo.
  idempotencyKeyReused,

  /// Qualquer outra falha. Nunca mostrar texto técnico.
  unknown,
}

/// Falha já classificada (nunca a `message` do servidor).
class ClientRequestFailure implements Exception {
  const ClientRequestFailure(this.kind, {this.detail});

  final ClientRequestFailureKind kind;

  /// `details` do servidor (contexto, nunca para mostrar tal como vem).
  final String? detail;

  /// Escritório em [ClientRequestFailureKind.officeNotAvailable] e
  /// [ClientRequestFailureKind.officeNotAccepting].
  String? get officeId =>
      kind == ClientRequestFailureKind.officeNotAvailable ||
          kind == ClientRequestFailureKind.officeNotAccepting
      ? detail
      : null;

  @override
  String toString() => 'ClientRequestFailure($kind, $detail)';
}

// ---------------------------------------------------------------------------

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

List<String> _strings(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is String && e.isNotEmpty) e,
];
