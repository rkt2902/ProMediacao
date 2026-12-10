import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'public_request_drafts.dart';
import 'public_requests_handoff.dart';

/// Estado da folha na pré-visualização.
enum PublicPreviewLoad {
  /// "A gerar o resumo…" + skeleton da folha.
  loading,

  ready,

  /// "Não foi possível gerar o resumo. As suas respostas estão guardadas.
  /// Tente de novo." (ou a autorização não carregou).
  error,

  /// Não há respostas submetidas (abriu o endereço diretamente, ou mudou o
  /// formulário depois): a página volta ao formulário.
  noSubmission,
}

/// Porque é que "Publicar" está desativado (razão por baixo do botão). Nula
/// = pode publicar.
enum PublicPublishBlock {
  /// "Pode publicar quando o resumo estiver pronto."
  loading,

  /// "Sem resumo, não é possível publicar."
  noSummary,

  /// Limite atingido (antes ou no servidor): "Atingiu o limite de pedidos
  /// públicos. Pode voltar a publicar a {data}." + só "Ver os meus pedidos".
  limit,

  /// "Sem ligação. Pode publicar quando a ligação voltar."
  offline,

  /// "A publicar…" (e "Alterar respostas" desativado).
  publishing,

  /// Já publicado (a página está a sair).
  published,
}

/// Erro do último "Publicar" (na barra). Em todos, nada foi publicado e as
/// respostas mantêm-se.
enum PublicPublishError {
  /// "Não foi possível publicar. Nada foi publicado e as suas respostas
  /// mantêm-se. Tente de novo." + "Tentar de novo" (a mesma chave: não
  /// duplica).
  network,

  /// "Atingiu o limite de pedidos públicos. Pode voltar a publicar a
  /// {retryAt}." / "Nada foi publicado. As suas respostas ficam guardadas
  /// neste dispositivo." Ver [PublicRequestPreviewController.limit].
  limit,

  /// 006c: o limite global da plataforma (`global_limit`): "De momento não
  /// é possível publicar. Tente mais tarde." + "Tentar de novo" (a mesma
  /// chave: não duplica). Não é culpa do cliente: não bloqueia "Publicar" nem
  /// gasta a quota dele, e as respostas ficam guardadas neste dispositivo.
  globalLimit,

  /// A autorização mudou entretanto: o texto novo já foi lido; carregar em
  /// "Publicar" outra vez aceita o novo.
  consentOutdated,

  /// Email da conta por confirmar (1.4).
  emailNotConfirmed,

  /// Sessão sem papel de cliente.
  notAuthorized,

  /// As respostas já não servem (o catálogo mudou): "Alterar respostas".
  answersRejected,

  /// Qualquer outra falha (genérico, "Tentar de novo").
  unknown,
}

/// Estado da pré-visualização "Assim o veem os escritórios" e de "Publicar"
/// (006a, ecrã 4). O resumo é gerado no servidor sem gravar; nada é dado
/// como publicado sem `outcome = 'created'`; "Publicar" não duplica (um de
/// cada vez, com a mesma chave de idempotência enquanto as respostas não
/// mudarem, mesmo depois de recarregar).
///
/// Ordem depois de "Publicar": resposta do servidor -> o resultado vai para
/// o [PublicRequestsHandoff] -> as respostas desse tipo saem do rascunho ->
/// [publish] devolve-o -> a página navega para
/// `AppRoutes.clientPublicRequest(result.publicRequestId)`.
class PublicRequestPreviewController extends ChangeNotifier {
  PublicRequestPreviewController(
    this._repo,
    this._drafts,
    this._connectivity,
    this._handoff,
  ) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final PublicRequestsRepository _repo;
  final PublicRequestDrafts _drafts;
  final AppConnectivity _connectivity;
  final PublicRequestsHandoff _handoff;

  bool _disposed = false;
  late bool _wasOnline;

  // ---- Carga ----------------------------------------------------------------

  PublicPreviewLoad _load = PublicPreviewLoad.loading;
  PublicRequestSubmission? _submission;
  List<PublicSummaryLine> _lines = const [];
  PublicRequestText? _consent;
  PublicRequestQuota? _quota;

  PublicPreviewLoad get load => _load;

  /// O que vai ser publicado (tipo e respostas).
  PublicRequestSubmission? get submission => _submission;

  String? get typeName => _submission?.typeName;

  /// A folha, já generalizada, pela ordem do resumo.
  List<PublicSummaryLine> get lines => _lines;

  /// Algum campo simplificado ("Simplificámos isto…").
  bool get hasSimplifications => _lines.any((l) => l.simplified);

  /// "Pedido público em {distrito}".
  String? get districtLabel {
    for (final l in _lines) {
      if (l.key == 'district') return l.valueLabel;
    }
    return null;
  }

  /// A autorização da publicação em vigor ("Ler o texto completo" + "Versão
  /// do texto: {version}" + " · rascunho").
  PublicRequestText? get consentText => _consent;

  /// Limites do tipo (nulos se não chegaram; o servidor revalida).
  PublicRequestQuota? get quota => _quota;

  // ---- Publicar -------------------------------------------------------------

  bool _publishing = false;
  PublicRequestPublished? _result;
  PublicPublishError? _error;
  PublicRequestLimit? _limit;
  DateTime? _retryAt;

  bool get publishing => _publishing;

  /// "Pedido publicado", confirmado pelo servidor.
  PublicRequestPublished? get result => _result;

  PublicPublishError? get error => _error;

  /// Que limite recusou (com [PublicPublishError.limit]).
  PublicRequestLimit? get limit => _limit;

  /// Quando volta a poder publicar.
  DateTime? get retryAt => _retryAt ?? _quota?.retryAt;

  /// "Alterar respostas" (nunca enquanto publica).
  bool get canEdit => !_publishing && _result == null;

