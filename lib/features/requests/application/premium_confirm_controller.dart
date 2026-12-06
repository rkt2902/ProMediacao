import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/offer_models.dart';
import '../domain/offer_rules.dart';
import '../domain/offers_repository.dart';
import '../domain/public_request_models.dart';

/// Carga da secção "Confirmar o prémio".
enum PremiumLoad {
  /// Skeleton da secção.
  loading,

  /// O pedido não nasceu de uma escolha (ou sem acesso): sem as secções
  /// "Confirmar o prémio" e "Pedido público".
  none,

  ready,

  /// "Tentar de novo".
  error,
}

/// O firme face ao intervalo da oferta (ao vivo, por baixo do campo).
enum PremiumDeviation {
  /// Abaixo do mínimo da oferta.
  belowMin,

  /// "Dentro do intervalo da oferta."
  within,

  /// "{n}% acima do máximo da oferta ({máx} €). Indique o motivo."
  aboveMax,
}

/// Erro do campo ou do motivo (no sítio).
enum PremiumFieldError {
  /// "Escreva o prémio anual confirmado."
  premiumMissing,

  /// Não é um valor em euros com até 2 casas, maior do que 0.
  premiumInvalid,

  /// Acima do máximo sem motivo: "Escolha o motivo."
  reasonMissing,

  /// O motivo já não está na lista (escolher de novo).
  reasonInvalid,
}

/// "Confirmar prémio" e a confirmação.
enum PremiumPhase {
  idle,

  /// `ConfirmSheet` "Confirmar o prémio de {valor} €?" aberta.
  confirming,

  /// "A confirmar…" com "Rever" desativado.
  sending,
}

/// Erro do último envio.
enum PremiumError {
  /// Na confirmação: "Não foi possível confirmar o prémio. Nada foi
  /// alterado. Tente de novo."
  failed,

  /// "O cliente escolheu outra oferta. Este prémio já não pode ser
  /// confirmado." (sem dizer qual).
  superseded,

  /// O escritório recusou o pedido (o estado relido mostra "Recusado").
  refused,

  /// O pedido já não está acessível.
  notFound,
}

