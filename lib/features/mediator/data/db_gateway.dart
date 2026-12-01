import 'package:supabase_flutter/supabase_flutter.dart';

/// O que os repositórios da 004a pedem ao Supabase: RPC e leituras diretas
/// (com RLS). Os testes trocam-no por um fake que regista as chamadas e
/// lança os erros do contrato.
abstract interface class DbGateway {
  /// `auth.uid()` da sessão (só para ler o próprio perfil).
  String? get userId;

  Future<Object?> rpc(String fn, [Map<String, dynamic>? params]);

  /// `select [columns] from [table] where [eq]` ordenado por [orderBy].
  Future<List<Map<String, dynamic>>> select(
    String table,
    String columns, {
    required Map<String, Object> eq,
    String? orderBy,
    bool ascending = true,
  });
}

class SupabaseDbGateway implements DbGateway {
  SupabaseDbGateway(this._client);

  final SupabaseClient _client;

  @override
  String? get userId => _client.auth.currentUser?.id;

  @override
  Future<Object?> rpc(String fn, [Map<String, dynamic>? params]) =>
      _client.rpc<dynamic>(fn, params: params);

  @override
  Future<List<Map<String, dynamic>>> select(
    String table,
    String columns, {
    required Map<String, Object> eq,
    String? orderBy,
    bool ascending = true,
  }) async {
    PostgrestFilterBuilder<List<Map<String, dynamic>>> q = _client
        .from(table)
        .select(columns);
    for (final e in eq.entries) {
      q = q.eq(e.key, e.value);
    }
    final rows = orderBy == null
        ? await q
        : await q.order(orderBy, ascending: ascending);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }
}
