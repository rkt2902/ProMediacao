// Carta de condução (foto, formato UE com campos numerados), por OCR.
// Frente: 1. apelido, 2. nome, 3. nascimento, 4a emissão, 4b validade,
// 5. n.º da carta. Verso: linha da categoria B, data da 1.ª emissão (coluna
// 10). Sempre ocr_photo. Portado do spike.

import '../field_values.dart';
import '../reading_result.dart';
import '../text_model.dart';
import '../validators.dart';

final _nameRe = RegExp(r"^[A-Z][A-Z \-']{1,}$");

class _L {
  _L(this.text, this.page, this.box);
  final String text;
  final int page;
  final BoxRect? box;
}

String _u(String s) => foldUpper(s);

({String iso, String value, int index})? _dateIn(String s) {
  final d = findDate(s);
  if (d == null || !d.valid) return null;
  return (
    iso: d.value.split('/').reversed.join('-'),
    value: d.value,
    index: d.start,
  );
}

List<({String iso, String value})> _datesIn(String s) {
  final out = <({String iso, String value})>[];
  var rest = s;
  while (true) {
    final d = findDate(rest);
    if (d == null) break;
    if (d.valid) {
      out.add((iso: d.value.split('/').reversed.join('-'), value: d.value));
    }
    rest = rest.substring(d.end);
  }
  return out;
}

class _Front {
  String? sur, giv, dobIso, dob, issue, expiry, num;
  _L? surL, givL, dobL, issueL, expiryL, numL;
  bool inferred = false;
  int anchors = 0;
}

_Front _parseFront(List<_L> all) {
  final o = _Front();
  final lines = all
      .where(
        (l) => !RegExp(
          r'CARTA|LICENCE|DRIVING',
          caseSensitive: false,
        ).hasMatch(l.text),
      )
      .toList();
  for (final l in lines) {
    final t = l.text;
    RegExpMatch? m;
    if ((m = RegExp(r'^1\s?[.)]\s*(.+)$').firstMatch(t)) != null &&
        _nameRe.hasMatch(_u(m![1]!).trim())) {
      o.sur = m[1]!.trim();
      o.surL = l;
      o.anchors++;
    } else if ((m = RegExp(r'^2\s?[.)]\s*(.+)$').firstMatch(t)) != null &&
        _nameRe.hasMatch(_u(m![1]!).trim())) {
      o.giv = m[1]!.trim();
      o.givL = l;
      o.anchors++;
    } else if ((m = RegExp(r'^3\s?[.)]\s*(.+)$').firstMatch(t)) != null) {
      final d = _dateIn(m![1]!);
      if (d != null) {
        o.dobIso = d.iso;
        o.dob = d.value;
        o.dobL = l;
        o.anchors++;
      }
    }
    final a = RegExp(
      r'4\s?a\s?[.)]?\s*(\d[^a-zA-Z]{6,12}\d)',
      caseSensitive: false,
    ).firstMatch(t);
    if (a != null) {
      final d = _dateIn(a[1]!);
      if (d != null) {
        o.issue = d.iso;
        o.issueL = l;
        o.anchors++;
      }
    }
    final b = RegExp(
      r'4\s?b\s?[.)]?\s*(\d[^a-zA-Z]{6,12}\d)',
      caseSensitive: false,
    ).firstMatch(t);
    if (b != null) {
      final d = _dateIn(b[1]!);
      if (d != null) {
        o.expiry = d.iso;
        o.expiryL = l;
        o.anchors++;
      }
    }
    final n = RegExp(
      r'(?:^|\s|5\s?[.)]\s*)([A-Z]{1,2})\s?-\s?(\d{6,7})\s?(\d)?\s*$',
    ).firstMatch(t);
    if (n != null && o.num == null) {
      o.num = '${n[1]}-${n[2]}${n[3] != null ? ' ${n[3]}' : ''}';
      o.numL = l;
      o.anchors++;
    }
  }
  // Sem os números (o OCR perde-os): ordem apelido, nome, data antes da 1.ª data.
  if (o.dobIso == null) {
    final i = lines.indexWhere(
      (l) => RegExp(
        r'^\D*\d{2}[.\s/]\d{2}[.\s/](19|20)\d{2}',
      ).hasMatch(l.text.replaceFirst(RegExp(r'^3\s?[.)]\s*'), '')),
    );
    if (i >= 2 &&
        _nameRe.hasMatch(_u(lines[i - 1].text)) &&
        _nameRe.hasMatch(_u(lines[i - 2].text))) {
      final d = _dateIn(lines[i].text);
      if (d != null) {
        o.dobIso = d.iso;
        o.dob = d.value;
        o.dobL = lines[i];
        o.sur ??= lines[i - 2].text.trim();
        o.surL ??= lines[i - 2];
        o.giv ??= lines[i - 1].text.trim();
        o.givL ??= lines[i - 1];
        o.inferred = true;
        o.anchors++;
        if (i + 1 < lines.length && o.issue == null) {
          final nxt = lines[i + 1];
          final ds = _datesIn(nxt.text);
          if (ds.length == 2 &&
              RegExp(r'4\s?b', caseSensitive: false).hasMatch(nxt.text)) {
            o.issue = ds[0].iso;
            o.expiry = ds[1].iso;
            o.issueL = nxt;
            o.expiryL = nxt;
            o.inferred = true;
          }
        }
      }
    }
  }
  return o;
}

