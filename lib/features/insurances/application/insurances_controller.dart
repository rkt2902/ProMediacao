import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/insurance_models.dart';
import '../domain/insurances_repository.dart';

enum InsurancesLoad { idle, loading, ready, error }

/// Aviso à chegada à lista (lido uma só vez com
/// [InsurancesController.takeNotice]).
enum InsurancesNoticeKind {
  /// O seguro aberto (URL, sino) não existe ou é de outro cliente (3.4,
  /// 4.5): "Este seguro já não existe."
  gone,

  /// Acabou de ser guardado: a linha entra com `realce` ([InsurancesNotice.id]).
  saved,

  /// Acabou de ser apagado: toast "Seguro apagado: {tipo}."
  /// ([InsurancesNotice.typeName]).
  deleted,
}

class InsurancesNotice {
  const InsurancesNotice.gone()
    : kind = InsurancesNoticeKind.gone,
      id = null,
      typeName = null;
  const InsurancesNotice.saved(String this.id)
    : kind = InsurancesNoticeKind.saved,
      typeName = null;
  const InsurancesNotice.deleted(String this.typeName)
    : kind = InsurancesNoticeKind.deleted,
      id = null;

  final InsurancesNoticeKind kind;
  final String? id;
  final String? typeName;
}

/// "Os meus seguros" do cliente (008): lista e opções. Um só por sessão (vive
/// em `AppServices.insurances`), partilhado pela lista, o detalhe, o
/// formulário e a secção em "Os meus pedidos", para o último estado lido
/// sobreviver à navegação (offline: a lista mostra-o sem editar).
///
/// - Offline ou erro depois de uma leitura: mantém [items] e liga [stale],
///   com a hora em [syncedAt].
/// - Guardar e apagar atualizam a lista logo ([applySaved], [applyDeleted]),
///   na ordem do servidor (2.2).
class InsurancesController extends ChangeNotifier {
  InsurancesController(
    this._repo,
    this._connectivity, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final InsurancesRepository _repo;
  final AppConnectivity _connectivity;
  final DateTime Function() _now;

  /// Muda em [reset]: respostas de antes (outra sessão) são ignoradas.
  int _epoch = 0;
  late bool _wasOnline;
  bool _disposed = false;

  InsurancesLoad _load = InsurancesLoad.idle;
  List<ClientInsurance> _items = const [];
  InsuranceOptions? _options;
  DateTime? _syncedAt;
  bool _stale = false;
  Future<void>? _loading;
  InsurancesNotice? _notice;

  InsurancesRepository get repository => _repo;

  InsurancesLoad get load => _load;

  /// Os seguros, na ordem da lista (2.2).
  List<ClientInsurance> get items => _items;

  /// Tipos, seguradoras e limites (nulos antes da primeira leitura).
  InsuranceOptions? get options => _options;

  /// Última leitura com sucesso ("como estavam às 10:32").
  DateTime? get syncedAt => _syncedAt;

  /// A última leitura falhou e há um estado anterior à vista.
  bool get stale => _stale;

  /// Primeira leitura a decorrer (esqueleto de 3 linhas).
  bool get isLoading => _load == InsurancesLoad.loading && _syncedAt == null;

  /// Falha sem nada lido antes: erro na página com "Tentar de novo".
  bool get isError => _load == InsurancesLoad.error && _syncedAt == null;

  /// Vazio (2.3).
  bool get isEmpty => _syncedAt != null && _items.isEmpty;

  /// Adicionar, editar e apagar só com ligação (sem gravação em fila).
  bool get canChange => _connectivity.online;

  int get maxInsurances =>
      _options?.maxInsurances ?? InsuranceOptions.defaultMaxInsurances;

  /// 30 seguros: "Adicionar seguro" desativado com a razão (1.4).
  bool get limitReached => _items.length >= maxInsurances;

  /// "Renovam nos próximos 60 dias".
  List<ClientInsurance> get soon => [
    for (final i in _items)
      if (i.renewsSoon) i,
  ];

  /// "Renovam mais tarde".
  List<ClientInsurance> get later => [
    for (final i in _items)
      if (!i.needsUpdate && !i.renewsSoon) i,
  ];

  /// "Data a atualizar" (2.2), no fim.
  List<ClientInsurance> get toUpdate => [
    for (final i in _items)
      if (i.needsUpdate) i,
  ];

  /// O próximo a renovar (secção em "Os meus pedidos").
  ClientInsurance? get next {
    for (final i in _items) {
      if (!i.needsUpdate) return i;
    }
    return null;
  }

  ClientInsurance? byId(String id) {
    for (final i in _items) {
      if (i.id == id) return i;
    }
    return null;
  }

  /// Lê se ainda não leu (ou se a última leitura falhou).
  Future<void> ensureLoaded() {
    if (_load == InsurancesLoad.ready && !_stale) return Future.value();
    return refresh();
  }

  /// Lê lista e opções (também "Tentar de novo"). Pedidos simultâneos
  /// partilham a mesma leitura.
  Future<void> refresh() => _refresh(afterReconnect: false);

  Future<void> _refresh({required bool afterReconnect}) => _loading ??= _read(
    afterReconnect: afterReconnect,
  ).whenComplete(() => _loading = null);

  /// [afterReconnect]: releitura automática porque outro pedido acabou de
  /// responder. Se esta falhar por rede, não volta a declarar "sem rede": o
  /// servidor respondeu há instantes, e declarar levaria a outro "voltou"
  /// (p. ex. o contador do sino) e a nova releitura, sem fim (BUG-5). Fica o
  /// erro com "Tentar de novo"; a próxima volta da ligação relê outra vez.
  Future<void> _read({required bool afterReconnect}) async {
    final epoch = _epoch;
    _load = InsurancesLoad.loading;
    _emit();
    try {
      final results = await Future.wait([_repo.list(), _repo.options()]);
      if (epoch != _epoch) return;
      _items = [...results[0] as List<ClientInsurance>];
      _options = results[1] as InsuranceOptions;
      _syncedAt = _now();
      _stale = false;
      _load = InsurancesLoad.ready;
      _connectivity.reportReachable();
    } on InsuranceFailure catch (f) {
      if (epoch != _epoch) return;
      if (f.kind == InsuranceFailureKind.network && !afterReconnect) {
        _connectivity.reportNetworkFailure();
      }
      _stale = _syncedAt != null;
      _load = InsurancesLoad.error;
    }
    _emit();
  }

  /// Só as opções (o formulário abre logo; as listas chegam depois).
  Future<InsuranceOptions?> ensureOptions() async {
    if (_options != null) return _options;
    final epoch = _epoch;
    try {
      final o = await _repo.options();
      if (epoch != _epoch) return null;
      _options = o;
      _connectivity.reportReachable();
      _emit();
      return o;
    } on InsuranceFailure catch (f) {
      if (f.kind == InsuranceFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      return null;
    }
  }

  /// Depois de guardar (criar ou editar): entra na lista no seu lugar e
  /// fica o aviso [InsurancesNoticeKind.saved] para o `realce`.
  void applySaved(ClientInsurance insurance) {
    final list = [
      for (final i in _items)
        if (i.id != insurance.id) i,
      insurance,
    ]..sort(ClientInsurance.compare);
    _items = list;
    _notice = InsurancesNotice.saved(insurance.id);
    _emit();
  }

  /// Depois de apagar: sai da lista e fica o toast "Seguro apagado: {tipo}."
  void applyDeleted(String id, String typeName) {
    _items = [
      for (final i in _items)
        if (i.id != id) i,
    ];
    _notice = InsurancesNotice.deleted(typeName);
    _emit();
  }

  /// O seguro aberto não existe (3.4, 4.5): sai da lista (se lá estava) e
  /// fica "Este seguro já não existe." para a lista.
  void applyGone(String id) {
    _items = [
      for (final i in _items)
        if (i.id != id) i,
    ];
    _notice = const InsurancesNotice.gone();
    _emit();
  }

  /// Lê o aviso à chegada à lista (uma só vez).
  InsurancesNotice? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  /// "Já tenho este seguro" (6.2): o primeiro do mesmo tipo e seguradora,
  /// ou nulo. Falhar (rede) devolve nulo: o formulário abre e o servidor não
  /// impede o duplicado, mas a pergunta só se faz quando se sabe a resposta.
  Future<ClientInsurance?> findExisting({
    required String typeCode,
    String? insurer,
    String? insurerOther,
  }) async {
    try {
      final found = await _repo.find(
        typeCode: typeCode,
        insurer: insurer,
        insurerOther: insurerOther,
      );
      _connectivity.reportReachable();
      return found.firstOrNull;
    } on InsuranceFailure catch (f) {
      if (f.kind == InsuranceFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      return null;
    }
  }

  /// Sessão terminada ou outra pessoa: nada do que foi lido fica.
  void reset() {
    _epoch++;
    _load = InsurancesLoad.idle;
    _items = const [];
    _options = null;
    _syncedAt = null;
    _stale = false;
    _loading = null;
    _notice = null;
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load != InsurancesLoad.idle && (_stale || isError)) {
      unawaited(_refresh(afterReconnect: true));
    } else {
      _emit();
    }
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _connectivity.removeListener(_onConnectivity);
    super.dispose();
  }
}
