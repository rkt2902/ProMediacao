import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../insurances/domain/insurance_models.dart';
import '../../insurances/domain/insurances_repository.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';

/// O que "Novo pedido" mostra (decisão do gate: a escolha do caminho numa
/// página própria, também para quem só tem acessos retirados ou pendentes).
enum NewRequestChoice {
  /// Skeleton por caminho.
  loading,

  /// Os escritórios não carregaram: o erro da 005a + "Tentar de novo".
  error,

  /// Tem (ou teve) escritórios: os dois caminhos. O caminho A leva ao Novo
  /// pedido da 005a (com acesso retirado ou pendente e nenhum ativo, ao
  /// estado "sem escritórios" dela).
  choose,

  /// Nunca partilhou dados com nenhum escritório: esta página não existe; a
  /// página vai logo para o formulário do pedido público
  /// (`AppRoutes.clientPublicRequestFormFor()`, com `go`, sem `via`; 008:
  /// com o tipo e o seguro).
  publicOnly,

  /// 008: o tipo do seguro não tem pedido público e há escritórios: só o
  /// caminho "A escritórios com acesso…" e "O pedido público ainda só
  /// existe para {tipos}." (5.1).
  accessOnly,

  /// 008: o tipo do seguro não tem pedido público e não há nenhum
  /// escritório: "Para {tipo}, precisa de dar acesso a um escritório
  /// primeiro." + "Voltar ao seguro" (5.1).
  noOffice,
}

/// Estado da página "Novo pedido: escolher o caminho" (006a, ecrã 2). Sem
/// ligação os dois caminhos abrem na mesma (só o carregamento falha).
///
/// 008: com [typeCode] (aberta a partir de um seguro, 5.1) lê também o tipo
/// em `get_client_insurance_options` para saber se tem pedido público. O
/// tipo só pré-escolhe: os caminhos levam-no ao Novo pedido da 005a e ao
/// formulário do pedido público, que aplicam os limites de sempre (5.3).
/// Um tipo que não existe (ou já não está ativo) é ignorado: a página é a
/// da 006a.
class NewRequestChoiceController extends ChangeNotifier {
  NewRequestChoiceController(
    this._repo,
    this._connectivity, {
    this.typeCode,
    this._insurances,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final ClientRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final InsurancesRepository? _insurances;

  /// 008: tipo pedido (`?tipo=`); nulo = escolha da 006a.
  final String? typeCode;

  InsuranceTypeOption? _type;
  List<InsuranceTypeOption> _publicTypes = const [];

  /// 008: o tipo do seguro, já escolhido (nulo antes de ler, sem `?tipo=` ou
  /// com um tipo que não existe).
  InsuranceTypeOption? get type => _type;

  /// 008: o tipo tem pedido público (os dois caminhos).
  bool get typeHasPublicRequest => _type?.publicRequest ?? true;

  /// 008: "Automóvel e Multirriscos Habitação" (os tipos com pedido
  /// público, pela ordem do catálogo).
  List<String> get publicTypeNames => [for (final t in _publicTypes) t.label];

  bool _disposed = false;
  late bool _wasOnline;

  NewRequestChoice _state = NewRequestChoice.loading;
  List<RequestableOffice> _offices = const [];

  NewRequestChoice get state => _state;

  /// Todos os escritórios do cliente (ativos, pendentes, retirados).
  List<RequestableOffice> get offices => _offices;

  /// "Quem vê: {nomes}" do caminho A: os escritórios com acesso ativo.
  List<String> get activeOfficeNames => [
    for (final o in _offices)
      if (o.selectable) o.officeName,
  ];

  /// Nenhum ativo (só retirados ou pendentes): o caminho A leva ao estado
  /// "sem escritórios" da 005a.
  bool get hasNoActiveOffice =>
      (_state == NewRequestChoice.choose ||
          _state == NewRequestChoice.accessOnly) &&
      activeOfficeNames.isEmpty;

  Future<void> start() => load();

  /// Lê os escritórios (também "Tentar de novo").
  Future<void> load() async {
    _state = NewRequestChoice.loading;
    _emit();
    try {
      final results = await Future.wait<Object?>([
        _repo.offices(),
        _readType(),
      ]);
      _offices = results[0]! as List<RequestableOffice>;
      _connectivity.reportReachable();
      final onlyAccess = !typeHasPublicRequest;
      _state = _offices.isEmpty
          ? (onlyAccess
                ? NewRequestChoice.noOffice
                : NewRequestChoice.publicOnly)
          : (onlyAccess
                ? NewRequestChoice.accessOnly
                : NewRequestChoice.choose);
    } on ClientRequestFailure catch (f) {
      if (f.kind == ClientRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _state = NewRequestChoice.error;
    } on InsuranceFailure catch (f) {
      if (f.kind == InsuranceFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _state = NewRequestChoice.error;
    }
    _emit();
  }

  /// 008: o tipo pedido e os tipos com pedido público.
  Future<void> _readType() async {
    final code = typeCode;
    final repo = _insurances;
    if (code == null || repo == null || _type != null) return;
    final options = await repo.options();
    _type = options.type(code);
    _publicTypes = options.publicTypes;
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _state == NewRequestChoice.error) {
      unawaited(load());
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