String _isoToCanon(String iso) => iso.split('-').reversed.join('/');

/// Lê um ficheiro de carta de condução (frente, verso, ou ambos na mesma
/// imagem). `birthDate` (dd/mm/aaaa) vem do CC ou da frente, para validar a
/// data da categoria B.
ReadingResult readCarta(DocText doc, {String? birthDate, DateTime? now}) {
  final today = now ?? DateTime.now();
  final all = <_L>[
    for (final p in doc.pages)
      for (final l in p.lines)
        if (l.text.trim().isNotEmpty) _L(l.text.trim(), p.number, l.box),
  ];
  final f = _parseFront(all);
  final todayIso = '${today.year}-${two(today.month)}-${two(today.day)}';
  final out = <ExtractedField>[];
  ExtractedField mk(String key, String v, _L? l, String label) =>
      ExtractedField(
        key: key,
        value: v,
        method: ReadMethod.ocrPhoto,
        page: l?.page ?? 1,
        box: l?.box,
        label: label,
        validator: fieldValidator[key],
      );

  // Nascimento plausível: 16 a 110 anos.
  var dobIso = f.dobIso;
  if (dobIso != null) {
    final age = today.year - int.parse(dobIso.substring(0, 4));
    if (dobIso.compareTo(todayIso) >= 0 || age < 16 || age > 110) dobIso = null;
  }
  // Emissão antes da validade, no máximo 15 anos.
  var issue = f.issue;
  var expiry = f.expiry;
  if (issue != null && expiry != null) {
    final ok =
        issue.compareTo(expiry) < 0 &&
        int.parse(expiry.substring(0, 4)) - int.parse(issue.substring(0, 4)) <=
            15;
    if (!ok) {
      issue = null;
      expiry = null;
    }
  }

  final sur = f.sur;
  final giv = f.giv;
  if (sur != null && giv != null) {
    out.add(
      mk(
        'tomador.nome_completo',
        '$giv $sur'.replaceAll(RegExp(r'\s+'), ' '),
        f.givL,
        'Nome (1. e 2.)',
      ),
    );
  }
  if (dobIso != null) {
    out.add(mk('tomador.data_nascimento', _isoToCanon(dobIso), f.dobL, '3.'));
  }
  if (f.num != null) out.add(mk('carta.numero', f.num!, f.numL, '5.'));
  if (issue != null) {
    out.add(mk('carta.data_emissao', _isoToCanon(issue), f.issueL, '4a.'));
  }
  if (expiry != null) {
    out.add(mk('carta.validade', _isoToCanon(expiry), f.expiryL, '4b.'));
  }

  // Verso: linha que começa por B e a primeira data.
  String? bIso;
  _L? bL;
  for (final l in all) {
    final m = RegExp(r'^[B8]\s?[|:.]?\s+(.+)$').firstMatch(l.text);
    if (m == null) continue;
    final ds = _datesIn(m[1]!);
    if (ds.isNotEmpty) {
      bIso = ds[0].iso;
      bL = l;
      break;
    }
  }
  final dobForB = dobIso ?? birthDate?.split('/').reversed.join('-');
  if (bIso != null) {
    if (dobForB != null &&
        int.parse(bIso.substring(0, 4)) - int.parse(dobForB.substring(0, 4)) <
            17) {
      bIso = null;
    } else if (bIso.compareTo(todayIso) > 0) {
      bIso = null;
    }
  }
  if (bIso != null) {
    out.add(
      mk(
        'carta.data_categoria_b',
        _isoToCanon(bIso),
        bL,
        'Categoria B (coluna 10)',
      ),
    );
  }

  final hasFront = f.anchors >= 2 || sur != null;
  final String docType;
  if (hasFront && bIso != null) {
    docType = 'carta';
  } else if (bIso != null) {
    docType = 'carta_verso';
  } else {
    docType = 'carta_frente';
  }
  return ReadingResult(
    docType: docType,
    status: out.isEmpty ? ReadingStatus.semLeitura : ReadingStatus.lido,
    method: out.isEmpty ? null : ReadMethod.ocrPhoto,
    fields: out,
  );
}
