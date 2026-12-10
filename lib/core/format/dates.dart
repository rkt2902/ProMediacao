/// Datas por extenso curto, em hora local (DESIGN.md, "A voz"):
/// "26 nov 2026" e "26 nov 2026, 14:32". Nunca "há 3 dias".
abstract final class AppDates {
  static const List<String> _months = [
    'jan',
    'fev',
    'mar',
    'abr',
    'mai',
    'jun',
    'jul',
    'ago',
    'set',
    'out',
    'nov',
    'dez',
  ];

  /// Espaço que não quebra: uma data nunca se parte a meio da linha
  /// ("Datas não se partem", DESIGN.md).
  static const _nb = '\u00A0';

  static String date(DateTime d) {
    final l = d.toLocal();
    return '${l.day}$_nb${_months[l.month - 1]}$_nb${l.year}';
  }

  /// "11 nov a 10 dez 2026": o ano só uma vez quando é o mesmo; com anos
  /// diferentes mantém-se nos dois.
  static String range(DateTime since, DateTime until) {
    final s = since.toLocal();
    final u = until.toLocal();
    if (s.year != u.year) return '${date(s)} a ${date(u)}';
    return '${s.day}$_nb${_months[s.month - 1]} a ${date(u)}';
  }

  static String dateTime(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${date(l)},$_nb${two(l.hour)}:${two(l.minute)}';
  }

  /// Como [dateTime], com espaços não separáveis: data e hora partem juntas.
  static String dateTimeUnbroken(DateTime d) =>
      dateTime(d).replaceAll(' ', '\u00A0');

  /// "10:42" (hora local).
  static String time(DateTime d) {
    final l = d.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(l.hour)}:${two(l.minute)}';
  }
}
