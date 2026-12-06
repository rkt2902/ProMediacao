import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../app/connectivity.dart';
import '../domain/client_request_models.dart';
import '../domain/client_requests_repository.dart';
import '../domain/public_request_models.dart';
import '../domain/public_requests_repository.dart';
import 'public_request_drafts.dart';
import 'public_request_form_layout.dart';
import 'requests_load.dart';

export 'public_request_form_layout.dart';
export 'requests_load.dart';

/// Porque é que "Ver como os escritórios o veem" está desativado (a razão
/// fica escrita por baixo do botão). Nula = pode carregar (com respostas em
/// falta, carregar mostra os erros no sítio: o botão não fica desativado por
/// isso).
enum PublicFormBlock {
  /// Perguntas ou rascunho a carregar (ou as perguntas falharam): sem razão
  /// escrita.
  loading,

  /// "Escolha o tipo de seguro."
  noType,

  /// Limite já atingido para este tipo: "Atingiu o limite de pedidos
  /// públicos." Ver [PublicRequestFormController.retryAt].
  limit,

  /// "Sem ligação. Pode ver o resumo quando a ligação voltar."
  offline,
}

/// Estado do formulário do pedido público (006a, ecrã 3). As respostas vão
/// para o rascunho ([PublicRequestDrafts]) a cada escolha: não se perdem ao
/// voltar atrás, com erro de rede, sem ligação nem ao recarregar. Só códigos
/// das listas fechadas: não há texto livre.
///
/// Depois de [submit] devolver `true`, a página navega para a
/// pré-visualização (`AppRoutes.clientPublicRequestPreviewFor`), que lê o
/// mesmo rascunho.
class PublicRequestFormController extends ChangeNotifier {
  PublicRequestFormController(
    this._repo,
    this._offices,
    this._drafts,
    this._connectivity, {
    this.initialTypeCode,
  }) {
    _wasOnline = _connectivity.online;
    _connectivity.addListener(_onConnectivity);
  }

  final PublicRequestsRepository _repo;
  final ClientRequestsRepository _offices;
  final PublicRequestDrafts _drafts;
  final AppConnectivity _connectivity;

  /// Tipo pedido à entrada (`?tipo=`, p.ex. "Fazer novo pedido público"),
  /// se for público.
  final String? initialTypeCode;

  bool _disposed = false;
  late bool _wasOnline;

  // ---- Cargas ---------------------------------------------------------------

  RequestsLoad _catalogLoad = RequestsLoad.loading;
  RequestsLoad _officesLoad = RequestsLoad.loading;
  bool _draftLoaded = false;
  List<PublicRequestType> _types = const [];
  List<RequestableOffice> _officeList = const [];
  Map<String, PublicRequestQuota> _quotas = const {};
  bool _quotaLoaded = false;

  /// "Não foi possível carregar as perguntas. As respostas que já deu estão
  /// guardadas. Tente de novo."
  RequestsLoad get catalogLoad => _catalogLoad;
  bool get isLoading => _catalogLoad == RequestsLoad.loading || !_draftLoaded;

  /// Tipos com pedido público (v1: Automóvel e Multirriscos Habitação).
  List<PublicRequestType> get types => _types;

  /// O cliente tem (ou teve) escritórios: "Pedir a um escritório com
  /// acesso" na secção 1. Nulo enquanto não se sabe (a carregar ou falhou).
  /// Sem escritórios: "Ainda não partilha dados com nenhum escritório. Pode
  /// receber ofertas sem se identificar."
  bool? get hasOffices =>
      _officesLoad == RequestsLoad.ready ? _officeList.isNotEmpty : null;

  /// Tem algum escritório com acesso ativo.
  bool get hasActiveOffice => _officeList.any((o) => o.selectable);

  // ---- Tipo e respostas -----------------------------------------------------

  PublicRequestDraft get _draft => _drafts.current;

  String? get typeCode => type?.code;

  /// O tipo escolhido (nulo antes de escolher ou se já não é público).
  PublicRequestType? get type {
    final code = _draft.typeCode;
    for (final t in _types) {
      if (t.code == code) return t;
    }
    return null;
  }

  /// As respostas do tipo escolhido que ainda são válidas (incluindo as de
  /// campos que agora não existem, p.ex. o capital do edifício com
  /// "Arrendatário": voltam se mudar de novo para "Proprietário").
  Map<String, String> get answers {
    final t = type;
    if (t == null) return const {};
    final raw = _draft.answersFor(t.code);
    return {
      for (final f in t.fields)
        if (f.allows(raw[f.key])) f.key: raw[f.key]!,
    };
  }

  /// O que vai para a pré-visualização e para a publicação.
  Map<String, String> get answersToSend {
    final t = type;
    return t == null ? const {} : t.cleanAnswers(answers);
  }

  String? answerFor(String fieldKey) => answers[fieldKey];

  /// As secções 2 a 4 com os campos que existem agora.
  List<PublicFormSectionFields> get sections {
    final t = type;
    return t == null ? const [] : publicFormSections(t, answers);
  }

  /// "{Tipo} · {n} de 11 respostas".
  int get answeredCount => answersToSend.length;
  int get questionCount {
    final t = type;
    return t == null ? 0 : t.activeFields(answers).length;
  }

  // ---- Erros no sítio -------------------------------------------------------

  bool _showErrors = false;

  /// Já carregou no botão com respostas em falta: os erros ficam no sítio
  /// (e saem à medida que responde).
  bool get showErrors => _showErrors;

  /// Obrigatórios em falta, pela ordem do formulário: "Faltam 2 respostas:
  /// Ano da matrícula e Combustível."
  List<PublicRequestField> get missing {
    final t = type;
    if (t == null) return const [];
    final clean = answersToSend;
    return [
      for (final f in publicFormOrder(t, answers))
        if (f.required && !clean.containsKey(f.key)) f,
    ];
  }

