import 'dart:async';

import 'package:promediacao/features/requests/domain/client_request_models.dart';
import 'package:promediacao/features/requests/domain/client_requests_repository.dart';

/// Repositório da 005a em memória (para os testes e para os ecrãs da tarefa
/// 3). Imita o servidor em `create`: a mesma chave com o mesmo conteúdo
/// devolve as mesmas linhas com `replayed`; com outro conteúdo, falha
/// `idempotency_key_reused`.
class FakeClientRequestsRepository implements ClientRequestsRepository {
  FakeClientRequestsRepository({
    List<RequestableOffice>? offices,
    this.quotaValue = const ClientRequestQuota(),
  }) : officeList = offices ?? [ribeira, atlantico, sintra];

  static final ribeira = active('o-ribeira', 'Ribeira Seguros');
  static final atlantico = active('o-atlantico', 'Atlântico Mediação');
  static final sintra = withdrawn('o-sintra', 'Sintra Seguros');
  static final porto = pending('o-porto', 'Porto Seguros');

  static RequestableOffice active(
    String id,
    String name, {
    List<String> openTypes = const [],
  }) => RequestableOffice(
    officeId: id,
    officeName: name,
    access: OfficeAccess.active,
    selectable: true,
    grantId: 'g-$id',
    accessSince: DateTime.utc(2026, 11, 12),
    openTypeCodes: openTypes,
  );

  static RequestableOffice withdrawn(String id, String name) =>
      RequestableOffice(
        officeId: id,
        officeName: name,
        access: OfficeAccess.withdrawn,
        selectable: false,
        unavailableReason: OfficeUnavailableReason.withdrawn,
        grantId: 'g-$id',
        withdrawnAt: DateTime.utc(2026, 11, 20),
        previousTypeNames: const ['Multirriscos Habitação'],
      );

  static RequestableOffice pending(String id, String name) => RequestableOffice(
    officeId: id,
    officeName: name,
    access: OfficeAccess.pending,
    selectable: false,
    unavailableReason: OfficeUnavailableReason.pending,
    grantId: 'g-$id',
    requestedAt: DateTime.utc(2026, 12, 1),
  );

  List<RequestableOffice> officeList;
  ClientRequestQuota quotaValue;

  /// Falha a lançar na próxima leitura (só uma vez).
  ClientRequestFailure? failNext;

  /// Falha a lançar em `quota` (fica até ser limpa).
  ClientRequestFailure? quotaFailure;

  /// Falha a lançar em `create` antes de "criar" (só uma vez).
  ClientRequestFailure? createFailure;

  /// Recusa por limite na próxima chamada a `create` (só uma vez).
  ClientRequestsLimited? limitNext;

  /// O servidor cria, mas a resposta perde-se (falha de rede), uma vez.
  bool loseNextResponse = false;

  /// Se não nulo, `create` espera por ele.
  Completer<void>? createGate;

  final List<
    ({
      String idempotencyKey,
      List<String> officeIds,
      List<String> typeCodes,
      String? note,
    })
  >
  createCalls = [];

  /// Envios "no servidor", por chave.
  final Map<String, ({String fingerprint, List<ClientCreatedRequest> rows})>
  sent = {};

  /// Linhas de `get_client_request_batch`, por envio.
  final Map<String, List<ClientRequestBatchRow>> batches = {};

  /// Ligações de `get_my_request_batches`, por pedido.
  final Map<String, MyRequestBatchLink> links = {};

  int officesCalls = 0;
  int quotaCalls = 0;
  final List<({String batchId, String? typeCode})> batchCalls = [];
  final List<List<String>> linkCalls = [];

  Future<void> _step() async {
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  @override
  Future<List<RequestableOffice>> offices() async {
    officesCalls++;
    await _step();
    return List.of(officeList);
  }

  @override
  Future<ClientRequestQuota> quota() async {
    quotaCalls++;
    await _step();
    if (quotaFailure != null) throw quotaFailure!;
    return quotaValue;
  }

  @override
  Future<CreateClientRequestsOutcome> create({
    required String idempotencyKey,
    required List<String> officeIds,
    required List<String> typeCodes,
    String? note,
  }) async {
    createCalls.add((
      idempotencyKey: idempotencyKey,
      officeIds: List.of(officeIds),
      typeCodes: List.of(typeCodes),
      note: note,
    ));
    if (createGate != null) await createGate!.future;
    final f = createFailure;
    if (f != null) {
      createFailure = null;
      throw f;
    }
    final text = note?.trim();
    final fp =
        '${([...officeIds]..sort()).join(',')}|'
        '${([...typeCodes]..sort()).join(',')}|${text ?? ''}';
    final known = sent[idempotencyKey];
    if (known != null) {
      if (known.fingerprint != fp) {
        throw const ClientRequestFailure(
          ClientRequestFailureKind.idempotencyKeyReused,
        );
      }
      return ClientRequestsCreated(known.rows, replayed: true);
    }
    final limit = limitNext;
    if (limit != null) {
      limitNext = null;
      return limit;
    }
    final batchId = 'b${sent.length + 1}';
    final byId = {for (final o in officeList) o.officeId: o};
    final offices = [...officeIds]
      ..sort(
        (a, b) =>
            (byId[a]?.officeName ?? a).compareTo(byId[b]?.officeName ?? b),
      );
    var n = 0;
    final rows = [
      for (final o in offices)
        for (final t in typeCodes)
          ClientCreatedRequest(
            batchId: batchId,
            requestId: '$batchId-r${++n}',
            officeId: o,
            officeName: byId[o]?.officeName ?? o,
            typeCode: t,
            typeName: t,
            createdAt: DateTime.utc(2026, 12, 3, 10, 32),
          ),
    ];
    sent[idempotencyKey] = (fingerprint: fp, rows: rows);
    if (loseNextResponse) {
      loseNextResponse = false;
      throw const ClientRequestFailure(ClientRequestFailureKind.network);
    }
    return ClientRequestsCreated(rows);
  }

  @override
  Future<List<ClientRequestBatchRow>> batch(
    String batchId, {
    String? typeCode,
  }) async {
    batchCalls.add((batchId: batchId, typeCode: typeCode));
    await _step();
    return [
      for (final r in batches[batchId] ?? const <ClientRequestBatchRow>[])
        if (typeCode == null || r.typeCode == typeCode) r,
    ];
  }

  @override
  Future<Map<String, MyRequestBatchLink>> myRequestBatches(
    List<String> requestIds,
  ) async {
    linkCalls.add(List.of(requestIds));
    await _step();
    return {
      for (final id in requestIds)
        if (links[id] != null) id: links[id]!,
    };
  }
}