  PublicPublishBlock? get block {
    if (_result != null) return PublicPublishBlock.published;
    if (_publishing) return PublicPublishBlock.publishing;
    if (_load == PublicPreviewLoad.loading) return PublicPublishBlock.loading;
    if (_load != PublicPreviewLoad.ready) return PublicPublishBlock.noSummary;
    if (_error == PublicPublishError.limit || (_quota?.limitReached ?? false)) {
      return PublicPublishBlock.limit;
    }
    if (!_connectivity.online) return PublicPublishBlock.offline;
    return null;
  }

  bool get canPublish => block == null;

  // ---- Ações ----------------------------------------------------------------

  /// Lê a submissão do rascunho e gera o resumo (com a autorização e os
  /// limites).
  Future<void> start() async {
    await _drafts.load();
    final sub = _drafts.current.submission;
    if (sub == null) {
      _load = PublicPreviewLoad.noSubmission;
      _emit();
      return;
    }
    _submission = sub;
    await Future.wait([_generate(), _loadQuota()]);
  }

  /// "Tentar de novo" (o resumo ou a autorização falharam).
  Future<void> retry() async {
    if (_submission == null) return;
    await Future.wait([
      if (_load == PublicPreviewLoad.error) _generate(),
      if (_quota == null) _loadQuota(),
    ]);
  }

  Future<void> _generate() async {
    final sub = _submission!;
    _load = PublicPreviewLoad.loading;
    if (_error == PublicPublishError.answersRejected) _error = null;
    _emit();
    try {
      final results = await Future.wait<Object>([
        _repo.preview(typeCode: sub.typeCode, answers: sub.answers),
        _repo.texts(),
      ]);
      final lines = results[0] as List<PublicSummaryLine>;
      final consent = _publication(results[1] as List<PublicRequestText>);
      _connectivity.reportReachable();
      if (consent == null) {
        // Sem a versão da autorização não há publicação possível.
        _load = PublicPreviewLoad.error;
      } else {
        _lines = lines;
        _consent = consent;
        _load = PublicPreviewLoad.ready;
      }
    } on PublicRequestFailure catch (f) {
      _report(f);
      _load = PublicPreviewLoad.error;
      if (f.answersRejected) _error = PublicPublishError.answersRejected;
    }
    _emit();
  }

  Future<void> _loadQuota() async {
    final code = _submission?.typeCode;
    if (code == null) return;
    try {
      final rows = await _repo.quota();
      _quota = rows.where((q) => q.typeCode == code).firstOrNull;
      _connectivity.reportReachable();
    } on PublicRequestFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  /// "Publicar" (e "Tentar de novo"). Devolve o resultado (já no handoff) ou
  /// nulo se nada foi publicado (a razão fica em [error]). Um toque enquanto
  /// publica não faz nada.
  Future<PublicRequestPublished?> publish() async {
    final sub = _submission;
    final consent = _consent;
    if (!canPublish || sub == null || consent == null) return null;
    final key = _drafts.keyFor(sub.typeCode, sub.answers);
    _publishing = true;
    _error = null;
    _limit = null;
    _retryAt = null;
    _emit();

    final PublishPublicRequestOutcome outcome;
    try {
      outcome = await _repo.publish(
        idempotencyKey: key,
        typeCode: sub.typeCode,
        answers: sub.answers,
        consentVersion: consent.version,
      );
    } on PublicRequestFailure catch (f) {
      _report(f);
      _publishing = false;
      await _onFailure(f);
      _emit();
      return null;
    }
    _connectivity.reportReachable();

    switch (outcome) {
      case PublicRequestLimited(limit: PublicRequestLimit.global):
        // Nada criado (nem notificado); a recusa ficou registada.
        _publishing = false;
        _error = PublicPublishError.globalLimit;
        _limit = PublicRequestLimit.global;
        _retryAt = null;
        _emit();
        return null;
      case PublicRequestLimited(:final limit, :final retryAt):
        // Nada criado; a recusa ficou registada no servidor.
        _publishing = false;
        _error = PublicPublishError.limit;
        _limit = limit;
        _retryAt = retryAt;
        _quota = _quota?.limited(retryAt);
        _emit();
        return null;
      case PublicRequestPublished():
        _handoff.putPublished(outcome);
        _drafts.clearPublished(sub.typeCode);
        _result = outcome;
        _publishing = false;
        _emit();
        return outcome;
    }
  }

  Future<void> _onFailure(PublicRequestFailure f) async {
    switch (f.kind) {
      case PublicRequestFailureKind.network:
        _error = PublicPublishError.network;
      case PublicRequestFailureKind.consentOutdated:
        _error = PublicPublishError.consentOutdated;
        await _reloadConsent();
      case PublicRequestFailureKind.emailNotConfirmed:
        _error = PublicPublishError.emailNotConfirmed;
      case PublicRequestFailureKind.notAuthorized:
        _error = PublicPublishError.notAuthorized;
      case PublicRequestFailureKind.idempotencyKeyReused:
        // Não devia acontecer (a chave muda com as respostas): a próxima
        // tentativa leva uma chave nova.
        _drafts.dropKey();
        _error = PublicPublishError.unknown;
      case _ when f.answersRejected:
        _error = PublicPublishError.answersRejected;
      default:
        _error = PublicPublishError.unknown;
    }
  }

  Future<void> _reloadConsent() async {
    try {
      final consent = _publication(await _repo.texts());
      if (consent != null) _consent = consent;
    } on PublicRequestFailure catch (f) {
      _report(f);
    }
  }

  static PublicRequestText? _publication(List<PublicRequestText> texts) => texts
      .where((t) => t.kind == PublicRequestTextKind.publication)
      .firstOrNull;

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
    if (back) {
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
