import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'offers_handoff.dart';

/// Carga do resumo do mediador.
enum PublicSummaryLoad {
  /// Skeleton da folha.
  loading,

  /// A folha + "O que o escritório não vê" (só leitura na 006a).
  ready,

  /// "Este pedido já não está disponível" / "Veja os pedidos públicos
  /// abertos nos seus tipos e distritos." + "Ver pedidos públicos". Todos os
  /// casos sem permissão, sem distinguir.
  unavailable,

  /// "Atingiu o limite de consultas. Tente daqui a pouco." Ver
  /// [PublicRequestSummaryController.retryAt].
  readLimited,

  /// Falha de rede ou outra: "Tentar de novo".
  error,
}

/// Estado do resumo de um pedido público para o mediador (006a, ecrã 8).
/// Cada leitura conta para o limite por hora do escritório: só lê ao abrir
/// e em "Tentar de novo".
///
/// 006b (ecrã 13), com `offers` e `offersHandoff`: "A sua oferta"
/// (`get_my_office_offer`, não conta para o limite), o resumo lido guardado
/// para "Dar oferta", a oferta acabada de enviar com o realce (sem ler o
/// resumo outra vez) e o estado depois de "Bloquear este cliente".
class PublicRequestSummaryController extends ChangeNotifier {
  PublicRequestSummaryController(
    this._repo,
    this._connectivity, {
    required this.publicRequestId,
    DateTime Function()? now,
    this._offers,
    OffersHandoff? offersHandoff,
  }) : _now = now ?? DateTime.now,
       _handoff = offersHandoff {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
    _handoff?.addListener(_onHandoff);
  }

  final OfficePublicRequestsRepository _repo;
  final AppConnectivity _connectivity;
  final String publicRequestId;
  final DateTime Function() _now;
  final OfficeOffersRepository? _offers;
  final OffersHandoff? _handoff;

  // ---- 006b: a sua oferta e bloquear ----------------------------------------

  OfficeOffer? _myOffer;
  bool _myOfferLoaded = false;
  bool _justSent = false;
  bool _blocked = false;

  /// "A sua oferta" (nula: ainda não deu, ou não carregou).
  OfficeOffer? get myOffer => _myOffer;

  /// A leitura da sua oferta respondeu (antes disso, skeleton do grupo).
  bool get myOfferLoaded => _myOfferLoaded;

  /// Acabou de enviar ou alterar: a folha entra com o fundo `realce` que
  /// desvanece, uma vez ([consumeJustSent]).
  bool get justSent => _justSent;

  void consumeJustSent() => _justSent = false;

  /// Bloqueou quem publicou: "Este pedido já não está disponível" com o
  /// apoio "Bloqueou quem publicou este pedido. Pode desbloquear em
  /// Clientes."
  bool get blocked => _blocked;

  /// "Dar oferta" ativo: o resumo está à vista, ainda não deu oferta, e há
  /// ligação (offline: desativado "Sem ligação. Pode dar a oferta quando a
  /// ligação voltar.").
  bool get canGiveOffer =>
      _load == PublicSummaryLoad.ready &&
      _myOfferLoaded &&
      _myOffer == null &&
      _connectivity.online;

  /// "Alterar a oferta" existe (ainda não alterada, pedido aberto).
  bool get canEditOffer => _myOffer?.canEdit ?? false;

  /// Depois de "Bloquear" confirmado pelo servidor.
  void markBlocked() {
    _blocked = true;
    _request = null;
    _myOffer = null;
    _load = PublicSummaryLoad.unavailable;
    _emit();
  }

  Future<void> _loadMyOffer() async {
    final offers = _offers;
    if (offers == null) return;
    final sent = _handoff?.takeOfferSent(publicRequestId);
    if (sent != null) {
      _myOffer = sent;
      _myOfferLoaded = true;
      _justSent = true;
      return;
    }
    try {
      _myOffer = await offers.myOffer(publicRequestId);
      _myOfferLoaded = true;
    } on OfferFailure catch (f) {
      if (f.kind == OfferFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
    }
  }

  void _onHandoff() {
    final sent = _handoff?.takeOfferSent(publicRequestId);
    if (sent == null) return;
    _myOffer = sent;
    _myOfferLoaded = true;
    _justSent = true;
    _emit();
  }

  bool _disposed = false;
  late bool _wasOnline;

  PublicSummaryLoad _load = PublicSummaryLoad.loading;
  MediatorPublicRequest? _request;
  DateTime? _retryAt;
  DateTime? _loadedAt;

  PublicSummaryLoad get load => _load;
  MediatorPublicRequest? get request => _request;
  DateTime? get retryAt => _retryAt;

  /// Hora da leitura (faixa offline igual à da lista).
  DateTime? get loadedAt => _loadedAt;
  bool get online => _connectivity.online;

  Future<void> start() => reload();

  /// Lê o resumo (também "Tentar de novo").
  Future<void> reload() async {
    _load = PublicSummaryLoad.loading;
    _emit();
    try {
      final out = await _repo.summary(publicRequestId);
      _connectivity.reportReachable();
      _loadedAt = _now();
      switch (out) {
        case MediatorPublicSummaryFound(:final request):
          _request = request;
          _handoff?.rememberSummary(request);
          await _loadMyOffer();
          _load = PublicSummaryLoad.ready;
        case MediatorPublicSummaryUnavailable():
          _request = null;
          _load = PublicSummaryLoad.unavailable;
        case MediatorPublicSummaryReadLimited(:final retryAt):
          _retryAt = retryAt;
          _load = PublicSummaryLoad.readLimited;
      }
    } on PublicRequestFailure catch (f) {
      if (f.kind == PublicRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      // Com o resumo já à vista fica o que estava (com a faixa offline).
      if (_request == null) {
        _load = PublicSummaryLoad.error;
      } else {
        _load = PublicSummaryLoad.ready;
      }
    }
    _emit();
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == PublicSummaryLoad.error) {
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
    _handoff?.removeListener(_onHandoff);
    super.dispose();
  }
}
