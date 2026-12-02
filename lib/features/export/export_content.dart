// Conteúdo da exportação (004a, tarefa 5): o que o PDF e o Excel mostram,
// calculado uma vez a partir do [FormSnapshot] para os dois ficheiros dizerem
// o mesmo. Dart puro (sem Flutter), por isso testável sem widgets.
library;

import '../extraction/rules/coverages.dart';
import '../extraction/rules/validators.dart';
import '../mediator/application/form_controller.dart';
import '../mediator/domain/form_models.dart';
import '../requests/domain/request_models.dart';
import '../requests/domain/response_models.dart';

/// Estado de uma linha (vocabulário da ficha).
enum ExportState {
  confirmed('Confirmado', 'confirmado'),
  toConfirm('A confirmar', 'a confirmar'),
  missing('Em falta', 'em falta'),
  conflict('Em conflito', 'em conflito'),
  empty('Vazio', '');

  const ExportState(this.label, this.suffix);

  /// Folha Excel ("Confirmado").
  final String label;

  /// Fim da linha de origem no PDF ("… · confirmado").
  final String suffix;

  /// Marca com contorno no PDF.
  bool get isFlag => this == missing || this == conflict;
}

/// Decisão de revisão de um item (coluna "Revisão"), vinda do mediador.
enum ExportReview {
  accepted('Aceite'),
  reopened('Pedido de novo'),
  toReview('Por rever');

  const ExportReview(this.label);
  final String label;
}

/// Uma linha da ficha.
class ExportRow {
  const ExportRow({
    required this.block,
    required this.label,
    required this.state,
    this.validator,
    this.raw,
    this.origin = '',
    this.note,
    this.isApolice = false,
    this.isRequired = false,
  });

  /// Nome do bloco ("Tomador", "Seguro", "Automóvel").
  final String block;
  final String label;
  final ExportState state;

  /// Validador do campo (`nif`, `date`, `euro`…), para tipar a célula.
  final String? validator;

  /// Valor canónico tal como está guardado; nulo se não conta (em falta).
  final String? raw;

  /// "Lido de Cartão de Cidadão (verso)" (sem o estado).
  final String origin;

  /// Nota por baixo do valor ("Valor guardado inválido: …").
  final String? note;

  /// Campo do grupo "Apólice atual".
  final bool isApolice;

  /// Obrigatório para o tipo.
  final bool isRequired;

  bool get hasValue => raw != null && raw!.isNotEmpty;

  /// Valor como se escreve nos portais ("185 000,00 €", "14/03/1958").
  String get display => hasValue ? displayValue(validator, raw!) : '';
}

/// Uma cobertura (linha da folha "Coberturas" e do grupo do PDF).
class ExportCoverage {
  const ExportCoverage({
    required this.name,
    required this.state,
    required this.origin,
    this.readLabel,
    this.capital,
    this.franchise,
  });

  /// Nome canónico, ou "Não reconhecida".
  final String name;
  final String? readLabel;
  final String? capital;
  final String? franchise;
  final String origin;
  final ExportState state;
}

/// Uma linha de "Documentos recebidos".
class ExportDocument {
  const ExportDocument({
    required this.item,
    required this.nature,
    required this.files,
    required this.state,
    required this.reading,
    this.received,
  });

  final String item;

  /// "Documento" ou "Dado".
  final String nature;
  final List<String> files;
  final DateTime? received;

  /// Estado da resposta ("Respondido"...).
  final String state;

  /// "Lido · 3 campos", "Não lido automaticamente", "Copiado para a ficha".
  final String reading;
}

class ExportSection {
  const ExportSection(this.title, this.rows, {this.coverages});

  final String title;
  final List<ExportRow> rows;

  /// Só no bloco "Seguro".
  final List<ExportCoverage>? coverages;

  int get requiredTotal => _required.length;
  int get requiredConfirmed =>
      _required.where((r) => r.state == ExportState.confirmed).length;
  Iterable<ExportRow> get _required => rows.where((r) => r.isRequired);
}

