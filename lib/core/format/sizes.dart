/// Tamanhos de ficheiro à portuguesa: "820 KB", "1,8 MB" (vírgula decimal).
abstract final class AppSizes {
  static String bytes(int n) {
    if (n < 1024) return '$n B';
    if (n < 1024 * 1024) return '${(n / 1024).round()} KB';
    final mb = n / (1024 * 1024);
    final text = mb >= 100 ? mb.round().toString() : mb.toStringAsFixed(1);
    return '${text.replaceAll('.', ',')} MB';
  }
}
