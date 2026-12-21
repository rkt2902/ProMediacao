import 'dart:async';

import 'package:promediacao/features/insurances/domain/insurance_models.dart';
import 'package:promediacao/features/insurances/domain/insurances_repository.dart';

/// "Os meus seguros" em memória (para os testes da F1 e para os ecrãs e
/// goldens da F2). Imita o servidor do `04-contract.md`:
///
/// - hoje fixo ([today], dias de Lisboa) e `days_left` / `needs_update`
///   calculados a partir dele; a lista na ordem do servidor (2.2);
/// - seguros de outro cliente ([othersIds]) e inexistentes dão `not_found`
///   (3.4), também em editar e apagar, antes de validar;
/// - criar: a mesma chave com o mesmo conteúdo devolve o mesmo seguro com
///   `replayed` (mesmo no limite); com outro conteúdo,
///   `idempotency_key_reused`; o 31.º dá `insurance_limit`;
/// - a data fora de hoje − 1 ano / hoje + 2 anos dá `invalid_input`
///   (`renewal_date`), exceto numa edição que não muda a data.
class FakeInsurancesRepository implements InsurancesRepository {
  FakeInsurancesRepository({
    DateTime? today,
    List<ClientInsurance>? items,
    this.max = 30,
  }) : today = today ?? DateTime(2026, 12, 16) {
    for (final i in items ?? const <ClientInsurance>[]) {
      _rows[i.id] = _Row.fromInsurance(i);
    }
  }

  DateTime today;
  final int max;

  /// Ids de seguros que existem mas são de outro cliente.
  final Set<String> othersIds = {'seguro-de-outro'};

  final Map<String, _Row> _rows = {};
  final Map<String, (String, String)> _keys = {};
  int _next = 0;

  /// Falha a lançar na próxima chamada de cada método (só uma vez):
  /// `options`, `list`, `get`, `create`, `update`, `delete`, `find`.
  final Map<String, InsuranceFailure> failNext = {};

  /// Se não nulo, `create`, `update` e `delete` esperam por ele.
  Completer<void>? gate;

  final List<String> calls = [];
  final List<String> createKeys = [];

  static const types = [
    InsuranceTypeOption(
      code: 'automovel',
      label: 'Automóvel',
      publicRequest: true,
    ),
    InsuranceTypeOption(
      code: 'multirriscos_habitacao',
      label: 'Multirriscos Habitação',
      publicRequest: true,
    ),
    InsuranceTypeOption(code: 'saude', label: 'Saúde'),
    InsuranceTypeOption(code: 'pets', label: 'Pets'),
    InsuranceTypeOption(code: 'vida', label: 'Vida'),
    InsuranceTypeOption(
      code: 'acidentes_trabalho',
      label: 'Acidentes de Trabalho (prémio variável)',
    ),
  ];

  static const insurers = [
    InsurerOption(code: 'fidelidade', label: 'Fidelidade'),
    InsurerOption(code: 'ageas', label: 'Ageas'),
    InsurerOption(code: 'allianz', label: 'Allianz'),
    InsurerOption(code: 'medis', label: 'Médis'),
    InsurerOption(code: otherInsurerCode, label: 'Outra'),
  ];

  int get count => _rows.length;

