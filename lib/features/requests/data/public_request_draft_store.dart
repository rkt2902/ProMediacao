// shared_preferences vem como dependência transitiva do supabase_flutter.
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda, neste dispositivo, o rascunho do pedido público de cada pessoa
/// (só códigos das listas fechadas, nunca texto livre), para as respostas
/// não se perderem ao voltar atrás, sem ligação, nem ao recarregar a
/// página (03-design, ecrã 3: "as respostas ficam guardadas neste
/// dispositivo"). Qualquer falha de leitura ou escrita é ignorada: o
/// rascunho continua em memória.
abstract interface class PublicRequestDraftStore {
  Future<String?> read(String userId);
  Future<void> write(String userId, String value);
  Future<void> delete(String userId);
}

class SharedPrefsPublicRequestDraftStore implements PublicRequestDraftStore {
  static String _key(String userId) => 'public_request_draft:$userId';

  @override
  Future<String?> read(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_key(userId));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(String userId, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key(userId), value);
    } on Object {
      // ignorado de propósito
    }
  }

  @override
  Future<void> delete(String userId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key(userId));
    } on Object {
      // ignorado de propósito
    }
  }
}

class MemoryPublicRequestDraftStore implements PublicRequestDraftStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String userId) async => values[userId];

  @override
  Future<void> write(String userId, String value) async =>
      values[userId] = value;

  @override
  Future<void> delete(String userId) async => values.remove(userId);
}
