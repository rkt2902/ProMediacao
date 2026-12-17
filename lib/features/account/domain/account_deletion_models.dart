/// Modelos do apagamento da conta (007a), lidos das RPC e da função
/// `account-deletion` (contrato no topo da migração
/// `20261207120000_007a_account_deletion.sql`). As datas e a idade da sessão
/// vêm sempre do servidor: a app nunca as calcula.
library;

/// Estado do email do pedido (`email_status`).
enum DeletionEmailStatus {
  sending('a_enviar'),
  retrying('a_tentar'),
  sent('enviado'),

  /// As 3 tentativas falharam: aviso "Não conseguimos enviar o email…".
  failed('falhou');

  const DeletionEmailStatus(this.code);

  final String code;

  static DeletionEmailStatus parse(Object? v) {
    for (final s in values) {
      if (s.code == v) return s;
    }
    return sending;
  }
}

/// `get_account_deletion_preview()`: a página "Apagar a conta".
class DeletionPreview {
  const DeletionPreview({
    required this.email,
    required this.officesWithAccess,
    required this.files,
    required this.requests,
    required this.openPublicRequests,
    required this.publicRequests,
    required this.hasPassword,
    required this.sessionRecent,
    required this.consequencesVersion,
    required this.graceDays,
    required this.scheduledForIfNow,
    this.insurances = 0,
    this.sessionAuthAt,
    this.sessionRecentUntil,
    this.alreadyPending = false,
  });

  factory DeletionPreview.fromRow(Map<String, dynamic> r) => DeletionPreview(
    email: '${r['email'] ?? ''}',
    officesWithAccess: _int(r['offices_with_access']),
    files: _int(r['files']),
    requests: _int(r['requests']),
    openPublicRequests: _int(r['open_public_requests']),
    publicRequests: _int(r['public_requests']),
    hasPassword: r['has_password'] == true,
    sessionRecent: r['session_recent'] == true,
    sessionAuthAt: _date(r['session_auth_at']),
    sessionRecentUntil: _date(r['session_recent_until']),
    consequencesVersion: '${r['consequences_version'] ?? ''}',
    graceDays: _int(r['grace_days']),
    scheduledForIfNow: _date(r['scheduled_for_if_now']),
    alreadyPending: r['already_pending'] == true,
    insurances: _int(r['insurances']),
  );

  final String email;
  final int officesWithAccess;
  final int files;
  final int requests;

  /// Pedidos públicos abertos ("Quem deixa de ver").
  final int openPublicRequests;

  /// Todos os pedidos públicos ("O que é apagado").
  final int publicRequests;

  /// 008: seguros registados ("O que é apagado"); 0 antes da migração.
  final int insurances;

  /// `false`: "Nome, email e o registo de entrada."
  final bool hasPassword;

  /// `true`: passo 2 (escrever APAGAR).
  final bool sessionRecent;
  final DateTime? sessionAuthAt;
  final DateTime? sessionRecentUntil;

  /// Vai igual no pedido.
  final String consequencesVersion;
  final int graceDays;

  /// "A {data}" se pedir agora.
  final DateTime? scheduledForIfNow;

  /// Já há um pedido: ir para a carência.
  final bool alreadyPending;

  /// "Não há nada guardado além da conta."
  bool get nothingStored =>
      files == 0 && requests == 0 && publicRequests == 0 && insurances == 0;
}

enum DeletionRequestOutcome {
  /// Pedido novo (ou a mesma chave repetida): "Apagamento pedido."
  requested,

  /// Já havia um pedido: "O apagamento já tinha sido pedido."
  alreadyPending;

  static DeletionRequestOutcome parse(Object? v) =>
      v == 'already_pending' ? alreadyPending : requested;
}

/// `request_account_deletion(...)`.
class DeletionRequestResult {
  const DeletionRequestResult({
    required this.deletionId,
    required this.outcome,
    required this.scheduledFor,
    this.requestedAt,
    this.replayed = false,
    this.emailStatus = DeletionEmailStatus.sending,
  });

  factory DeletionRequestResult.fromRow(Map<String, dynamic> r) =>
      DeletionRequestResult(
        deletionId: '${r['deletion_id'] ?? ''}',
        outcome: DeletionRequestOutcome.parse(r['outcome']),
        requestedAt: _date(r['requested_at']),
        scheduledFor: _date(r['scheduled_for']),
        replayed: r['replayed'] == true,
        emailStatus: DeletionEmailStatus.parse(r['email_status']),
      );

