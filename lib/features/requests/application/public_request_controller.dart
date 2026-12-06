import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'public_requests_handoff.dart';

/// Carga do ecrã "Pedido público" do cliente.
enum PublicRequestLoad {
  /// Skeleton (cabeça, secção, folha).
  loading,

  ready,

  /// "Pedido não encontrado" / "Este pedido não existe ou não é seu. Veja os
  /// seus pedidos na página inicial." + "Ver os meus pedidos".
  notFound,

  /// "Não foi possível abrir este pedido. Tente de novo." + "Tentar de
  /// novo".
  error,
}

/// "Cancelar o pedido".
enum PublicCancelPhase {
  idle,

  /// `ConfirmSheet` aberta (com [PublicRequestController.cancelError]
  /// dentro, se a última tentativa falhou).
  confirming,

  /// "A cancelar…" com "Manter o pedido" desativado.
  cancelling,
}

/// Erro dentro da confirmação de cancelar.
enum PublicCancelError {
  /// "Não foi possível cancelar. O pedido continua publicado. Tente de
  /// novo."
  failed,

  /// O pedido já não estava à espera (o prazo passou entretanto): o pedido
  /// foi relido e a folha fecha; o estado novo está à vista.
  closed,
}

/// Estado do ecrã "Pedido público" do cliente (006a, ecrã 5): ler, o aviso
/// "Pedido publicado." uma vez, e cancelar (idempotente, só com o servidor).
class PublicRequestController extends ChangeNotifier {
  PublicRequestController(
    this._repo,
    this._connectivity,
    this._handoff, {
    required this.publicRequestId,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final PublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final PublicRequestsHandoff _handoff;
  final DateTime Function() _now;
  final String publicRequestId;

  bool _disposed = false;
  late bool _wasOnline;

  PublicRequestLoad _load = PublicRequestLoad.loading;
  MyPublicRequestDetail? _detail;
  DateTime? _loadedAt;
  PublicRequestPublished? _published;

  PublicRequestLoad get load => _load;
  MyPublicRequestDetail? get detail => _detail;

  /// Hora da última leitura ("Está a ver o pedido carregado às {hora}").
  DateTime? get loadedAt => _loadedAt;

  bool get online => _connectivity.online;

  /// Acabou de publicar: `InlineNotice` "Pedido publicado." (uma vez por
  /// publicação; nulo noutras entradas).
  PublicRequestPublished? get published => _published;

  // ---- Cancelar -------------------------------------------------------------

  PublicCancelPhase _phase = PublicCancelPhase.idle;
  PublicCancelError? _cancelError;

  PublicCancelPhase get cancelPhase => _phase;
  PublicCancelError? get cancelError => _cancelError;

  /// O bloco "Cancelar o pedido" existe (006b: até à escolha, com ou sem
  /// ofertas).
  bool get showCancel => _detail != null && _detail!.request.phase.canCancel;

  /// "Cancelar o pedido" ativo (offline: desativado com "Sem ligação. Pode
  /// cancelar quando a ligação voltar.").
  bool get canCancel =>
      showCancel && _connectivity.online && _phase == PublicCancelPhase.idle;

  // ---- Ações ----------------------------------------------------------------

  Future<void> start() async {
    _published = _handoff.takePublished(publicRequestId);
    await reload();
  }

  /// Lê (ou relê) o pedido. [silent]: sem voltar ao skeleton.
  Future<void> reload({bool silent = false}) async {
    if (!silent || _detail == null) {
      _load = PublicRequestLoad.loading;
      _emit();
    }
    try {
      final d = await _repo.mineById(publicRequestId);
      _connectivity.reportReachable();
      _loadedAt = _now();
      _detail = d;
      _load = d == null ? PublicRequestLoad.notFound : PublicRequestLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      // Com o pedido já à vista, fica o que estava (com a faixa offline).
      if (_detail == null) _load = PublicRequestLoad.error;
    }
    _emit();
  }

  /// "Cancelar o pedido": abre a confirmação.
  bool openCancel() {
    if (!canCancel) return false;
    _cancelError = null;
    _phase = PublicCancelPhase.confirming;
    _emit();
    return true;
  }

  /// "Manter o pedido" (nunca enquanto cancela).
  void dismissCancel() {
    if (_phase != PublicCancelPhase.confirming) return;
    _phase = PublicCancelPhase.idle;
    _cancelError = null;
    _emit();
  }

  /// "Cancelar o pedido" dentro da confirmação. `true` = cancelado (a folha
  /// fecha e o estado passa a "Cancelado por si a {data}"). Um toque
  /// enquanto cancela não faz nada.
  Future<bool> confirmCancel() async {
    if (_phase != PublicCancelPhase.confirming) return false;
    if (!_connectivity.online) {
      _cancelError = PublicCancelError.failed;
      _emit();
      return false;
    }
    _phase = PublicCancelPhase.cancelling;
    _cancelError = null;
    _emit();
    try {
      await _repo.cancel(publicRequestId);
      _connectivity.reportReachable();
    } on PublicRequestFailure catch (f) {
      _report(f);
      if (f.kind == PublicRequestFailureKind.requestClosed ||
          f.kind == PublicRequestFailureKind.notFound) {
        // Já não está à espera (ou já não é seu): mostra o estado real.
        _phase = PublicCancelPhase.idle;
        _cancelError = PublicCancelError.closed;
        await reload(silent: true);
        return false;
      }
      _phase = PublicCancelPhase.confirming;
      _cancelError = PublicCancelError.failed;
      _emit();
      return false;
    }
    _phase = PublicCancelPhase.idle;
    _published = null;
    await reload(silent: true);
    return true;
  }

  // ---- Auxiliares -----------------------------------------------------------

  void _report(PublicRequestFailure f) {
    if (f.kind == PublicRequestFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == PublicRequestLoad.error) {
      unawaited(reload());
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
