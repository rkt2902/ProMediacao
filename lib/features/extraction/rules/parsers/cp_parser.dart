// Condições particulares da apólice atual (PDF com texto, qualquer
// seguradora): dicionário de rótulos comum (4.12) + regras do escritório
// (4.15, só rótulos) + coberturas canónicas (4.14). Só lê rótulos: um valor
// sem rótulo reconhecível não se atribui a nenhum campo.

import '../coverages.dart';
import '../field_reader.dart';
import '../field_values.dart';
import '../insurer_rules.dart';
import '../insurers.dart';
import '../label_engine.dart';
import '../reading_result.dart';
import '../text_model.dart';
import '../validators.dart';

const _common = <FieldSpec>[
  FieldSpec('tomador.nome_completo', ValueKind.text, [
    'tomador do seguro',
    'nome do tomador',
    'tomador',
  ]),
  FieldSpec('apolice.numero', ValueKind.text, [
    'n.º da apólice',
    'n.º de apólice',
    'número da apólice',
    'numero de apolice',
    'apólice n.º',
    'apólice nº',
    'apólice número',
    'n.º apólice',
    'nº apólice',
    'nº da apólice',
    'apólice n',
  ]),
  FieldSpec('apolice.data_inicio', ValueKind.date, [
    'data de início',
    'início de vigência',
    'início do seguro',
    'data de efeito',
    'efeito do seguro',
    'data início',
    'início',
    'efeito',
  ]),
  FieldSpec('apolice.data_fim', ValueKind.date, [
    'data de fim',
    'fim de vigência',
    'fim do seguro',
    'data de vencimento',
    'data de termo',
    'vencimento',
    'termo',
    'data fim',
  ]),
  FieldSpec('apolice.premio', ValueKind.euro, [
    'prémio total anual',
    'prémio total',
    'prémio anual',
    'prémio a pagar',
    'premio total',
  ]),
  FieldSpec('cp.periodo', ValueKind.text, [
    'período de seguro',
    'período de vigência',
    'vigência',
    'duração do seguro',
  ]),
];

const _auto = <FieldSpec>[
  FieldSpec('veiculo.matricula', ValueKind.matricula, [
    'matrícula',
    'matricula do veículo',
  ]),
  FieldSpec('cp.marca', ValueKind.text, ['marca']),
  FieldSpec('cp.modelo', ValueKind.text, ['modelo']),
  FieldSpec('veiculo.marca_modelo', ValueKind.text, [
    'marca e modelo',
    'veículo',
    'viatura',
  ]),
];

const _mrh = <FieldSpec>[
  FieldSpec('imovel.morada_risco', ValueKind.address, [
    'morada do risco',
    'local do risco',
    'local de risco',
    'morada do imóvel',
    'morada do local de risco',
    'localização do risco',
  ], multiLine: true),
  FieldSpec('imovel.capital_edificio', ValueKind.euro, [
    'capital edifício',
    'capital do edifício',
    'capital do imóvel',
    'valor do edifício',
    'capital edificado',
  ]),
  FieldSpec('imovel.capital_recheio', ValueKind.euro, [
    'capital recheio',
    'capital do recheio',
    'valor do recheio',
    'capital de recheio',
    'capital conteúdo',
    'capital do conteúdo',
    'valor do conteúdo',
  ]),
];

const _vida = <FieldSpec>[
  FieldSpec('vida.capital', ValueKind.euro, [
    'capital seguro',
    'capital garantido',
    'capital em risco',
  ]),
  FieldSpec('vida.prazo_anos', ValueKind.years, [
    'prazo do seguro',
    'prazo (anos)',
    'duração do contrato',
    'duração',
    'prazo',
  ]),
];

List<LabelEntry> _stops() => [
  for (final l in [
    'nif',
    'n.º de contribuinte',
    'contribuinte',
    'morada',
    'telefone',
    'telemóvel',
    'email',
    'e-mail',
    'data de nascimento',
    'mediador',
    'código postal',
    'localidade',
    'coberturas',
    'franquia',
  ])
    LabelEntry(l, ''),
];