/// Tudo o que os dois ficheiros precisam.
class ExportContent {
  ExportContent._({
    required this.title,
    required this.typeName,
    required this.officeName,
    required this.sections,
    required this.documents,
    required this.unresolved,
    required this.unresolvedCount,
    required this.coverages,
    required this.hasReviews,
  });

  final String title;
  final String typeName;
  final String officeName;
  final List<ExportSection> sections;
  final List<ExportDocument> documents;
  final List<ExportCoverage> coverages;

  /// Há decisões de revisão: a coluna chama-se "Revisão"; senão, "Estado".
  final bool hasReviews;

  String get stateHeader => hasReviews ? 'Revisão' : 'Estado';

  /// "Data de início pretendida: em falta" por ponto por resolver.
  final List<String> unresolved;
  final int unresolvedCount;

  /// Todas as linhas pela ordem da ficha.
  Iterable<ExportRow> get allRows => sections.expand((s) => s.rows);

  factory ExportContent.from(
    FormSnapshot s, {
    Map<String, ExportReview>? reviews,
  }) {
    final d = s.detail;
    final fileNames = <String, String>{
      for (final r in s.documents)
        for (final f in r.files)
          if (f.name != null) f.fileId: f.name!,
    };
    final fields = [...s.fields]
      ..sort((a, b) => a.position.compareTo(b.position));

    final tomador = <ExportRow>[];
    final seguro = <ExportRow>[
      ExportRow(
        block: 'Seguro',
        label: 'Tipo',
        state: ExportState.confirmed,
        raw: d.typeName,
        origin: 'Do pedido',
        isRequired: true,
      ),
    ];
    final especificos = <ExportRow>[];
    for (final f in fields) {
      final blockName = switch (f.block) {
        FormBlock.tomador => 'Tomador',
        FormBlock.seguro => 'Seguro',
        FormBlock.especificos => d.typeName,
      };
      final row = _rowFor(f, blockName, fileNames);
      switch (f.block) {
        case FormBlock.tomador:
          tomador.add(row);
        case FormBlock.seguro:
          seguro.add(row);
        case FormBlock.especificos:
          especificos.add(row);
      }
    }

    final coverages = _coverages(s, d.typeCode);
    final sections = [
      ExportSection('Tomador', tomador),
      ExportSection('Seguro', seguro, coverages: coverages),
      if (especificos.isNotEmpty) ExportSection(d.typeName, especificos),
    ];

    final unresolved = <String>[];
    for (final sec in sections) {
      for (final r in sec.rows) {
        if (r.state == ExportState.missing && r.isRequired) {
          unresolved.add('${r.label}: em falta');
        } else if (r.state == ExportState.conflict) {
          unresolved.add('${r.label}: em conflito');
        }
      }
    }
    for (final c in coverages) {
      if (c.state == ExportState.missing) {
        unresolved.add('${c.readLabel ?? c.name}: cobertura por associar');
      }
    }
    final count = s.status?.unresolvedCount ?? unresolved.length;

    return ExportContent._(
      title: 'Ficha de ${d.typeName}',
      typeName: d.typeName,
      officeName: d.officeName,
      sections: sections,
      documents: _documents(s, fields, reviews),
      hasReviews: reviews != null,
      unresolved: unresolved,
      unresolvedCount: count < unresolved.length ? unresolved.length : count,
      coverages: coverages,
    );
  }
}

ExportRow _rowFor(FormFieldRow f, String block, Map<String, String> fileNames) {
  final isApolice = f.fieldKey.startsWith('apolice.');
  ExportRow row({
    required ExportState state,
    String? raw,
    String origin = '',
    String? note,
  }) => ExportRow(
    block: block,
    label: f.label,
    state: state,
    validator: f.validator,
    raw: raw,
    origin: origin,
    note: note,
    isApolice: isApolice,
    isRequired: f.required,
  );

  if (f.inConflict) {
    return row(
      state: ExportState.conflict,
      note:
          'Os documentos não dizem o mesmo: '
          '${[for (final c in f.conflictOptions) displayValue(f.validator, c.value)].join(' ou ')}.',
    );
  }
  if (!f.hasValue) {
    if (f.required) return row(state: ExportState.missing);
    return row(state: ExportState.empty);
  }
  if (f.valueValid == false) {
    // Guardado mas conta como em falta (3.6): não sai como valor.
    return row(
      state: f.required ? ExportState.missing : ExportState.empty,
      note: 'Valor guardado inválido: ${f.value}',
    );
  }
  return row(
    state: f.isConfirmed ? ExportState.confirmed : ExportState.toConfirm,
    raw: f.value,
    origin: _origin(f, fileNames),
  );
}