/// Secção "Confirmar o prémio" do pedido nascido de uma escolha (006b,
/// ecrã 16): o valor firme com o desvio ao vivo (percentagem acima do
/// máximo arredondada para cima, como o servidor), o motivo obrigatório
/// acima do máximo, a confirmação, uma só vez.
class PremiumConfirmController extends ChangeNotifier {
  PremiumConfirmController(
    this._repo,
    this._connectivity, {
    required this.requestId,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final OfficeOffersRepository _repo;
  final AppConnectivity _connectivity;
  final String requestId;

  bool _disposed = false;
  late bool _wasOnline;

  // ---- Carga ----------------------------------------------------------------

  PremiumLoad _load = PremiumLoad.loading;
  RequestPublicContext? _context;
  OfferCatalogType? _catalog;

  PremiumLoad get load => _load;

  /// O contexto (a oferta escolhida, prazo, confirmação, recusa).
  RequestPublicContext? get context => _context;
  bool get online => _connectivity.online;

  /// Os motivos acima do máximo, pela ordem da lista.
  List<PublicRequestOption> get reasons => _catalog?.confirmReasons ?? const [];

  /// Só leitura: confirmado, recusado, ou o cliente escolheu outra.
  bool get readOnly {
    final c = _context;
    return c == null || c.confirmed || c.refused || !c.isCurrent;
  }

  Future<void> start() async {
    _load = PremiumLoad.loading;
    _emit();
    try {
      final results = await Future.wait<Object?>([
        _repo.requestContext(requestId),
        _repo.offerCatalog(),
      ]);
      _connectivity.reportReachable();
      _context = results[0] as RequestPublicContext?;
      final catalogs = results[1]! as List<OfferCatalogType>;
      _catalog = catalogs
          .where((c) => c.typeCode == _context?.typeCode)
          .firstOrNull;
      _load = _context == null ? PremiumLoad.none : PremiumLoad.ready;
    } on OfferFailure catch (f) {
      _report(f);
      if (_context == null) _load = PremiumLoad.error;
    }
    _emit();
  }

  /// Relê o contexto sem skeleton (depois de uma recusa do servidor).
  Future<void> _reloadContext() async {
    try {
      final c = await _repo.requestContext(requestId);
      _connectivity.reportReachable();
      _context = c;
      if (c == null) _load = PremiumLoad.none;
    } on OfferFailure catch (f) {
      _report(f);
    }
  }

  Future<void> retry() => start();

  // ---- Campo e motivo -------------------------------------------------------

  String _premium = '';
  String? _reason;
  bool _submitted = false;
  PremiumFieldError? _serverError;

  String get premiumText => _premium;
  String? get reason => _reason;

  EuroAmount? get premium {
    final v = EuroAmount.parse(_premium);
    return v != null && v.cents > 0 ? v : null;
  }

  void setPremium(String v) {
    if (!_editable) return;
    _premium = v;
    _serverError = null;
    _emit();
  }

  void setReason(String? code) {
    if (!_editable) return;
    _reason = code;
    _serverError = null;
    _emit();
  }

  bool get _editable => _phase == PremiumPhase.idle && !readOnly;

  /// Ao vivo, com um valor válido.
  PremiumDeviation? get deviation {
    final p = premium;
    final offer = _context?.offer;
    if (p == null || offer?.premiumMax == null || offer?.premiumMin == null) {
      return null;
    }
    if (p > offer!.premiumMax!) return PremiumDeviation.aboveMax;
    if (p < offer.premiumMin!) return PremiumDeviation.belowMin;
    return PremiumDeviation.within;
  }

  /// "{n}% acima do máximo" (arredondado para cima, como o servidor).
  int? get aboveMaxPct {
    final p = premium;
    final max = _context?.offer.premiumMax;
    return p == null || max == null ? null : premiumAboveMaxPct(p, max);
  }

  /// Mais de 10% acima: o cliente pode retirar o acesso e voltar às
  /// ofertas.
  bool get overThreshold {
    final p = premium;
    final max = _context?.offer.premiumMax;
    return p != null && max != null && premiumOverThreshold(p, max);
  }

  /// O grupo de rádios "Motivo" aparece (acima do máximo).
  bool get reasonRequired => deviation == PremiumDeviation.aboveMax;

  /// O erro do campo ou do motivo a mostrar agora (os de vazio só depois de
  /// carregar em "Confirmar prémio").
  PremiumFieldError? get fieldError {
    if (_serverError != null) return _serverError;
    if (_premium.trim().isEmpty) {
      return _submitted ? PremiumFieldError.premiumMissing : null;
    }
    if (premium == null) return PremiumFieldError.premiumInvalid;
    if (reasonRequired && _reason == null && _submitted) {
      return PremiumFieldError.reasonMissing;
    }
    return null;
  }

  bool get _valid =>
      premium != null &&
      (!reasonRequired || _reason != null) &&
      _serverError == null;

  // ---- Confirmar ------------------------------------------------------------

  PremiumPhase _phase = PremiumPhase.idle;
  PremiumError? _error;
  bool _justConfirmed = false;

  PremiumPhase get phase => _phase;
  PremiumError? get error => _error;

  /// Acabou de confirmar (o resultado entra no sítio).
  bool get justConfirmed => _justConfirmed;

  /// "Confirmar prémio" ativo (offline: desativado "Sem ligação. Pode
  /// confirmar quando a ligação voltar.").
  bool get canConfirm =>
      _load == PremiumLoad.ready &&
      !readOnly &&
      (_context?.canConfirm ?? false) &&
      _connectivity.online &&
      _phase == PremiumPhase.idle;

  /// "Confirmar prémio": com o valor (e o motivo, acima do máximo) abre a
  /// confirmação; senão mostra os erros no sítio.
  bool openConfirm() {
    if (!canConfirm) return false;
    _submitted = true;
    if (!_valid) {
      _emit();
      return false;
    }
    _error = null;
    _phase = PremiumPhase.confirming;
    _emit();
    return true;
  }

  /// "Rever" (nunca enquanto confirma).
  void dismissConfirm() {
    if (_phase != PremiumPhase.confirming) return;
    _phase = PremiumPhase.idle;
    if (_error == PremiumError.failed) _error = null;
    _emit();
  }

  /// "Confirmar prémio" dentro da confirmação. `true` = confirmado (o
  /// resultado fica no sítio). Um toque enquanto confirma não faz nada.
  Future<bool> confirm() async {
    final p = premium;
    if (_phase != PremiumPhase.confirming || p == null) return false;
    if (!_connectivity.online) {
      _error = PremiumError.failed;
      _emit();
      return false;
    }
    _phase = PremiumPhase.sending;
    _error = null;
    _emit();
    try {
      final out = await _repo.confirmPremium(
        requestId: requestId,
        premium: p,
        reason: reasonRequired ? _reason : null,
      );
      _connectivity.reportReachable();
      _context = out.context;
      _phase = PremiumPhase.idle;
      _justConfirmed = true;
      _emit();
      return true;
    } on OfferFailure catch (f) {
      _report(f);
      switch (f.kind) {
        case OfferFailureKind.choiceSuperseded:
          _error = PremiumError.superseded;
          _phase = PremiumPhase.idle;
          await _reloadContext();
        case OfferFailureKind.requestRefused:
          _error = PremiumError.refused;
          _phase = PremiumPhase.idle;
          await _reloadContext();
        case OfferFailureKind.alreadyConfirmed:
          // Confirmado antes (outro mediador do escritório): o valor do
          // servidor fica à vista.
          _phase = PremiumPhase.idle;
          await _reloadContext();
        case OfferFailureKind.requestNotFound || OfferFailureKind.notAuthorized:
          _error = PremiumError.notFound;
          _phase = PremiumPhase.idle;
        case OfferFailureKind.invalidPremium:
          _serverError = PremiumFieldError.premiumInvalid;
          _phase = PremiumPhase.idle;
        case OfferFailureKind.reasonRequired:
          _serverError = PremiumFieldError.reasonMissing;
          _phase = PremiumPhase.idle;
        case OfferFailureKind.invalidInput:
          _serverError = PremiumFieldError.reasonInvalid;
          _phase = PremiumPhase.idle;
        default:
          _error = PremiumError.failed;
          _phase = PremiumPhase.confirming;
      }
      _emit();
      return false;
    }
  }

  /// O realce do resultado já foi mostrado.
  void consumeJustConfirmed() => _justConfirmed = false;

  // ---- Auxiliares -----------------------------------------------------------

  void _report(OfferFailure f) {
    if (f.kind == OfferFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _load == PremiumLoad.error) {
      unawaited(retry());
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
