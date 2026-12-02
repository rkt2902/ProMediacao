/// Telefone em grupos de 3 para ler ("912 345 678", "+351 912 345 678"),
/// sem mudar o que se guarda. Formatos que não reconhece ficam como vieram.
String formatPhone(String raw) {
  final t = raw.replaceAll(RegExp(r'\s'), '');
  final m = RegExp(r'^(\+\d{1,3})?(\d{9})$').firstMatch(t);
  if (m == null) return raw;
  final n = m.group(2)!;
  final local = '${n.substring(0, 3)} ${n.substring(3, 6)} ${n.substring(6)}';
  final cc = m.group(1);
  return cc == null ? local : '$cc $local';
}
