import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// Código estável que a API de dados devolve (HTTP 403) a qualquer pedido de
/// uma conta em apagamento, exceto às RPC da carência (contrato da migração
/// `20261207120000_007a_account_deletion.sql`, item 5).
const accountDeletionPendingCode = 'account_deletion_pending';

/// `true` se [e] é a recusa de uma conta em apagamento.
bool isAccountDeletionPending(Object e) =>
    e is PostgrestException &&
    (e.code == accountDeletionPendingCode ||
        e.message == accountDeletionPendingCode);

/// Aviso "esta conta está em apagamento", vindo de qualquer pedido da app.
/// A sessão escuta-o e o router leva ao ecrã da carência.
class AccountDeletionSignal {
  AccountDeletionSignal();

  /// O mesmo para o cliente HTTP do Supabase (criado em `main.dart`) e para
  /// os serviços da app.
  static final AccountDeletionSignal shared = AccountDeletionSignal();

  final _events = StreamController<void>.broadcast(sync: true);

  Stream<void> get events => _events.stream;

  void notify() => _events.add(null);
}

/// Cliente HTTP para o `Supabase.initialize(httpClient: ...)`: deixa passar
/// tudo e, numa resposta 403 com `account_deletion_pending` (de qualquer
/// tabela ou RPC), avisa [AccountDeletionSignal]. Só lê o corpo das
/// respostas 403 (devolve-o intacto a quem pediu).
class AccountDeletionHttpClient extends http.BaseClient {
  AccountDeletionHttpClient({http.Client? inner, AccountDeletionSignal? signal})
    : _inner = inner ?? http.Client(),
      _signal = signal ?? AccountDeletionSignal.shared;

  final http.Client _inner;
  final AccountDeletionSignal _signal;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final res = await _inner.send(request);
    if (res.statusCode != 403) return res;
    final bytes = await res.stream.toBytes();
    if (bodyIsDeletionPending(bytes)) _signal.notify();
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

  /// O corpo traz o código (`{"code":"account_deletion_pending",...}`).
  static bool bodyIsDeletionPending(List<int> bytes) {
    try {
      final body = jsonDecode(utf8.decode(bytes, allowMalformed: true));
      return body is Map &&
          (body['code'] == accountDeletionPendingCode ||
              body['message'] == accountDeletionPendingCode);
    } on FormatException {
      return false;
    }
  }

  @override
  void close() => _inner.close();
}
