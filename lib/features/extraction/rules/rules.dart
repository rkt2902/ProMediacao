// Motor de regras: leitura de um ficheiro a partir do seu texto e caixas.
// Dart puro, sem UI, sem rede, sem Supabase. Ver README.md.

import 'doc_type.dart';
import 'insurer_rules.dart';
import 'parsers/carta_parser.dart';
import 'parsers/cc_parser.dart';
import 'parsers/cp_parser.dart';
import 'parsers/dua_parser.dart';
import 'parsers/simple_parsers.dart';
import 'reading_result.dart';
import 'text_model.dart';

export 'cc_sides.dart';
export 'coverages.dart';
export 'cross_check.dart';
export 'doc_type.dart';
export 'insurer_rules.dart';
export 'insurers.dart';
export 'mrz.dart';
export 'reading_result.dart';
export 'text_model.dart';
export 'validators.dart';

/// Lê um ficheiro. O tipo reconhece-se pelo texto (4.24); `hint` só serve
/// quando o texto não chega para reconhecer. `birthDate` (dd/mm/aaaa) ajuda a
/// validar a carta. `insuranceTypeCode` e `rules` servem as condições
/// particulares.
ReadingResult readDocument(
  DocText doc, {
  DocFamily? hint,
  String? insuranceTypeCode,
  List<InsurerRule> rules = const [],
  String? birthDate,
  DateTime? now,
}) {
  if (doc.isEmpty) return ReadingResult.empty('desconhecido');
  final guess = recognizeDocType(doc, now: now);
  final family = guess.family != DocFamily.unknown
      ? guess.family
      : (hint ?? DocFamily.unknown);
  switch (family) {
    case DocFamily.cc:
      return readCc(doc, now: now);
    case DocFamily.cadernetaPredial:
      return readCaderneta(doc, now: now);
    case DocFamily.dua:
      return readDua(doc, now: now);
    case DocFamily.cartaConducao:
      return readCarta(doc, birthDate: birthDate, now: now);
    case DocFamily.condicoesParticulares:
      return readCp(
        doc,
        insuranceTypeCode: insuranceTypeCode,
        rules: rules,
        now: now,
      );
    case DocFamily.sinistralidade:
      return readSinistralidade(doc, now: now);
    case DocFamily.domicilioFiscal:
      return readDomicilio(doc, now: now);
    case DocFamily.unknown:
      return ReadingResult(
        docType: 'desconhecido',
        status: ReadingStatus.semLeitura,
        warnings: const ['tipo_nao_reconhecido'],
      );
  }
}
