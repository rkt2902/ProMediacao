import 'dart:math';

import 'package:flutter/foundation.dart';

import '../domain/client_request_models.dart';

/// Chave de idempotência (UUID v4) gerada na app para `create_client_requests`.
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // versão 4
  b[8] = (b[8] & 0x3f) | 0x80; // variante RFC 4122
  final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
      '${h.substring(16, 20)}-${h.substring(20)}';
}

/// Para onde vai a cliente depois de "Pedido feito" (regra de destino do
/// 03-design, ecrã 2, com a decisão 1 do gate 2).
enum ClientRequestDestinationKind {
  /// 1 tipo e 1 escritório: ecrã de resposta da 003 desse pedido, com o
  /// aviso "Pedido feito ao escritório {nome}."
  respond,

  /// 1 tipo e 2+ escritórios: ecrã por pedido (envio e tipo).
  group,

  /// Vários tipos: "Os meus pedidos" com o aviso "Pedido feito: {tipos}, a
  /// N escritórios."
  myRequests,
}

/// "Pedido feito", já confirmado pelo servidor (`outcome = 'created'`).
class ClientRequestResult {
  ClientRequestResult(this.requests, {this.replayed = false})
    : assert(requests.isNotEmpty);

  /// Ordem do servidor: escritório por nome, tipo pela ordem do catálogo.
  final List<ClientCreatedRequest> requests;

  /// Veio de uma repetição com a mesma chave (o pedido já tinha sido feito).
  final bool replayed;

  String get batchId => requests.first.batchId;

  /// Escritórios (id -> nome), pela ordem do servidor.
  Map<String, String> get offices => {
    for (final r in requests) r.officeId: r.officeName,
  };

  /// Tipos (código -> nome), pela ordem do catálogo (todos os escritórios
  /// recebem os mesmos tipos, e o 1.º já vem nessa ordem).
  Map<String, String> get types => {
    for (final r in requests) r.typeCode: r.typeName,
  };

  int get officeCount => offices.length;
  int get typeCount => types.length;
  List<String> get officeNames => offices.values.toList();
  List<String> get typeNames => types.values.toList();
  Set<String> get requestIds => {for (final r in requests) r.requestId};

  ClientRequestDestinationKind get destination {
    if (typeCount > 1) return ClientRequestDestinationKind.myRequests;
    return officeCount == 1
        ? ClientRequestDestinationKind.respond
        : ClientRequestDestinationKind.group;
  }

  /// O pedido do destino `respond` (1 tipo, 1 escritório).
  String? get singleRequestId =>
      destination == ClientRequestDestinationKind.respond
      ? requests.first.requestId
      : null;

  /// O tipo do destino `group`.
  String? get groupTypeCode => destination == ClientRequestDestinationKind.group
      ? requests.first.typeCode
      : null;
}

/// Passagem entre ecrãs da 005a, lida uma só vez (como
/// `CreatedRequestsHandoff` da 002 e `session.takeNotice()`):
///
/// * "Pedido feito": ordem depois de "Pedir" = resposta do servidor ->
///   [put] (feito pelo `NewClientRequestController`) -> navegar para
///   `AppRoutes.afterClientRequest(result)`. O ecrã de destino chama o
///   `take…` que lhe corresponde ao arrancar e mostra o aviso.
/// * "Dar acesso de novo": o consentimento, com a resposta do servidor a
///   `reaccept_grant`, chama [putReaccepted] e volta ao Novo pedido
///   (`context.go(AppRoutes.clientNewRequest)`); o controlador do Novo
///   pedido ouve esta passagem e escolhe o escritório.
class ClientRequestsHandoff extends ChangeNotifier {
  ClientRequestResult? _result;
  String? _reaccepted;

  void put(ClientRequestResult result) => _result = result;

  /// Ecrã de resposta de [requestId]: o resultado, se o destino era este.
  ClientRequestResult? takeForRequest(String requestId) =>
      _takeIf((r) => r.singleRequestId == requestId);

  /// Ecrã por pedido de [batchId] e [typeCode].
  ClientRequestResult? takeForGroup(String batchId, String typeCode) =>
      _takeIf((r) => r.batchId == batchId && r.groupTypeCode == typeCode);

  /// "Os meus pedidos" (vários tipos).
  ClientRequestResult? takeForMyRequests() =>
      _takeIf((r) => r.destination == ClientRequestDestinationKind.myRequests);

  ClientRequestResult? _takeIf(bool Function(ClientRequestResult) test) {
    final r = _result;
    if (r == null || !test(r)) return null;
    _result = null;
    return r;
  }

  /// O cliente voltou a dar acesso a [officeId] (servidor já confirmou).
  void putReaccepted(String officeId) {
    _reaccepted = officeId;
    notifyListeners();
  }

  /// O escritório a quem voltou a dar acesso, se houver (e esquece-o).
  String? takeReaccepted() {
    final id = _reaccepted;
    _reaccepted = null;
    return id;
  }

  void clear() {
    _result = null;
    _reaccepted = null;
  }
}
