// shared_preferences vem como dependência transitiva do supabase_flutter.
import 'package:shared_preferences/shared_preferences.dart';

/// Guarda neste navegador só a data prevista do apagamento da conta em
/// carência (03-design da 007a, ecrã 5, e "Notas para o plano"): nenhum dado
/// pessoal. Serve para mostrar "Conta apagada" quando a sessão cai depois
/// dessa data. Qualquer falha de leitura ou escrita é ignorada (sem ela, a
/// sessão caída leva ao Entrar normal).
abstract interface class DeletionMarkerStore {
  Future<DateTime?> read();
  Future<void> write(DateTime scheduledFor);
  Future<void> clear();
}

class SharedPrefsDeletionMarkerStore implements DeletionMarkerStore {
  static const _key = 'account_deletion_scheduled_for';

  @override
  Future<DateTime?> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(_key);
      return v == null ? null : DateTime.tryParse(v);
    } on Object {
      return null;
    }
  }

  @override
  Future<void> write(DateTime scheduledFor) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, scheduledFor.toUtc().toIso8601String());
    } on Object {
      // ignorado de propósito
    }
  }

  @override
  Future<void> clear() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } on Object {
      // ignorado de propósito
    }
  }
}

class MemoryDeletionMarkerStore implements DeletionMarkerStore {
  MemoryDeletionMarkerStore([this.value]);

  DateTime? value;

  @override
  Future<DateTime?> read() async => value;

  @override
  Future<void> write(DateTime scheduledFor) async => value = scheduledFor;

  @override
  Future<void> clear() async => value = null;
}