String _origin(FormFieldRow f, Map<String, String> fileNames) {
  switch (f.origin) {
    case FieldOrigin.documento:
      final doc =
          _docTypeLabel(f.sourceDocType) ??
          fileNames[f.sourceFileId] ??
          'documento';
      final page = f.sourcePage != null ? ', p. ${f.sourcePage}' : '';
      final label = f.sourceLabel != null ? ', como «${f.sourceLabel}»' : '';
      return 'Lido de $doc$page$label';
    case FieldOrigin.cliente:
      return 'Escrito pelo cliente';
    case FieldOrigin.mediador:
      return f.chosen ? 'Escolhido pelo mediador' : 'Editado pelo mediador';
    case FieldOrigin.ia:
      return 'Sugerido pela IA';
    case null:
      return '';
  }
}

String? _docTypeLabel(String? code) => switch (code) {
  'cc' => 'Cartão de Cidadão',
  'cc_frente' => 'Cartão de Cidadão (frente)',
  'cc_verso' => 'Cartão de Cidadão (verso)',
  'carta' => 'Carta de condução',
  'carta_frente' => 'Carta de condução (frente)',
  'carta_verso' => 'Carta de condução (verso)',
  'dua' => 'Certificado de matrícula',
  'condicoes_particulares' => 'Condições particulares',
  'caderneta_predial' => 'Caderneta predial',
  'sinistralidade' => 'Declaração de sinistralidade',
  'domicilio_fiscal' => 'Domicílio fiscal',
  _ => null,
};

List<ExportCoverage> _coverages(FormSnapshot s, String typeCode) {
  final canon = {
    for (final c in canonicalCoverages[typeCode] ?? const <CanonicalCoverage>[])
      c.key: c.label,
  };
  final out = <ExportCoverage>[];
  for (final c in s.coverages) {
    if (c.status == CoverageStatus.ignorada) continue;
    final recognized = c.canonicalKey != null;
    final name = !recognized
        ? 'Não reconhecida'
        : (canon[c.canonicalKey] ?? _prettyKey(c.canonicalKey!));
    final origin = switch (c.origin) {
      FieldOrigin.documento =>
        'Lido de Condições particulares'
            '${c.page != null ? ', p. ${c.page}' : ''}',
      FieldOrigin.mediador =>
        recognized && c.readLabel != null
            ? 'Associado pelo mediador'
            : 'Escrito pelo mediador',
      FieldOrigin.cliente => 'Escrito pelo cliente',
      FieldOrigin.ia => 'Sugerido pela IA',
    };
    out.add(
      ExportCoverage(
        name: name,
        readLabel: c.readLabel,
        capital: c.capital,
        franchise: c.franchise,
        origin: origin,
        state: !recognized
            ? ExportState.missing
            : c.status == CoverageStatus.confirmado
            ? ExportState.confirmed
            : ExportState.toConfirm,
      ),
    );
  }
  return out;
}

String _prettyKey(String k) {
  final t = k.replaceAll('_', ' ');
  return t.isEmpty ? k : '${t[0].toUpperCase()}${t.substring(1)}';
}

