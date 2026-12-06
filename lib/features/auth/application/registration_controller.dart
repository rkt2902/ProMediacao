import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/registration_models.dart';
import '../domain/registration_repository.dart';

/// Carga do aviso de privacidade.
enum RegistrationNoticeLoad { loading, ready, error }

/// Campos de "Criar conta de cliente".
enum RegistrationField {
  /// Nome (1 a 200 caracteres, sem `<` nem `>`).
  name,

  /// Email bem escrito.
  email,

  /// Verificação (Turnstile) ainda sem token.
  verification,
}

/// Fase do registo.
enum RegistrationPhase {
  /// A preencher.
  editing,

  /// "A enviar…" (botão ocupado).
  sending,

  /// Resposta neutra: "Se este email puder ser usado, o link chega a
  /// {email}…" + "Enviar outra vez" (bloqueado [RegistrationController.remaining]
  /// segundos) e "Usar outro email".
  sent,
}

/// Erro do último envio. Em todos, nada foi criado nem enviado.
enum RegistrationError {
  /// "Não foi possível verificar. Tente de novo." O widget volta à caixa
  /// ([RegistrationController.widgetGeneration] muda).
  verification,

  /// "Não foi possível ligar. Verifique a ligação e tente de novo." +
  /// "Tentar de novo".
  network,

  /// O aviso de privacidade mudou: o novo já foi lido e está à vista.
  noticeOutdated,

  /// Dados recusados pelo servidor (não devia acontecer com a validação).
  invalidInput,

  /// Qualquer outra falha (genérico, "Tentar de novo").
  unknown,
}

/// Porque é que "Continuar com o email" está desativado. Nula = pode
/// carregar (a validação aparece no sítio).
enum RegistrationBlock {
  /// Aviso de privacidade a carregar ou falhou.
  loading,

  /// "Sem ligação. Tente quando voltar a ligação."
  offline,

  /// "A enviar…".
  sending,
}

/// Estado de "Criar conta de cliente" (006a, ecrã 1): aviso de privacidade
/// em vigor, nome, email e o token do Turnstile, a resposta neutra e o
/// bloqueio de "Enviar outra vez".
///
/// Cada token do Turnstile só serve uma vez: depois de qualquer envio (bem
/// ou mal sucedido) o token é esquecido e [widgetGeneration] muda, para a
/// página reiniciar o widget. "Tentar de novo" e "Enviar outra vez" pedem um
/// token novo.
class RegistrationController extends ChangeNotifier {
  RegistrationController(this._repo, this._connectivity) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final RegistrationRepository _repo;
  final AppConnectivity _connectivity;

  bool _disposed = false;
  late bool _wasOnline;

  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static const nameMax = 200;

  // ---- Aviso ----------------------------------------------------------------

  RegistrationNoticeLoad _noticeLoad = RegistrationNoticeLoad.loading;
  PrivacyNotice? _notice;

  RegistrationNoticeLoad get noticeLoad => _noticeLoad;

  /// "Ao continuar, aceita o aviso de privacidade." + "Ler o aviso de
  /// privacidade" + "Versão {version} · rascunho".
  PrivacyNotice? get notice => _notice;

  // ---- Formulário -----------------------------------------------------------

  String _name = '';
  String _email = '';
  String? _token;
  int _generation = 0;
  bool _showErrors = false;

  String get name => _name;
  String get email => _email;

  /// Há um token do Turnstile por usar.
  bool get verified => _token != null;

  /// Muda sempre que o widget tem de voltar à caixa (token usado ou
  /// recusado). A página usa-o como chave do widget.
  int get widgetGeneration => _generation;

  Set<RegistrationField> get invalidFields {
    final n = _name.trim();
    return {
      if (n.isEmpty || n.length > nameMax || n.contains(RegExp('[<>]')))
        RegistrationField.name,
      if (!_emailPattern.hasMatch(_email.trim())) RegistrationField.email,
      if (_token == null) RegistrationField.verification,
    };
  }

  bool hasError(RegistrationField f) =>
      _showErrors && invalidFields.contains(f);

  void setName(String v) {
    if (_phase != RegistrationPhase.editing || v == _name) return;
    _name = v;
    _emit();
  }

  void setEmail(String v) {
    if (_phase != RegistrationPhase.editing || v == _email) return;
    _email = v;
    _emit();
  }

  /// O widget resolveu a verificação.
  void setTurnstileToken(String token) {
    if (token.isEmpty) return;
    _token = token;
    if (_error == RegistrationError.verification) _error = null;
    _emit();
  }

  /// O token expirou ou o widget falhou: fica por verificar.
  void clearTurnstileToken() {
    if (_token == null) return;
    _token = null;
    _emit();
  }

  // ---- Envio ----------------------------------------------------------------

  RegistrationPhase _phase = RegistrationPhase.editing;
  RegistrationError? _error;
  String _sentTo = '';
  int _remaining = 0;
  Timer? _timer;