/// Tipo de seguro inferido pelos rótulos, quando a app não o dá.
String? inferInsuranceType(DocText doc) {
  final f = fold(doc.fullText);
  var auto = 0, mrh = 0, vida = 0;
  for (final s in [
    'matricula',
    'marca',
    'modelo',
    'responsabilidade civil obrigatoria',
    'danos proprios',
  ]) {
    if (f.contains(s)) auto++;
  }
  for (final s in [
    'capital edificio',
    'capital recheio',
    'morada do risco',
    'multirriscos',
    'local do risco',
    'capital do edificio',
  ]) {
    if (f.contains(s)) mrh++;
  }
  for (final s in [
    'capital seguro',
    'seguro de vida',
    'pessoa segura',
    'invalidez',
    'morte',
  ]) {
    if (f.contains(s)) vida++;
  }
  final m = [auto, mrh, vida].reduce((a, b) => a > b ? a : b);
  if (m < 2) return null;
  if (auto == m) return 'automovel';
  if (mrh == m) return 'multirriscos_habitacao';
  return 'vida';
}

class _Row {
  _Row(
    this.label,
    this.capital,
    this.franchise,
    this.page,
    this.box,
    this.inSection,
  );
  final String label;
  final String? capital;
  final String? franchise;
  final int page;
  final BoxRect? box;
  final bool inSection;
}

final _moneyRe = RegExp(
  r'(?<![0-9A-Za-z])((?:[0-9]{1,3}(?:[. ][0-9]{3})+|[0-9]+)(?:,[0-9]{1,2})?)\s*(?:€|eur\b|euros?)',
  caseSensitive: false,
);
final _percentRe = RegExp(r'[0-9]+(?:,[0-9]+)?\s*%');
final _sectionStart = RegExp(
  r'^(?:coberturas?|garantias|capitais?)\b|coberturas contratadas|capitais e coberturas|coberturas e capitais|coberturas garantidas',
);
final _sectionEnd = RegExp(
  r'^(?:premio|condicoes|clausulas|observacoes|dados |informacoes|total|assinatura|local e data)',
);
final _skipLabel = RegExp(
  r'^(?:premio|total|imposto|selo|fga|inem|taxa|desconto|fracionamento|fraccionamento|iva\b|franquia$|capital$)',
);

List<_Row> _readRows(DocText doc, LabelEngine fieldEngine) {
  final rows = <_Row>[];
  var inSection = false;
  for (final p in doc.pages) {
    for (final l in p.lines) {
      final t = l.text.trim();
      final f = fold(t);
      if (t.isEmpty) continue;
      if (_sectionStart.hasMatch(f) && !_moneyRe.hasMatch(t)) {
        inSection = true;
        continue;
      }
      if (inSection && _sectionEnd.hasMatch(f)) {
        inSection = false;
        continue;
      }
      // Rótulo = tudo antes do primeiro montante ou percentagem.
      final mm = _moneyRe.firstMatch(t);
      final pm = _percentRe.firstMatch(t);
      var cut = t.length;
      if (mm != null) cut = mm.start;
      if (pm != null && pm.start < cut) cut = pm.start;
      final hasFree = RegExp(
        r'sem franquia|isento|inclu[ií]d[ao]',
        caseSensitive: false,
      ).firstMatch(t);
      if (mm == null && pm == null && hasFree == null) continue;
      if (hasFree != null && hasFree.start < cut) cut = hasFree.start;
      var label = t
          .substring(0, cut)
          .replaceAll(RegExp(r'[\s:.\-–—|]+$'), '')
          .trim();
      label = label
          .replaceFirst(RegExp(r'^[\s•\-–*]+|^[0-9]+[.)]\s+'), '')
          .trim();
      if (label.length < 3 || label.length > 100) continue;
      if (!RegExp(r'[A-Za-zÀ-ÿ]{3}').hasMatch(label)) continue;
      final fl = fold(label);
      if (_skipLabel.hasMatch(fl)) continue;
      // Linhas que são campos do dicionário (p. ex. "Capital Edifício ...").
      if (fieldEngine
          .scan(
            DocText([
              PageText(p.number, [TextLine.plain(label)]),
            ]),
          )
          .isNotEmpty) {
        continue;
      }
      final rest = t.substring(cut);
      String? capital;
      var after = rest;
      final cm = _moneyRe.firstMatch(rest);
      final cmFirst =
          cm != null &&
          (_percentRe.firstMatch(rest) == null ||
              cm.start <= _percentRe.firstMatch(rest)!.start);
      if (cm != null && cmFirst) {
        final e = findEuro(cm[1]!);
        capital = e?.value;
        after = rest.substring(cm.end);
      }
      String? franchise;
      var fr = after
          .replaceFirst(
            RegExp(r'^[\s|:;\-–]*(franquia\s*:?\s*)?', caseSensitive: false),
            '',
          )
          .trim();
      if (fr.isNotEmpty) {
        final fm = _moneyRe.firstMatch(fr);
        if (fm != null && fm.start == 0 && fm.end == fr.length) {
          final e = findEuro(fm[1]!);
          franchise = e == null ? null : '${e.value} €';
        } else if (RegExp(
          r'[0-9%]|sem franquia|isento',
          caseSensitive: false,
        ).hasMatch(fr)) {
          franchise = fr.length > 60 ? fr.substring(0, 60).trim() : fr;
        }
      }
      rows.add(
        _Row(
          label,
          capital,
          franchise,
          p.number,
          l.boxForRange(0, t.length) ?? l.box,
          inSection,
        ),
      );
    }
  }
  return rows;
}

