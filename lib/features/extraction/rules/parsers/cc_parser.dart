// Cartão de Cidadão: MRZ (verso) e texto da frente e do verso, num ou em dois
// ficheiros, PDF digital ou OCR. A MRZ validada é a fonte de nome, datas e
// n.º do documento; o texto da frente cruza-se com ela (4.18): se não bater,
// os dois valores seguem (conflito) e nunca se escolhe um sozinho.
// Não se lê a filiação.

import '../field_reader.dart';
import '../field_values.dart';
import '../label_engine.dart';
import '../mrz.dart';
import '../reading_result.dart';
import '../text_model.dart';
import '../validators.dart';

const _frontWords = [
  'cartao de cidadao',
  'republica portuguesa',
  'nacionalidade',
  'apelido',
  'data de nascimento',
  'validade',
  'documento n',
  'given name',
  'surname',
];

final _reader = FieldReader(
  const [
    FieldSpec('cc.apelido', ValueKind.text, [
      'apelido(s) / surname',
      'apelidos / surname',
      'apelido(s)',
      'apelidos',
      'surname',
    ]),
    FieldSpec('cc.nomecompleto', ValueKind.text, ['nome completo']),
    FieldSpec('cc.nome', ValueKind.text, [
      'nome(s) / given name(s)',
      'nomes / given names',
      'nome(s)',
      'nomes',
      'given name(s)',
    ]),
    FieldSpec('tomador.sexo', ValueKind.text, ['sexo / sex', 'sexo']),
    FieldSpec('tomador.nacionalidade', ValueKind.text, [
      'nacionalidade / nationality',
      'nacionalidade',
    ]),
    FieldSpec('tomador.data_nascimento', ValueKind.date, [
      'data de nascimento / date of birth',
      'data de nascimento',
      'date of birth',
    ]),
    FieldSpec('tomador.doc_numero', ValueKind.text, [
      'documento n.o / document no',
      'documento n.o',
      'n.o do documento',
      'numero do documento',
      'documento no',
    ]),
    FieldSpec('tomador.doc_validade', ValueKind.date, [
      'validade / date of expiry',
      'data de validade',
      'validade',
      'valido ate',
    ]),
    FieldSpec('tomador.nif', ValueKind.nif, [
      'numero de identificacao fiscal',
      'n.o de identificacao fiscal',
      'n.o de contribuinte',
      'numero de contribuinte',
      'nif',
    ]),
    FieldSpec('tomador.seguranca_social', ValueKind.digits, [
      'numero de seguranca social',
      'n.o de seguranca social',
      'seguranca social',
    ]),
    FieldSpec('tomador.utente_saude', ValueKind.digits, [
      'numero de utente de saude',
      'n.o de utente de saude',
      'numero de utente',
      'utente de saude',
    ]),
  ],
  stopLabels: [
    LabelEntry('filiação', ''),
    LabelEntry('filiacao / parents', ''),
    LabelEntry('morada', ''),
    LabelEntry('altura', ''),
    LabelEntry('assinatura', ''),
  ],
);

ExtractedField _mk(
  String key,
  String value,
  ReadMethod m, {
  int page = 1,
  BoxRect? box,
  String? label,
  bool valid = true,
}) {
  return ExtractedField(
    key: key,
    value: value,
    method: m,
    page: page,
    box: box,
    label: label,
    valid: valid,
    validator: fieldValidator[key],
  );
}

String _alnum(String s) => s.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');

String? _sex(String? raw) {
  if (raw == null) return null;
  final f = fold(raw.trim());
  if (f.isEmpty) return null;
  if (f.startsWith('f')) return 'F';
  if (f.startsWith('m')) return 'M';
  return null;
}

({BoxRect? box, int page}) _mrzZone(DocText doc) {
  BoxRect? box;
  var page = 1;
  for (final p in doc.pages) {
    for (final l in p.lines) {
      if (looksLikeMrzLine(l.text) && l.box != null) {
        box = box == null ? l.box : box.union(l.box!);
        page = p.number;
      }
    }
  }
  return (box: box, page: page);
}

