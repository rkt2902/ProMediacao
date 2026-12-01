import 'package:promediacao/features/mediator/data/db_gateway.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase em memória para os repositórios da 004a: regista cada chamada
/// (nome e parâmetros), devolve [results] e lança [errors] (uma vez).
class FakeDbGateway implements DbGateway {
  @override
  String? userId = 'u-ana';

  final Map<String, Object?> results = {};
  final Map<String, Object> errors = {};
  final List<(String, Map<String, dynamic>?)> calls = [];
  final List<(String, String, Map<String, Object>, String?, bool)> selects =
      [];

  /// Faz a próxima chamada a [fn] falhar com o código do contrato.
  void failWith(String fn, String code, {Object? details}) =>
      errors[fn] = PostgrestException(message: code, details: details);

  Map<String, dynamic>? paramsOf(String fn) =>
      calls.lastWhere((c) => c.$1 == fn).$2;

  @override
  Future<Object?> rpc(String fn, [Map<String, dynamic>? params]) async {
    calls.add((fn, params));
    final e = errors.remove(fn);
    if (e != null) throw e;
    return results[fn];
  }

  @override
  Future<List<Map<String, dynamic>>> select(
    String table,
    String columns, {
    required Map<String, Object> eq,
    String? orderBy,
    bool ascending = true,
  }) async {
    selects.add((table, columns, eq, orderBy, ascending));
    final e = errors.remove(table);
    if (e != null) throw e;
    final v = results[table];
    return [
      if (v is List)
        for (final r in v)
          if (r is Map) Map<String, dynamic>.from(r),
    ];
  }
}
