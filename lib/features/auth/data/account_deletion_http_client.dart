import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Código estável que a API de dados devolve (HTTP 403) a qualquer pedido de
/// uma conta em apagamento, exceto às RPC da carência (contrato da migração
/// `20261207120000_007a_account_deletion.sql`, item 5).
const accountDeletionPendingCode = 'account_deletion_pending';

/// A conta já foi apagada e o token ainda não expirou: recusa tudo
/// (contrato da migração `20261207160000_007a2_deleted_account_guard.sql`).
const accountDeletedCode = 'account_deleted';

/// A sessão deste token foi terminada noutro sítio (conta em carência ou
/// cancelamento posterior ao token): recusa tudo (mesma migração).
const sessionNotFoundCode = 'session_not_found';

/// Recusas da API de dados que mudam o estado da sessão, pela prioridade do
/// servidor: [accountDeleted] > [sessionNotFound] > [deletionPending].
enum AccountGuard {
  /// `account_deletion_pending`: conta em carência, sessão viva.
  deletionPending,

  /// `session_not_found`: terminar a sessão local e ir para Entrar.
  sessionNotFound,

  /// `account_deleted`: terminar a sessão local e mostrar "Conta apagada".
  accountDeleted;

  static AccountGuard? parse(Object? code) => switch (code) {
    accountDeletionPendingCode => deletionPending,
    sessionNotFoundCode => sessionNotFound,
    accountDeletedCode => accountDeleted,
    _ => null,
  };
}

/// A recusa de [e] (ou `null` se não for uma destas três).
///
/// O código vem em `code`, mas o postgrest 2.9.1 perde-o num erro de
/// `.maybeSingle()`: refaz a exceção com `code` = estado HTTP e o corpo cru
/// (`{"code":"account_deleted",...}`) em `message` (BUG-6 da 007a). Por isso
/// também se lê o corpo JSON que venha em `message` ou `details`.
AccountGuard? accountGuardOf(Object e) => e is PostgrestException
    ? AccountGuard.parse(e.code) ??
          AccountGuard.parse(e.message) ??
          _guardFromJsonText(e.message) ??
          _guardFromJsonText(e.details)
    : null;

/// O código de um corpo JSON em texto (ou `null` se não for um objeto JSON).
AccountGuard? _guardFromJsonText(Object? text) {
  if (text is! String || !text.trimLeft().startsWith('{')) return null;
  try {
    return _guardFromJson(jsonDecode(text));
  } on FormatException {
    return null;
  }
}

/// O código de um corpo do PostgREST já descodificado (só um objeto conta).
AccountGuard? _guardFromJson(Object? body) => body is Map
    ? AccountGuard.parse(body['code']) ?? AccountGuard.parse(body['message'])
    : null;

/// `true` se [e] é a recusa de uma conta em apagamento.
bool isAccountDeletionPending(Object e) =>
    accountGuardOf(e) == AccountGuard.deletionPending;

/// Aviso "o servidor recusou esta conta" ([AccountGuard]), vindo de qualquer
/// pedido da app. A sessão escuta-o: carência, "Conta apagada" ou Entrar.
class AccountDeletionSignal {
  AccountDeletionSignal();

  /// O mesmo para o cliente HTTP do Supabase (criado em `main.dart`) e para
  /// os serviços da app.
  static final AccountDeletionSignal shared = AccountDeletionSignal();

  final _events = StreamController<AccountGuard>.broadcast(sync: true);

  Stream<AccountGuard> get events => _events.stream;

  void notify(AccountGuard guard) => _events.add(guard);
}

/// Cliente HTTP para o `Supabase.initialize(httpClient: ...)`: deixa passar
/// tudo e, numa resposta 403 da API de dados (`/rest/v1/`, tabelas e RPC)
/// com um dos códigos de [AccountGuard], avisa [AccountDeletionSignal]. Só
/// lê o corpo dessas respostas 403 (devolve-o intacto a quem pediu). O Auth
/// (`/auth/v1/`, ex.: o `logout` do signOut) e o Storage nunca avisam, por
/// isso terminar a sessão não volta a disparar o aviso.
class AccountDeletionHttpClient extends http.BaseClient {
  AccountDeletionHttpClient({http.Client? inner, AccountDeletionSignal? signal})
    : _inner = inner ?? http.Client(),
      _signal = signal ?? AccountDeletionSignal.shared;

  final http.Client _inner;
  final AccountDeletionSignal _signal;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final res = await _inner.send(request);
    if (res.statusCode != 403 || !request.url.path.contains('/rest/v1/')) {
      return res;
    }
    final bytes = await res.stream.toBytes();
    final guard = guardFromBody(bytes);
    if (guard != null) _signal.notify(guard);
    return http.StreamedResponse(
      Stream.value(bytes),
      res.statusCode,
      contentLength: bytes.length,
      request: res.request,
      headers: res.headers,
      isRedirect: res.isRedirect,
      persistentConnection: res.persistentConnection,
      reasonPhrase: res.reasonPhrase,
    );
  }

  /// O corpo traz o código (`{"code":"account_deleted",...}`).
  static AccountGuard? guardFromBody(List<int> bytes) {
    try {
      return _guardFromJson(
        jsonDecode(utf8.decode(bytes, allowMalformed: true)),
      );
    } on FormatException {
      return null;
    }
  }

  @override
  void close() => _inner.close();
}
