import 'file_url_opener.dart';

/// Fora da web ainda não há como abrir a URL (falta `url_launcher` no
/// `pubspec.yaml`, que só a tarefa 2 pode mexer): não faz nada.
FileUrlOpener platformFileUrlOpener() => const _NoopOpener();

class _NoopOpener implements FileUrlOpener {
  const _NoopOpener();

  @override
  FileUrlTarget prepare({required bool download}) => const _NoopTarget();
}

class _NoopTarget implements FileUrlTarget {
  const _NoopTarget();

  @override
  void go(Uri url) {}

  @override
  void cancel() {}
}
