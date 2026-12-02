// Página "Regras de leitura" (004a, D9) e telefone do mediador (D6).

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/form_models.dart';
import '../domain/review_failure.dart';
import '../domain/review_repository.dart';

enum RulesLoad { loading, ready, error }

/// Regras do escritório agrupadas por seguradora e tipo, com "Apagar".
class InsurerRulesController extends ChangeNotifier {
  InsurerRulesController(this._repo, this._connectivity);

  final InsurerRulesRepository _repo;
  final AppConnectivity _connectivity;

  RulesLoad _load = RulesLoad.loading;
  List<OfficeRule> _rules = const [];
  final Set<String> _deleting = {};
  final Map<String, ReviewFailure> _failures = {};
  bool _disposed = false;

  RulesLoad get load => _load;
  List<OfficeRule> get rules => _rules;

  /// "Ainda não há regras".
  bool get isEmpty => _load == RulesLoad.ready && _rules.isEmpty;
  bool isDeleting(String ruleId) => _deleting.contains(ruleId);
  ReviewFailure? failureOf(String ruleId) => _failures[ruleId];

  /// Seguradora → tipo de seguro → regras (pela data).
  Map<String, Map<String, List<OfficeRule>>> get grouped {
    final out = <String, Map<String, List<OfficeRule>>>{};
    for (final r in _rules) {
      ((out[r.insurerKey] ??= {})[r.insuranceTypeCode] ??= []).add(r);
    }
    return out;
  }

  Future<void> start() async {
    if (_rules.isEmpty) {
      _load = RulesLoad.loading;
      _emit();
    }
    try {
      _rules = await _repo.list();
      _connectivity.reportReachable();
      _load = RulesLoad.ready;
    } on ReviewFailure catch (f) {
      if (f.kind == ReviewFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      if (_rules.isEmpty) _load = RulesLoad.error;
    }
    _emit();
  }

  /// "Apagar" depois de "Apagar esta regra?". `null` = apagada.
  Future<ReviewFailure?> delete(String ruleId) async {
    if (!_connectivity.online) {
      return const ReviewFailure(ReviewFailureKind.network);
    }
    if (!_deleting.add(ruleId)) return null;
    _failures.remove(ruleId);
    _emit();
    try {
      await _repo.delete(ruleId);
      _rules = [
        for (final r in _rules)
          if (r.ruleId != ruleId) r,
      ];
      return null;
    } on ReviewFailure catch (f) {
      if (f.kind == ReviewFailureKind.ruleNotFound) {
        _rules = [
          for (final r in _rules)
            if (r.ruleId != ruleId) r,
        ];
        return null;
      }
      if (f.kind == ReviewFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _failures[ruleId] = f;
      return f;
    } finally {
      _deleting.remove(ruleId);
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Telefone do mediador para "Fale com o seu mediador" (D6; opcional).
class MediatorPhoneController extends ChangeNotifier {
  MediatorPhoneController(this._repo, this._connectivity);

  final MediatorProfileRepository _repo;
  final AppConnectivity _connectivity;

  String? _phone;
  bool _loaded = false;
  bool _saving = false;
  ReviewFailure? _failure;
  bool _disposed = false;

  String? get phone => _phone;
  bool get loaded => _loaded;
  bool get saving => _saving;

  /// `invalid_phone`: "O telefone não é válido."
  ReviewFailure? get failure => _failure;

  Future<void> start() async {
    try {
      _phone = await _repo.myPhone();
      _loaded = true;
    } on ReviewFailure catch (f) {
      if (f.kind == ReviewFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
    _emit();
  }

  /// Guarda (vazio apaga). `null` = guardado.
  Future<ReviewFailure?> save(String phone) async {
    if (_saving) return null;
    if (!_connectivity.online) {
      return const ReviewFailure(ReviewFailureKind.network);
    }
    _saving = true;
    _failure = null;
    _emit();
    try {
      _phone = await _repo.setMyPhone(phone.replaceAll(RegExp(r'\s'), ''));
      return null;
    } on ReviewFailure catch (f) {
      if (f.kind == ReviewFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _failure = f;
      return f;
    } finally {
      _saving = false;
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