/// Lê um ficheiro de CC. `now` serve só para a validade e o século da MRZ.
ReadingResult readCc(DocText doc, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final lines = doc.allLines.map((l) => l.text).toList();
  final mrz = parseTd1(lines, now: today);
  final mrzValid = mrz != null && mrz.valid;
  final mrzSeen = lines.where(looksLikeMrzLine).length >= 2;
  final isPdf = doc.source == TextSource.pdfText;
  final folded = fold(doc.fullText);
  final words = _frontWords.where(folded.contains).length;

  // Com MRZ validada o texto cruza-se com ela (ocr_mrz); sem MRZ, texto de
  // OCR sem validação cruzada fica ocr_photo (confirmação individual).
  final textMethod = isPdf
      ? ReadMethod.pdfText
      : (mrzValid ? ReadMethod.ocrMrz : ReadMethod.ocrPhoto);
  final mrzMethod = isPdf ? ReadMethod.pdfText : ReadMethod.ocrMrz;

  final t = _reader.read(doc, textMethod, now: today);
  ExtractedField? tf(String k) {
    for (final f in t) {
      if (f.key == k) return f;
    }
    return null;
  }

  final zone = _mrzZone(doc);
  final out = <ExtractedField>[];
  final warnings = <String>[];

  // Nome da frente: "nomes apelidos" (mesma ordem da MRZ).
  final ap = tf('cc.apelido');
  final no = tf('cc.nome');
  ExtractedField? frontName;
  if (ap != null && no != null) {
    final b = (ap.box != null && no.box != null)
        ? ap.box!.union(no.box!)
        : (ap.box ?? no.box);
    frontName = _mk(
      'tomador.nome_completo',
      '${no.value} ${ap.value}'.trim(),
      textMethod,
      page: no.page,
      box: b,
      label: 'Nome(s) e apelido(s)',
    );
  }

  void merge(
    String key,
    String? mrzValue,
    ExtractedField? front, {
    bool Function(String a, String b)? same,
    bool preferFront = false,
  }) {
    final eq = same ?? (String a, String b) => normCompare(a) == normCompare(b);
    if (mrzValid && mrzValue != null) {
      final mf = _mk(
        key,
        mrzValue,
        mrzMethod,
        page: zone.page,
        box: zone.box,
        label: 'MRZ',
      );
      if (front == null) {
        out.add(mf);
      } else if (eq(mrzValue, front.value)) {
        out.add(preferFront ? front : mf);
      } else {
        out.add(mf);
        out.add(front);
        warnings.add('conflito:$key');
      }
    } else if (front != null) {
      out.add(front);
    }
  }

  final nc = tf('cc.nomecompleto');
  if (frontName == null && nc != null) {
    frontName = _mk(
      'tomador.nome_completo',
      nc.value,
      textMethod,
      page: nc.page,
      box: nc.box,
      label: nc.label,
    );
  }
  merge(
    'tomador.nome_completo',
    mrz?.fullName,
    frontName,
    same: sameName,
    preferFront: true,
  );

  final fSex = tf('tomador.sexo');
  final fSexV = _sex(fSex?.value);
  merge(
    'tomador.sexo',
    mrz?.sex,
    fSexV == null
        ? null
        : _mk(
            'tomador.sexo',
            fSexV,
            textMethod,
            page: fSex!.page,
            box: fSex.box,
            label: fSex.label,
          ),
    same: (a, b) => a == b,
  );
  final fNat = tf('tomador.nacionalidade');
  merge(
    'tomador.nacionalidade',
    mrz?.nationality,
    fNat == null
        ? null
        : _mk(
            'tomador.nacionalidade',
            RegExp(r'[A-Za-z]{3}').firstMatch(fNat.value)?[0]?.toUpperCase() ??
                fNat.value,
            textMethod,
            page: fNat.page,
            box: fNat.box,
            label: fNat.label,
          ),
    same: (a, b) => fold(a) == fold(b),
  );
  merge(
    'tomador.data_nascimento',
    mrz?.birthDate,
    tf('tomador.data_nascimento'),
  );
  merge('tomador.doc_validade', mrz?.expiryDate, tf('tomador.doc_validade'));
  merge(
    'tomador.doc_numero',
    mrz?.docNumber,
    tf('tomador.doc_numero'),
    same: (m, f) => _alnum(f).startsWith(_alnum(m)),
  );

  // Só texto (verso): NIF, SS, utente.
  for (final k in [
    'tomador.nif',
    'tomador.seguranca_social',
    'tomador.utente_saude',
  ]) {
    final f = tf(k);
    if (f != null) out.add(f);
  }

  if (mrzSeen && !mrzValid) warnings.add('mrz_ilegivel');
  final expired = mrzValid && mrz.isExpired(today);
  if (expired) warnings.add('cc_expirado');

  final nifOk = tf('tomador.nif')?.valid == true;
  final fName = frontName != null;
  final fBirth = tf('tomador.data_nascimento') != null;
  final fDoc = tf('tomador.doc_numero') != null;
  final evidence = CcEvidence(
    mrzSeen: mrzSeen,
    mrzValid: mrzValid,
    mrzExpired: expired,
    nif: nifOk,
    frontName: fName,
    frontBirth: fBirth,
    frontDocNumber: fDoc,
    frontWords: words,
  );

  final frontPresent = evidence.frontFields >= 2 || words >= 4;
  final versoPresent = mrzValid || mrzSeen || nifOk;
  final String docType;
  if (isPdf && out.isNotEmpty && !mrzValid) {
    docType = 'cc';
  } else if (frontPresent && versoPresent) {
    docType = 'cc';
  } else if (versoPresent) {
    docType = 'cc_verso';
  } else if (frontPresent || out.isNotEmpty) {
    docType = 'cc_frente';
  } else {
    docType = 'cc';
  }

  return ReadingResult(
    docType: docType,
    status: out.isEmpty ? ReadingStatus.semLeitura : ReadingStatus.lido,
    method: out.isEmpty ? null : out.first.method,
    fields: out,
    ccEvidence: evidence,
    warnings: warnings,
  );
}
