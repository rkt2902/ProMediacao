/// Auxiliares de leitura das linhas das RPC (004a).
library;

DateTime? parseDate(Object? v) => v == null ? null : DateTime.tryParse('$v');

int? parseInt(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? parseDouble(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

String? parseText(Object? v) => v is String && v.trim().isNotEmpty ? v : null;

List<Map<String, dynamic>> parseList(Object? v) => [
  if (v is List)
    for (final e in v)
      if (e is Map) Map<String, dynamic>.from(e),
];
