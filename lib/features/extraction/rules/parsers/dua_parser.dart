// DUA / certificado de matrícula, em PDF com texto ou em foto (OCR).
// Rótulos com ou sem código ("(A) Matrícula", "(D.1) Marca"); valor na mesma
// linha ou na seguinte. Foto: método ocr_photo, VIN incluído, marca confirmada
// contra uma lista (spike). PDF: método pdf_text, sem VIN (tabela da spec).

import '../field_values.dart';
import '../reading_result.dart';
import '../text_model.dart';
import '../validators.dart';

const knownMakes = [
  'TOYOTA',
  'RENAULT',
  'VOLKSWAGEN',
  'PEUGEOT',
  'CITROEN',
  'FORD',
  'OPEL',
  'BMW',
  'MERCEDES-BENZ',
  'MERCEDES',
  'AUDI',
  'SEAT',
  'FIAT',
  'NISSAN',
  'HYUNDAI',
  'KIA',
  'SKODA',
  'HONDA',
  'MAZDA',
  'VOLVO',
  'DACIA',
  'SUZUKI',
  'MITSUBISHI',
  'TESLA',
  'MINI',
  'JEEP',
  'LAND ROVER',
  'LEXUS',
  'PORSCHE',
  'SMART',
  'ALFA ROMEO',
  'CUPRA',
  'MG',
  'BYD',
];

class _Ln {
  _Ln(this.page, this.line) : up = foldUpper(line.text);
  final int page;
  final TextLine line;
  final String up;
}

class _Val {
  _Val(this.text, this.page, this.box);
  final String text;
  final int page;
  final BoxRect? box;
}

final _rePlate = RegExp(r'^(?:\(?A\)\s*)?MATRICULA\b');
final _reDate = RegExp(
  r'^(?:\(?B\)\s*)?DATA\s+(?:DA\s+(?:1\S*|PRIMEIRA)|D[AE]\s+MATRICULA)',
);
final _reMake = RegExp(r'^(?:\(?D\.?1\)?\s*)?MARCA\b');
final _reModel = RegExp(r'^(?:\(?D\.?3\)?\s*)?MODELO\b');
final _reVin = RegExp(r'^(?:\(?E\)\s*)?(?:N\S*\s*DE\s*IDENTIFICA\S*|VIN\b)');

/// Valores candidatos de um rótulo: o resto da linha (se houver) e a linha
/// seguinte.
List<_Val> _after(List<_Ln> lines, RegExp re, int from) {
  for (var i = from; i < lines.length; i++) {
    final m = re.firstMatch(lines[i].up);
    if (m == null) continue;
    final orig = lines[i].line.text;
    final out = <_Val>[];
    var rest = orig.substring(m.end);
    rest = rest.replaceFirst(RegExp(r'^[\s:.\-)]+'), '');
    rest = rest.replaceFirst(RegExp(r'\(.*$'), '').trim();
    if (rest.length >= 2) {
      final start = orig.indexOf(rest, m.end);
      out.add(
        _Val(
          rest,
          lines[i].page,
          lines[i].line.boxForRange(
            start < 0 ? m.end : start,
            (start < 0 ? m.end : start) + rest.length,
          ),
        ),
      );
    }
    if (i + 1 < lines.length && lines[i + 1].page == lines[i].page) {
      out.add(
        _Val(
          lines[i + 1].line.text.trim(),
          lines[i + 1].page,
          lines[i + 1].line.box,
        ),
      );
    }
    return out;
  }
  return const [];
}