List<ExportDocument> _documents(
  FormSnapshot s,
  List<FormFieldRow> fields,
  Map<String, ExportReview>? reviews,
) {
  final out = <ExportDocument>[];
  final rows = [...s.documents]
    ..sort((a, b) => a.position.compareTo(b.position));
  for (final r in rows) {
    final isData = r.itemKind == ItemKind.data;
    final files = [
      for (final f in r.visibleFiles) f.name ?? 'Removido pelo cliente',
    ];
    DateTime? received;
    if (isData) {
      received = r.textUpdatedAt;
    } else {
      for (final f in r.visibleFiles) {
        if (received == null || f.addedAt.isAfter(received)) {
          received = f.addedAt;
        }
      }
    }
    final fileIds = {for (final f in r.files) f.fileId};
    final read = {
      for (final f in fields)
        if (f.isRead && fileIds.contains(f.sourceFileId)) f.fieldKey,
    }.length;
    final copied = fields.any(
      (f) =>
          f.origin == FieldOrigin.cliente &&
          r.requestItemId != null &&
          f.sourceItemId == r.requestItemId,
    );
    final reading = isData
        ? (copied ? 'Copiado para a ficha' : '')
        : read > 0
        ? 'Lido · $read ${read == 1 ? 'campo' : 'campos'}'
        : (files.isEmpty ? '' : 'Não lido automaticamente');
    out.add(
      ExportDocument(
        item: r.isConditions
            ? 'Condições particulares da apólice atual'
            : (r.label ?? ''),
        nature: isData ? 'Dado' : 'Documento',
        files: files,
        received: received,
        state:
            _reviewState(r, reviews) ??
            switch (r.state) {
              ItemResponseState.toAnswer => 'Sem resposta',
              ItemResponseState.answered => 'Respondido',
              ItemResponseState.covered =>
                'Coberto pelas condições particulares',
              ItemResponseState.removedByClient => 'Removido pelo cliente',
            },
        reading: reading,
      ),
    );
  }
  return out;
}

/// Valor como se escreve nos portais: euros "185 000,00 €" (espaços não
/// separáveis), datas dd/mm/aaaa, sim/não, o resto tal como está.
String displayValue(String? validator, String raw) {
  switch (validator) {
    case 'euro':
      return formatEuro(raw);
    case 'sim_nao':
      return raw == 'sim'
          ? 'Sim'
          : raw == 'nao'
          ? 'Não'
          : raw;
  }
  return raw;
}

/// '185000,00' ou '185000' -> '185 000,00 €'. Texto não numérico fica igual.
String formatEuro(String raw) {
  final m = RegExp(r'^([0-9]{1,12})(?:,([0-9]{1,2}))?$').firstMatch(raw);
  if (m == null) return raw;
  final int = m[1]!;
  final buf = StringBuffer();
  for (var i = 0; i < int.length; i++) {
    if (i > 0 && (int.length - i) % 3 == 0) buf.write('\u00A0');
    buf.write(int[i]);
  }
  final cents = (m[2] ?? '').padRight(2, '0');
  return '$buf,$cents\u00A0€';
}

/// Texto que um leitor de folhas de cálculo trataria como fórmula (5.5).
bool looksLikeFormula(String v) => v.isNotEmpty && '=+-@\t\r'.contains(v[0]);

/// "automovel-2026-11-30.pdf": tipo + data, sem dados pessoais (5.1).
String exportFileName(RequestDetail d, DateTime now, String ext) {
  final slug = _slug(d.typeCode.isNotEmpty ? d.typeCode : d.typeName);
  final l = now.toLocal();
  return '${slug.isEmpty ? 'ficha' : slug}-${l.year}-${two(l.month)}-${two(l.day)}.$ext';
}

String _slug(String s) {
  const from = 'áàâãäçéèêëíìîïñóòôõöúùûüý';
  const to = 'aaaaaceeeeiiiinooooouuuuy';
  final b = StringBuffer();
  for (final c in s.toLowerCase().split('')) {
    final i = from.indexOf(c);
    b.write(i >= 0 ? to[i] : c);
  }
  return b
      .toString()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
}

/// Decisão do mediador para o item; "Coberto..." não se revê.
String? _reviewState(ResponseRow r, Map<String, ExportReview>? reviews) {
  if (reviews == null) return null;
  if (r.state == ItemResponseState.covered) {
    return 'Coberto pelas condições particulares';
  }
  final id = r.requestItemId;
  return id == null ? null : reviews[id]?.label;
}