  /// O campo mostra o erro "Escolha …".
  bool hasError(String fieldKey) =>
      _showErrors && missing.any((f) => f.key == fieldKey);

  /// O primeiro em falta (o ecrã desce até ele).
  PublicRequestField? get firstMissing =>
      _showErrors ? missing.firstOrNull : null;

  // ---- Limites --------------------------------------------------------------

  /// Limites do tipo escolhido; nulo se não chegaram (o servidor revalida).
  PublicRequestQuota? get quota {
    final code = typeCode;
    return code == null ? null : _quotas[code];
  }

  bool get limitReached => quota?.limitReached ?? false;

  /// "Pode voltar a publicar a {data}."
  DateTime? get retryAt => quota?.retryAt;

  /// Falso só quando o servidor diz que o email está por confirmar.
  bool get emailConfirmed =>
      !_quotaLoaded || _quotas.values.every((q) => q.emailConfirmed);

  // ---- Bloqueio -------------------------------------------------------------

  PublicFormBlock? get block {
    if (isLoading || _catalogLoad != RequestsLoad.ready) {
      return PublicFormBlock.loading;
    }
    if (type == null) return PublicFormBlock.noType;
    if (limitReached) return PublicFormBlock.limit;
    if (!_connectivity.online) return PublicFormBlock.offline;
    return null;
  }

  // ---- Ações ----------------------------------------------------------------

  /// Primeira carga: rascunho, perguntas, escritórios e limites.
  Future<void> start() async {
    await Future.wait([
      _loadDraft(),
      loadCatalog(),
      _loadOffices(),
      loadQuota(),
    ]);
    _applyInitialType();
  }

  /// "Tentar de novo".
  Future<void> retry() async {
    await Future.wait([
      if (_catalogLoad == RequestsLoad.error) loadCatalog(),
      if (_officesLoad == RequestsLoad.error) _loadOffices(),
      if (!_quotaLoaded) loadQuota(),
    ]);
    _applyInitialType();
  }

  Future<void> _loadDraft() async {
    await _drafts.load();
    _draftLoaded = true;
    _emit();
  }

  Future<void> loadCatalog() async {
    _catalogLoad = RequestsLoad.loading;
    _emit();
    try {
      _types = await _repo.catalog();
      _connectivity.reportReachable();
      _catalogLoad = RequestsLoad.ready;
    } on PublicRequestFailure catch (f) {
      _report(f);
      _catalogLoad = RequestsLoad.error;
    }
    _emit();
  }

  Future<void> _loadOffices() async {
    _officesLoad = RequestsLoad.loading;
    try {
      _officeList = await _offices.offices();
      _connectivity.reportReachable();
      _officesLoad = RequestsLoad.ready;
    } on ClientRequestFailure catch (f) {
      if (f.kind == ClientRequestFailureKind.network) {
        _connectivity.reportNetworkFailure();
      }
      _officesLoad = RequestsLoad.error;
    }
    _emit();
  }

  /// Limites "antes". Falhar não impede continuar (o servidor revalida).
  Future<void> loadQuota() async {
    try {
      _quotas = {for (final q in await _repo.quota()) q.typeCode: q};
      _quotaLoaded = true;
      _connectivity.reportReachable();
    } on PublicRequestFailure catch (f) {
      _report(f);
    }
    _emit();
  }

  bool _initialApplied = false;

  void _applyInitialType() {
    if (_initialApplied || _catalogLoad != RequestsLoad.ready) return;
    _initialApplied = true;
    final want = initialTypeCode;
    if (want != null && want != _draft.typeCode) {
      final t = _types.where((t) => t.code == want).firstOrNull;
      if (t != null) chooseType(t.code);
    }
  }

  /// "1 Tipo de seguro". As respostas do outro tipo ficam guardadas.
  void chooseType(String code) {
    final t = _types.where((t) => t.code == code).firstOrNull;
    if (t == null || code == _draft.typeCode) return;
    _drafts.save(
      _draft.copyWith(
        typeCode: t.code,
        typeName: t.name,
        clearSubmission: true,
      ),
    );
    _showErrors = false;
    _emit();
  }

  /// Escolhe [value] (um código da lista) em [fieldKey]. Valores fora da
  /// lista são ignorados.
  void setAnswer(String fieldKey, String value) {
    final t = type;
    final f = t?.field(fieldKey);
    if (t == null || f == null || !f.allows(value)) return;
    if (answers[fieldKey] == value) return;
    _drafts.save(_draft.withAnswers(t.code, {...answers, fieldKey: value}));
    _emit();
  }

  /// Tira a resposta (só faz sentido nos opcionais, p.ex. o mês de
  /// renovação).
  void clearAnswer(String fieldKey) {
    final t = type;
    if (t == null || !answers.containsKey(fieldKey)) return;
    _drafts.save(_draft.withAnswers(t.code, {...answers}..remove(fieldKey)));
    _emit();
  }

  /// "Ver como os escritórios o veem". `true` = as respostas ficaram no
  /// rascunho como submissão e a página abre a pré-visualização. Com
  /// respostas em falta, mostra os erros no sítio e devolve `false`.
  bool submit() {
    final t = type;
    if (block != null || t == null) return false;
    if (missing.isNotEmpty) {
      _showErrors = true;
      _emit();
      return false;
    }
    _drafts.save(
      _draft.copyWith(
        submission: PublicRequestSubmission(
          typeCode: t.code,
          typeName: t.name,
          answers: Map.unmodifiable(answersToSend),
        ),
      ),
    );
    _showErrors = false;
    _emit();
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
