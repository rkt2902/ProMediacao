import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../../auth/application/session_controller.dart';
import '../../requests/application/client_request_result.dart'
    show newIdempotencyKey;
import '../domain/account_deletion_models.dart';
import '../domain/account_deletion_repository.dart';
import 'account_deletion_handoff.dart';

/// Carga da página "Apagar a conta".
enum DeleteAccountLoad {
  /// Contagens e folha em skeleton; as frases fixas já à vista.
  loading,
  ready,

  /// "Não foi possível contar os seus dados. Nada mudou na sua conta. Tente
  /// de novo." + "Tentar de novo".
  error,
}

/// Passo da folha de confirmação (o servidor decide pela sessão recente).
enum DeleteStep {
  /// Passo 1, "Confirmar que é você": Manter a conta / Confirmar por email.
  identify,

  /// "Enviámos um link para {email}.", "Enviar outra vez" com espera.
  linkSent,

  /// Passo 2, "Confirmar o apagamento": escrever APAGAR.
  confirm,
}

/// Erro ao pedir o link de confirmação (dentro da folha).
enum ReauthError { network, failed }

/// A palavra pedida. O servidor aceita maiúsculas e minúsculas e ignora
/// espaços nas pontas; a app faz o mesmo antes de enviar.
const deletionWord = 'APAGAR';

bool deletionWordOk(String text) => text.trim().toUpperCase() == deletionWord;

/// Estado da página "Apagar a conta" (007a, ecrã 2). Nunca otimista: a
/// carência só abre depois de o servidor aceitar o pedido.
///
/// Ordem depois de "Apagar a conta": resposta do servidor -> aviso no
/// [AccountDeletionHandoff] -> data prevista guardada neste navegador ->
/// `session.markDeletionPending()` (o router leva à carência).
class DeleteAccountController extends ChangeNotifier {
  DeleteAccountController(
    this._repo,
    this._connectivity,
    this._session,
    this._handoff, {
    String Function()? newKey,
    Duration tick = const Duration(seconds: 1),
    DateTime Function()? now,
  }) : _newKey = newKey ?? newIdempotencyKey,
       _tick = tick,
       _now = now ?? DateTime.now {
    _key = _newKey();
    _connectivity.addListener(_emit);
  }

  final AccountDeletionRepository _repo;
  final AppConnectivity _connectivity;
  final SessionController _session;
  final AccountDeletionHandoff _handoff;
  final String Function() _newKey;
  final Duration _tick;
  final DateTime Function() _now;

  late String _key;
  bool _disposed = false;

  // ---- Carga ----------------------------------------------------------------

  DeleteAccountLoad _load = DeleteAccountLoad.loading;
  DeletionPreview? _preview;
  DeleteStep _step = DeleteStep.identify;
  bool _expired = false;

  DeleteAccountLoad get load => _load;
  DeletionPreview? get preview => _preview;
  DeleteStep get step => _step;
  bool get online => _connectivity.online;

  /// A folha voltou ao passo 1 porque passaram mais de 10 minutos.
  bool get expired => _expired;

  Future<void> start() async {
    _load = DeleteAccountLoad.loading;
    _emit();
    await _read();
  }

  Future<void> retry() => start();

  Future<bool> _read() async {
    try {
      final p = await _repo.preview();
      _connectivity.reportReachable();
      _preview = p;
      _load = DeleteAccountLoad.ready;
      if (p.alreadyPending) {
        _session.markDeletionPending();
      } else if (p.sessionRecent) {
        _step = DeleteStep.confirm;
      } else if (_step == DeleteStep.confirm) {
        _step = DeleteStep.identify;
      }
      _emit();
      return true;
    } on AccountDeletionFailure catch (f) {
      _onCommonFailure(f);
      if (_preview == null) _load = DeleteAccountLoad.error;
      _emit();
      return false;
    }
  }

  // ---- Passo 1: confirmar por email -----------------------------------------

  bool _sendingLink = false;
  ReauthError? _reauthError;
  int _resendIn = 0;
  Timer? _timer;

  bool get sendingLink => _sendingLink;
  ReauthError? get reauthError => _reauthError;

  /// Segundos até "Enviar outra vez" ficar ativo (0 = pode).
  int get resendIn => _resendIn;

  /// "Confirmar por email" e "Enviar outra vez".
  Future<void> sendLink() async {
    if (_sendingLink || _requesting || !online || _resendIn > 0) return;
    if (_load != DeleteAccountLoad.ready) return;
    _sendingLink = true;
    _reauthError = null;
    _emit();
    try {
      final r = await _repo.sendReauthLink();
      _connectivity.reportReachable();
      _expired = false;
      _step = DeleteStep.linkSent;
      _startCountdown(_secondsUntil(r.nextAllowedAt));
    } on AccountDeletionFailure catch (f) {
      switch (f.kind) {
        case AccountDeletionFailureKind.tooSoon:
          // Um link já saiu há menos de 60 s: espera o resto.
          _expired = false;
          _step = DeleteStep.linkSent;
          _startCountdown(f.retryAfterSeconds ?? _resendWindow);
        case AccountDeletionFailureKind.alreadyPending:
          _goToGrace(GraceArrival.alreadyPending);
        case AccountDeletionFailureKind.network:
          _connectivity.reportNetworkFailure();
          _reauthError = ReauthError.network;
        case AccountDeletionFailureKind.deletionPending:
          _goToGrace(GraceArrival.alreadyPending);
        default:
          _reauthError = ReauthError.failed;
      }
    }
    _sendingLink = false;
    _emit();
  }

