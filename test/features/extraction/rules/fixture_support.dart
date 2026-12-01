// Carregamento dos fixtures sintéticos de test/fixtures/004 (nunca dados reais).

import 'dart:convert';
import 'dart:io';

import 'package:promediacao/features/extraction/rules/rules.dart';

class Fixture {
  Fixture(this.meta);
  final Map<String, dynamic> meta;

  String get file => meta['file'] as String;
  String get kind => meta['kind'] as String;
  String? get type => meta['type'] as String?;
  String? get insurer => meta['insurer'] as String?;
  Map<String, String> get expected => Map<String, String>.from(
    (meta['expected'] ?? <String, dynamic>{}) as Map,
  );
  bool get exact => meta['exact'] == true;

  DocText get doc => DocText.fromPlainText(
    File('test/fixtures/004/$file').readAsStringSync(),
    source: meta['source'] == 'ocr' ? TextSource.ocr : TextSource.pdfText,
  );

  DateTime? get now =>
      meta['now'] == null ? null : DateTime.parse(meta['now'] as String);
}

List<Fixture> loadFixtures() {
  final raw =
      jsonDecode(File('test/fixtures/004/manifest.json').readAsStringSync())
          as List<dynamic>;
  return [for (final m in raw) Fixture(Map<String, dynamic>.from(m as Map))];
}

Fixture fixture(String file) =>
    loadFixtures().firstWhere((f) => f.file == file);

/// Data fixa dos testes (determinística).
final testNow = DateTime(2026, 12, 1);

ReadingResult readFixture(Fixture f, {List<InsurerRule> rules = const []}) =>
    readDocument(
      f.doc,
      insuranceTypeCode: f.type,
      rules: rules,
      birthDate: f.meta['birth'] as String?,
      now: f.now ?? testNow,
    );