  final String deletionId;
  final DeletionRequestOutcome outcome;
  final DateTime? requestedAt;
  final DateTime? scheduledFor;
  final bool replayed;
  final DeletionEmailStatus emailStatus;
}

/// `get_my_account_deletion()`: o pedido em carência. As contagens são as
/// do momento do pedido.
class AccountDeletion {
  const AccountDeletion({
    required this.deletionId,
    required this.email,
    required this.requestedAt,
    required this.scheduledFor,
    this.emailStatus = DeletionEmailStatus.sending,
    this.officesWithdrawn = 0,
    this.publicRequestsCancelled = 0,
    this.files = 0,
    this.requests = 0,
  });

  /// Nulo se a linha não tem as datas (nunca mostrar datas inventadas).
  static AccountDeletion? fromRow(Map<String, dynamic> r) {
    final requestedAt = _date(r['requested_at']);
    final scheduledFor = _date(r['scheduled_for']);
    if (requestedAt == null || scheduledFor == null) return null;
    return AccountDeletion(
      deletionId: '${r['deletion_id'] ?? ''}',
      email: '${r['email'] ?? ''}',
      requestedAt: requestedAt,
      scheduledFor: scheduledFor,
      emailStatus: DeletionEmailStatus.parse(r['email_status']),
      officesWithdrawn: _int(r['offices_withdrawn']),
      publicRequestsCancelled: _int(r['public_requests_cancelled']),
      files: _int(r['files']),
      requests: _int(r['requests']),
    );
  }

  final String deletionId;
  final String email;
  final DateTime requestedAt;
  final DateTime scheduledFor;
  final DeletionEmailStatus emailStatus;
  final int officesWithdrawn;
  final int publicRequestsCancelled;
  final int files;
  final int requests;
}

/// `cancel_account_deletion()`.
class DeletionCancelResult {
  const DeletionCancelResult({
    required this.deletionId,
    this.cancelledAt,
    this.replayed = false,
  });

  factory DeletionCancelResult.fromRow(Map<String, dynamic> r) =>
      DeletionCancelResult(
        deletionId: '${r['deletion_id'] ?? ''}',
        cancelledAt: _date(r['cancelled_at']),
        replayed: r['replayed'] == true,
      );

  final String deletionId;
  final DateTime? cancelledAt;
  final bool replayed;
}

/// Link de confirmação enviado (`{ action: 'reauth' }`).
class ReauthReceipt {
  const ReauthReceipt({this.nextAllowedAt});

  /// Quando se pode pedir outro (o servidor diz; 60 s).
  final DateTime? nextAllowedAt;
}

enum LinkCancelOutcome { cancelled, invalid }

/// `{ action: 'cancel_by_link', token }`.
class LinkCancelResult {
  const LinkCancelResult(this.outcome, {this.email});

  final LinkCancelOutcome outcome;
  final String? email;
}

enum AccountDeletionFailureKind {
  /// Sem ligação ou servidor inalcançável.
  network,
  notAuthorized,

  /// Chave nula ou já usada num pedido antigo: gerar uma chave nova.
  invalidInput,

  /// A palavra não é APAGAR (erro no campo).
  invalidConfirmation,

  /// A versão do texto mudou: ler a página de novo.
  consequencesOutdated,

  /// A sessão não foi confirmada nos últimos 10 min: passo 1.
  reauthRequired,

  /// Não há pedido para cancelar.
  notFound,

  /// Limite de 60 s do link (`retryAfterSeconds`).
  tooSoon,

  /// Já há um pedido (409 da função).
  alreadyPending,

  /// O link não saiu (502/503 da função).
  sendFailed,

  /// 403 `account_deletion_pending`: a conta está em apagamento.
  deletionPending,
  unknown,
}

/// Falha já classificada: a UI só vê o tipo, nunca texto técnico.
class AccountDeletionFailure implements Exception {
  const AccountDeletionFailure(this.kind, {this.retryAfterSeconds});

  final AccountDeletionFailureKind kind;
  final int? retryAfterSeconds;

  @override
  String toString() => 'AccountDeletionFailure($kind)';
}

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');