/// Lê as condições particulares. `insuranceTypeCode` (automovel,
/// multirriscos_habitacao, vida) vem do pedido; se for null infere-se.
ReadingResult readCp(
  DocText doc, {
  String? insuranceTypeCode,
  List<InsurerRule> rules = const [],
  DateTime? now,
}) {
  final type = insuranceTypeCode ?? inferInsuranceType(doc);
  final insurer = detectInsurer(doc);
  final iKey = insurer?.insurer.key;
  final specs = <FieldSpec>[
    ..._common,
    if (type == 'automovel') ..._auto,
    if (type == 'multirriscos_habitacao') ..._mrh,
    if (type == 'vida') ..._vida,
  ];
  final reader = FieldReader(specs, stopLabels: _stops());
  final extra = fieldSpecsFromRules(rules, iKey, type);
  final raw = reader.read(doc, ReadMethod.pdfText, extraSpecs: extra, now: now);

  ExtractedField? get(String k) {
    for (final f in raw) {
      if (f.key == k) return f;
    }
    return null;
  }

  final out = <ExtractedField>[];
  if (insurer != null) {
    out.add(
      ExtractedField(
        key: 'apolice.seguradora',
        value: insurer.insurer.name,
        method: ReadMethod.pdfText,
        page: insurer.page,
        box: insurer.box,
        label: 'Seguradora',
      ),
    );
  }
  for (final f in raw) {
    if (f.key.startsWith('cp.') || f.key == 'veiculo.marca_modelo') continue;
    out.add(f);
  }
  // Período "de dd/mm/aaaa a dd/mm/aaaa" quando não há datas soltas.
  final per = get('cp.periodo');
  if (per != null &&
      get('apolice.data_inicio') == null &&
      get('apolice.data_fim') == null) {
    final ds =
        RegExp(
              r'(?<![0-9])\d{1,2}\s?[/.\-]\s?\d{1,2}\s?[/.\-]\s?(?:19|20)\d{2}(?![0-9])',
            )
            .allMatches(per.value)
            .map((m) => findDate(m[0]!))
            .whereType<({String value, bool valid, int start, int end})>()
            .toList();
    if (ds.length >= 2) {
      for (final e in [
        ('apolice.data_inicio', ds[0]),
        ('apolice.data_fim', ds[1]),
      ]) {
        out.add(
          ExtractedField(
            key: e.$1,
            value: e.$2.value,
            method: ReadMethod.pdfText,
            page: per.page,
            box: per.box,
            label: per.label,
            valid: e.$2.valid,
            validator: 'date',
          ),
        );
      }
    }
  }
  // Marca e modelo (automóvel): combinado, ou marca + modelo.
  if (type == 'automovel') {
    final combined = get('veiculo.marca_modelo');
    final mk = get('cp.marca');
    final md = get('cp.modelo');
    if (combined != null) {
      out.add(
        ExtractedField(
          key: 'veiculo.marca_modelo',
          value: combined.value.toUpperCase(),
          method: ReadMethod.pdfText,
          page: combined.page,
          box: combined.box,
          label: combined.label,
        ),
      );
    } else if (mk != null && md != null) {
      out.add(
        ExtractedField(
          key: 'veiculo.marca_modelo',
          value: '${mk.value} ${md.value}'.toUpperCase(),
          method: ReadMethod.pdfText,
          page: mk.page,
          box: (mk.box != null && md.box != null)
              ? mk.box!.union(md.box!)
              : mk.box,
          label: 'Marca e modelo',
        ),
      );
    }
  }

  // Coberturas.
  final coverages = <ExtractedCoverage>[];
  final rows = <_Row>[];
  final assignedRows = <_Row>{};
  if (type != null) {
    final covEngine = LabelEngine([
      for (final s in specs)
        for (final l in s.labels) LabelEntry(l, s.key),
      for (final s in extra)
        for (final l in s.labels) LabelEntry(l, s.key),
    ]);
    final syn = coverageSynonymsFromRules(rules, iKey, type);
    // Linhas em secção de coberturas, ou cujo rótulo é canónico.
    final seen = <String>{};
    rows.addAll(_readRows(doc, covEngine));
    for (final r in rows) {
      final key = canonicalCoverageKey(r.label, type, extra: syn);
      final unrecognizedOk = r.inSection;
      if (key == null && !unrecognizedOk) continue;
      assignedRows.add(r);
      if (key != null && !seen.add(key)) continue;
      coverages.add(
        ExtractedCoverage(
          canonicalKey: key,
          readLabel: r.label,
          capital: r.capital,
          franchise: r.franchise,
          page: r.page,
          box: r.box,
        ),
      );
    }
  }

  final unassigned = type == null
      ? const <UnassignedPair>[]
      : _unassigned(doc, specs, extra, rows, assignedRows);

  final ok = out.isNotEmpty || coverages.isNotEmpty;
  return ReadingResult(
    docType: 'condicoes_particulares',
    status: ok ? ReadingStatus.lido : ReadingStatus.semLeitura,
    method: ok ? ReadMethod.pdfText : null,
    fields: out,
    coverages: coverages,
    insurerKey: iKey,
    insurerName: insurer?.insurer.name,
    warnings: [if (insurer == null) 'seguradora_nao_reconhecida'],
    unassigned: unassigned,
  );
}