  /// Um seguro de exemplo, com `days_left` a partir de [today].
  ClientInsurance sample({
    String? id,
    String typeCode = 'automovel',
    String insurer = 'fidelidade',
    String? insurerOther,
    required DateTime renewal,
    int? premiumCents,
    String? note,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    final row = _Row(
      createdAt: createdAt,
      updatedAt: updatedAt,
      id: id ?? 'seguro-${++_next}',
      typeCode: typeCode,
      insurer: insurer,
      insurerOther: insurer == otherInsurerCode ? insurerOther : null,
      renewal: renewal,
      premiumCents: premiumCents,
      note: note,
    );
    _rows[row.id] = row;
    return _out(row);
  }

  void _check(String method) {
    calls.add(method);
    final f = failNext.remove(method);
    if (f != null) throw f;
  }

  @override
  Future<InsuranceOptions> options() async {
    _check('options');
    return InsuranceOptions(
      types: types,
      insurers: insurers,
      today: today,
      renewalMin: DateTime(today.year - 1, today.month, today.day),
      renewalMax: DateTime(today.year + 2, today.month, today.day),
      maxInsurances: max,
      insurancesCount: _rows.length,
    );
  }

  @override
  Future<List<ClientInsurance>> list() async {
    _check('list');
    return _sorted();
  }

  @override
  Future<ClientInsurance> get(String id) async {
    _check('get');
    final row = _rows[id];
    if (row == null) throw _notFound;
    return _out(row);
  }

  @override
  Future<InsuranceSaveResult> create({
    required String idempotencyKey,
    required InsuranceInput input,
  }) async {
    createKeys.add(idempotencyKey);
    _check('create');
    await gate?.future;
    _validate(input, null);
    final previous = _keys[idempotencyKey];
    if (previous != null) {
      if (previous.$2 != input.fingerprint) {
        throw const InsuranceFailure(InsuranceFailureKind.keyReused);
      }
      final row = _rows[previous.$1];
      if (row != null) return InsuranceSaveResult(_out(row), replayed: true);
    }
    if (_rows.length >= max) {
      throw InsuranceFailure(InsuranceFailureKind.limit, limit: max);
    }
    final row = _Row.fromInput('seguro-${++_next}', input);
    _rows[row.id] = row;
    _keys[idempotencyKey] = (row.id, input.fingerprint);
    return InsuranceSaveResult(_out(row));
  }

  @override
  Future<InsuranceSaveResult> update(String id, InsuranceInput input) async {
    _check('update');
    await gate?.future;
    final old = _rows[id];
    if (old == null) throw _notFound;
    _validate(input, old);
    final row = _Row.fromInput(id, input);
    _rows[id] = row;
    return InsuranceSaveResult(
      _out(row),
      dateChanged: row.renewal != old.renewal,
    );
  }

  @override
  Future<InsuranceDeleteResult> delete(String id) async {
    _check('delete');
    await gate?.future;
    if (_rows.remove(id) == null) throw _notFound;
    return InsuranceDeleteResult(id: id);
  }

  @override
  Future<List<ClientInsurance>> find({
    required String typeCode,
    String? insurer,
    String? insurerOther,
  }) async {
    _check('find');
    String norm(String? v) => (v ?? '').trim().toLowerCase();
    return [
      for (final i in _sorted())
        if (i.typeCode == typeCode &&
            (insurer == null ||
                (i.insurer == insurer &&
                    (insurer != otherInsurerCode ||
                        norm(insurerOther).isEmpty ||
                        norm(i.insurerOther) == norm(insurerOther)))))
          i,
    ];
  }

  static const _notFound = InsuranceFailure(InsuranceFailureKind.notFound);

  void _validate(InsuranceInput input, _Row? old) {
    if (old?.typeCode != input.typeCode &&
        !types.any((t) => t.code == input.typeCode)) {
      throw const InsuranceFailure(
        InsuranceFailureKind.invalidInput,
        field: InsuranceField.type,
      );
    }
    final min = DateTime(today.year - 1, today.month, today.day);
    final max = DateTime(today.year + 2, today.month, today.day);
    final d = input.renewalDate;
    if (old?.renewal != d && (d.isBefore(min) || d.isAfter(max))) {
      throw const InsuranceFailure(
        InsuranceFailureKind.invalidInput,
        field: InsuranceField.renewalDate,
      );
    }
  }

  List<ClientInsurance> _sorted() =>
      [for (final r in _rows.values) _out(r)]..sort(ClientInsurance.compare);

  ClientInsurance _out(_Row r) {
    final days = DateTime.utc(
      r.renewal.year,
      r.renewal.month,
      r.renewal.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
    String label(String code) => insurers
        .firstWhere(
          (i) => i.code == code,
          orElse: () => InsurerOption(code: code, label: code),
        )
        .label;
    return ClientInsurance(
      id: r.id,
      typeCode: r.typeCode,
      typeName: types
          .firstWhere(
            (t) => t.code == r.typeCode,
            orElse: () =>
                InsuranceTypeOption(code: r.typeCode, label: r.typeCode),
          )
          .label,
      insurer: r.insurer,
      insurerLabel: r.insurer == otherInsurerCode
          ? (r.insurerOther ?? 'Outra')
          : label(r.insurer),
      insurerOther: r.insurerOther,
      renewalDate: r.renewal,
      daysLeft: days,
      needsUpdate: days < 0,
      annualPremiumCents: r.premiumCents,
      note: r.note,
      createdAt: r.createdAt,
      updatedAt: r.updatedAt,
    );
  }
}

class _Row {
  _Row({
    required this.id,
    required this.typeCode,
    required this.insurer,
    required this.renewal,
    this.insurerOther,
    this.premiumCents,
    this.note,
    this.createdAt,
    this.updatedAt,
  });

  factory _Row.fromInput(String id, InsuranceInput i) => _Row(
    id: id,
    typeCode: i.typeCode,
    insurer: i.insurer,
    insurerOther: i.insurer == otherInsurerCode ? i.insurerOther : null,
    renewal: i.renewalDate,
    premiumCents: i.annualPremiumCents,
    note: i.note,
  );

  factory _Row.fromInsurance(ClientInsurance i) => _Row(
    id: i.id,
    typeCode: i.typeCode,
    insurer: i.insurer,
    insurerOther: i.insurerOther,
    renewal: i.renewalDate,
    premiumCents: i.annualPremiumCents,
    note: i.note,
  );

  final String id;
  final String typeCode;
  final String insurer;
  final String? insurerOther;
  final DateTime renewal;
  final int? premiumCents;
  final String? note;
  final DateTime? createdAt;
  final DateTime? updatedAt;
}