  RegistrationPhase get phase => _phase;
  RegistrationError? get error => _error;

  /// O email da resposta neutra.
  String get sentTo => _sentTo;

  /// Segundos até "Enviar outra vez" ("Pode enviar outra vez daqui a 1
  /// minuto.").
  int get remaining => _remaining;

  RegistrationBlock? get block {
    if (_phase == RegistrationPhase.sending) return RegistrationBlock.sending;
    if (_noticeLoad != RegistrationNoticeLoad.ready) {
      return RegistrationBlock.loading;
    }
    if (!_connectivity.online) return RegistrationBlock.offline;
    return null;
  }

  /// "Enviar outra vez" ativo: passou o tempo, há um token novo e ligação.
  bool get canResend =>
      _phase == RegistrationPhase.sent &&
      _remaining == 0 &&
      _token != null &&
      _connectivity.online;

  // ---- Ações ----------------------------------------------------------------

  Future<void> start() => loadNotice();

  /// Lê o aviso de privacidade em vigor (também "Tentar de novo").
  Future<void> loadNotice() async {
    _noticeLoad = RegistrationNoticeLoad.loading;
    _emit();
    try {
      _notice = await _repo.notice();
      _connectivity.reportReachable();
      _noticeLoad = RegistrationNoticeLoad.ready;
    } on RegistrationFailure catch (f) {
      _report(f);
      _noticeLoad = RegistrationNoticeLoad.error;
    }
    _emit();
  }

  /// "Continuar com o email" (e "Tentar de novo"). `true` = resposta neutra
  /// (fase [RegistrationPhase.sent]). Com campos inválidos mostra os erros
  /// no sítio. Um toque enquanto envia não faz nada.
  Future<bool> submit() async {
    if (_phase != RegistrationPhase.editing || block != null) return false;
    if (invalidFields.isNotEmpty) {
      _showErrors = true;
      _emit();
      return false;
    }
    return _send(_email.trim());
  }

  /// "Enviar outra vez" (um pedido novo, com um token novo).
  Future<bool> resend() async {
    if (!canResend) return false;
    return _send(_sentTo);
  }

  /// "Usar outro email": volta ao formulário (o nome fica).
  void useAnotherEmail() {
    if (_phase != RegistrationPhase.sent) return;
    _phase = RegistrationPhase.editing;
    _error = null;
    _showErrors = false;
    _emit();
  }

  Future<bool> _send(String email) async {
    final token = _token;
    final notice = _notice;
    if (token == null || notice == null) return false;
    final from = _phase;
    _phase = RegistrationPhase.sending;
    _error = null;
    _emit();
    // O token só serve uma vez, aconteça o que acontecer.
    _token = null;
    try {
      final r = await _repo.register(
        email: email,
        fullName: _name.trim(),
        privacyVersion: notice.version,
        turnstileToken: token,
      );
      _connectivity.reportReachable();
      _sentTo = email;
      _phase = RegistrationPhase.sent;
      _showErrors = false;
      _startCooldown(r.resendAfterSeconds);
      _generation++;
      _emit();
      return true;
    } on RegistrationFailure catch (f) {
      _report(f);
      _phase = from == RegistrationPhase.sent
          ? RegistrationPhase.sent
          : RegistrationPhase.editing;
      _generation++;
      _error = switch (f.kind) {
        RegistrationFailureKind.verificationFailed =>
          RegistrationError.verification,
        RegistrationFailureKind.network => RegistrationError.network,
        RegistrationFailureKind.noticeOutdated =>
          RegistrationError.noticeOutdated,
        RegistrationFailureKind.invalidInput => RegistrationError.invalidInput,
        _ => RegistrationError.unknown,
      };
      if (f.kind == RegistrationFailureKind.noticeOutdated) {
        await _reloadNotice();
      }
      _emit();
      return false;
    }
  }

  Future<void> _reloadNotice() async {
    try {
      _notice = await _repo.notice();
    } on RegistrationFailure catch (f) {
      _report(f);
      _noticeLoad = RegistrationNoticeLoad.error;
    }
  }

  void _startCooldown(int seconds) {
    _timer?.cancel();
    _remaining = seconds;
    if (seconds <= 0) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      _remaining--;
      if (_remaining <= 0) {
        _remaining = 0;
        t.cancel();
      }
      _emit();
    });
  }

  void _report(RegistrationFailure f) {
    if (f.kind == RegistrationFailureKind.network) {
      _connectivity.reportNetworkFailure();
    }
  }

  void _onConnectivity() {
    final online = _connectivity.online;
    final back = online && !_wasOnline;
    _wasOnline = online;
    if (back && _noticeLoad == RegistrationNoticeLoad.error) {
      unawaited(loadNotice());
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
    _timer?.cancel();
    _connectivity.removeListener(_onConnectivity);
    super.dispose();
  }
}