ReadingResult readDua(DocText doc, {DateTime? now}) {
  final today = now ?? DateTime.now();
  final photo = doc.source == TextSource.ocr;
  final method = photo ? ReadMethod.ocrPhoto : ReadMethod.pdfText;
  final lines = <_Ln>[
    for (final p in doc.pages)
      for (final l in p.lines)
        if (l.text.trim().isNotEmpty) _Ln(p.number, l),
  ];
  final out = <ExtractedField>[];
  ExtractedField mk(
    String key,
    String v,
    _Val src,
    String label, {
    bool valid = true,
  }) => ExtractedField(
    key: key,
    value: v,
    method: method,
    page: src.page,
    box: src.box,
    label: label,
    valid: valid,
    validator: fieldValidator[key],
  );

  // Matrícula: pelo rótulo; senão pela forma, em qualquer linha.
  String? plate;
  _Val? plateSrc;
  String? plateBad;
  _Val? plateBadSrc;
  for (final v in _after(lines, _rePlate, 0)) {
    final c = normalizeMatricula(v.text) ?? findMatricula(v.text);
    if (c != null) {
      plate = c;
      plateSrc = v;
      break;
    }
    final raw = v.text.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
    if (plateBad == null &&
        raw.length >= 5 &&
        raw.length <= 10 &&
        RegExp(r'[0-9]').hasMatch(raw)) {
      plateBad = raw;
      plateBadSrc = v;
    }
  }
  if (plate == null && plateBad == null) {
    for (final l in lines) {
      final m = RegExp(
        r'(?<![A-Z0-9])([A-Z0-9]{2})[- ]([A-Z0-9]{2})[- ]([A-Z0-9]{2})(?![A-Z0-9])',
      ).firstMatch(l.up);
      if (m != null) {
        final t = '${m[1]}-${m[2]}-${m[3]}';
        if (Validators.matricula(t)) {
          plate = t;
          plateSrc = _Val(t, l.page, l.line.box);
          break;
        }
      }
    }
  }
  if (plate != null) {
    out.add(mk('veiculo.matricula', plate, plateSrc!, 'Matrícula'));
  } else if (plateBad != null) {
    out.add(
      mk(
        'veiculo.matricula',
        plateBad,
        plateBadSrc!,
        'Matrícula',
        valid: false,
      ),
    );
  }

  // Marca e modelo.
  String? make;
  _Val? makeSrc;
  for (final v in _after(lines, _reMake, 0)) {
    final mk0 = foldUpper(v.text).replaceAll(RegExp(r'[^A-Z\- ]'), '').trim();
    if (mk0.isEmpty) continue;
    if (!photo || knownMakes.contains(mk0)) {
      make = mk0;
      makeSrc = v;
      break;
    }
  }
  String? model;
  _Val? modelSrc;
  for (final v in _after(lines, _reModel, 0)) {
    if (RegExp(r'^[A-Za-z0-9\- ]{1,30}$').hasMatch(v.text)) {
      model = v.text.toUpperCase();
      modelSrc = v;
      break;
    }
  }
  if (make != null && model != null) {
    final b = (makeSrc!.box != null && modelSrc!.box != null)
        ? makeSrc.box!.union(modelSrc.box!)
        : (makeSrc.box ?? modelSrc!.box);
    out.add(
      mk(
        'veiculo.marca_modelo',
        '$make $model',
        _Val('', makeSrc.page, b),
        'Marca e modelo',
      ),
    );
  }

  // Data da 1.ª matrícula.
  for (final v in _after(lines, _reDate, 0)) {
    final d = findDate(v.text);
    if (d == null) continue;
    final dt = parseCanonicalDate(d.value);
    final plausible = d.valid && dt != null && !dt.isAfter(today);
    out.add(
      mk(
        'veiculo.data_matricula',
        d.value,
        v,
        'Data da 1.ª matrícula',
        valid: plausible,
      ),
    );
    break;
  }

  // VIN: só na foto (tabela da spec); O/Q/I trocam-se por 0/1 (nunca existem
  // num VIN) e só se aceita com 17 caracteres.
  if (photo) {
    for (final v in _after(lines, _reVin, 0)) {
      final c = foldUpper(v.text)
          .replaceAll(RegExp(r'[^A-Z0-9]'), '')
          .replaceAll(RegExp(r'[OQ]'), '0')
          .replaceAll('I', '1');
      if (c.length < 10 || c.length > 20) continue;
      out.add(mk('veiculo.vin', c, v, 'VIN', valid: Validators.vin(c)));
      break;
    }
  }

  return ReadingResult(
    docType: 'dua',
    status: out.isEmpty ? ReadingStatus.semLeitura : ReadingStatus.lido,
    method: out.isEmpty ? null : method,
    fields: out,
  );
}