  static const _resendWindow = 60;

  /// Espera dita pelo servidor (`next_allowed_at`), entre 1 e 60 s.
  int _secondsUntil(DateTime? at) {
    if (at == null) return _resendWindow;
    final s = (at.difference(_now()).inMilliseconds / 1000).ceil();
    return s.clamp(1, _resendWindow);
  }

  void _startCountdown(int seconds) {
    _timer?.cancel();
    _resendIn = seconds;
    _timer = Timer.periodic(_tick, (t) {
      _resendIn = _resendIn > 0 ? _resendIn - 1 : 0;
      if (_resendIn == 0) t.cancel();
      _emit();
    });
  }

  // ---- Passo 2: escrever APAGAR e pedir -------------------------------------

  bool _requesting = false;
  bool _fieldError = false;
  bool _requestError = false;
  bool _done = false;

  bool get requesting => _requesting;

  /// "Escreva APAGAR para confirmar." no campo.
  bool get fieldError => _fieldError;

  /// "Não foi possível pedir o apagamento. Nada mudou. Pode tentar de novo:
  /// o pedido não fica repetido." O botão passa a "Tentar de novo".
  bool get requestError => _requestError;

  /// O servidor aceitou (a página está a sair).
  bool get done => _done;

  /// Escrever no campo tira o erro.
  void clearFieldError() {
    if (!_fieldError) return;
    _fieldError = false;
    _emit();
  }

  /// "Apagar a conta" (e "Tentar de novo" depois de um erro). Devolve
  /// `false` se a palavra falta (a página põe o foco no campo). Um toque
  /// enquanto pede não faz nada.
  Future<bool> request(String text) async {
    final p = _preview;
    if (_requesting || _done || p == null || !online) return true;
    if (!deletionWordOk(text)) {
      _fieldError = true;
      _emit();
      return false;
    }
    // Chave nova a cada toque; a mesma em "Tentar de novo" (o pedido pode
    // ter chegado ao servidor).
    if (!_requestError) _key = _newKey();
    _requesting = true;
    _requestError = false;
    _fieldError = false;
    _emit();
    try {
      final r = await _repo.request(
        idempotencyKey: _key,
        confirmation: text,
        consequencesVersion: p.consequencesVersion,
      );
      _connectivity.reportReachable();
      _requesting = false;
      final scheduled = r.scheduledFor;
      if (scheduled != null) unawaited(_session.rememberDeletion(scheduled));
      _goToGrace(
        r.outcome == DeletionRequestOutcome.alreadyPending
            ? GraceArrival.alreadyPending
            : GraceArrival.requested,
      );
      _emit();
      return true;
    } on AccountDeletionFailure catch (f) {
      _requesting = false;
      switch (f.kind) {
        case AccountDeletionFailureKind.invalidConfirmation:
          _fieldError = true;
          _emit();
          return false;
        case AccountDeletionFailureKind.reauthRequired:
          _step = DeleteStep.identify;
          _expired = true;
        case AccountDeletionFailureKind.consequencesOutdated:
          // O texto mudou: lê a página de novo antes de outra tentativa.
          _key = _newKey();
          _requestError = true;
          await _read();
        case AccountDeletionFailureKind.invalidInput:
          // Chave já usada num pedido antigo (cancelado): outra.
          _key = _newKey();
          _requestError = true;
        case AccountDeletionFailureKind.deletionPending:
          _goToGrace(GraceArrival.alreadyPending);
        case AccountDeletionFailureKind.network:
          _connectivity.reportNetworkFailure();
          _requestError = true;
        default:
          _requestError = true;
      }
      _emit();
      return true;
    }
  }

  // ---- Auxiliares -----------------------------------------------------------

  void _onCommonFailure(AccountDeletionFailure f) {
    if (f.kind == AccountDeletionFailureKind.network) {
      _connectivity.reportNetworkFailure();
    } else if (f.kind == AccountDeletionFailureKind.deletionPending) {
      _goToGrace(null);
    }
  }

  void _goToGrace(GraceArrival? arrival) {
    _done = true;
    _timer?.cancel();
    if (arrival != null) _handoff.putArrival(arrival);
    _session.markDeletionPending();
  }

  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _connectivity.removeListener(_emit);
    super.dispose();
  }
}