final _pairRe = RegExp(
  r'^([A-Za-zÀ-ÿ][A-Za-zÀ-ÿ0-9 .()/ºª\-]{2,59}?)\s*:\s*(\S.{0,99})$',
);

/// Pares rótulo-valor das CP sem campo nem cobertura: linhas com montante cujo
/// rótulo não é campo nem cobertura, e linhas "Rótulo: valor" com rótulo que o
/// dicionário não conhece. Só em memória (D3); nunca se grava o valor.
List<UnassignedPair> _unassigned(
  DocText doc,
  List<FieldSpec> specs,
  List<FieldSpec> extra,
  List<_Row> rows,
  Set<_Row> assigned,
) {
  final known = LabelEngine([
    for (final s in [...specs, ...extra])
      for (final l in s.labels) LabelEntry(l, s.key),
    ..._stops(),
    LabelEntry('seguradora', ''),
  ]);
  bool isKnown(String label) => known
      .scan(
        DocText([
          PageText(1, [TextLine.plain(label)]),
        ]),
      )
      .isNotEmpty;
  final out = <UnassignedPair>[];
  final seen = <String>{};
  void add(String label, String value, int page, BoxRect? box) {
    final l = label.trim();
    final v = value.trim();
    if (l.isEmpty || v.isEmpty) return;
    if (!seen.add('$page|${fold(l)}|${fold(v)}')) return;
    out.add(UnassignedPair(label: l, value: v, page: page, box: box));
  }

  for (final r in rows) {
    if (assigned.contains(r) || r.inSection) continue;
    final v = r.capital == null ? r.franchise : _euroText(r.capital!);
    if (v == null) continue;
    add(r.label, v, r.page, r.box);
  }
  for (final p in doc.pages) {
    for (final l in p.lines) {
      final t = l.text.trim();
      final m = _pairRe.firstMatch(t);
      if (m == null) continue;
      final label = m[1]!.trim();
      if (label.length < 3 || isKnown(label)) continue;
      if (_skipLabel.hasMatch(fold(label))) continue;
      if (rows.any((r) => r.page == p.number && fold(r.label) == fold(label))) {
        continue;
      }
      final vs = t.length - m[2]!.length;
      add(label, m[2]!, p.number, l.boxForRange(vs, t.length) ?? l.box);
    }
  }
  return out;
}

String _euroText(String canonical) {
  final parts = canonical.split(',');
  final intPart = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => '.',
  );
  return '$intPart,${parts.length > 1 ? parts[1] : '00'} €';
}
