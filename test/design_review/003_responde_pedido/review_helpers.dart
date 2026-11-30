// Goldens de revisão de design da 003 (tarefa 6). Não são regressão: os
// renders mudam entre Linux e Windows. Só correm com `--update-goldens`:
//   flutter test --update-goldens test/design_review/003_responde_pedido
//
// Ajudantes de base (fontes, tamanhos, `shoot`, página inteira) e fixtures
// da 002 vêm de `../002_novo_pedido/review_helpers.dart`; aqui ficam as
// fixtures do `03-design.md` da 003.
import 'dart:async';
import 'dart:typed_data';

import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../features/requests/fake_responses_repository.dart';

export '../002_novo_pedido/review_helpers.dart';

const kb = 1024;

ResponseFile file(
  String link,
  String name, {
  required int size,
  bool sent = false,
  bool archive = false,
  DateTime? added,
  DateTime? removedAt,
}) => ResponseFile(
  linkId: link,
  fileId: 'file-$link',
  name: removedAt == null ? name : null,
  mimeType: name.toLowerCase().endsWith('.pdf') ? FileMime.pdf : FileMime.jpeg,
  sizeBytes: size,
  addedAt: added ?? DateTime.utc(2026, 11, 29, 10, 51),
  fromArchive: archive,
  storagePath: removedAt == null ? 'u/$link.jpg' : null,
  sent: sent,
  removedAt: removedAt,
);

ResponseRow _row(
  String id,
  int pos,
  ItemKind kind,
  String label,
  ItemResponseState state, {
  List<ResponseFile> files = const [],
  String? text,
}) => ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: id,
  position: pos,
  itemKind: kind,
  label: label,
  state: state,
  textValue: text,
  textUpdatedAt: text == null ? null : DateTime.utc(2026, 11, 30, 10, 42),
  files: files,
);

const morada = 'Rua de Santa Catarina, 312, 3.º Esq.\n4000-447 Porto';
const coberturas =
    'Danos próprios com franquia de 2%, quebra de vidros e assistência em '
    'viagem. Condutor habitual: eu.';
const cartaLonga =
    'carta_conducao_maria_do_carmo_figueiredo_2019_digitalizada.pdf';

const _todo = ItemResponseState.toAnswer;
const _done = ItemResponseState.answered;

/// Automóvel da 002 (itens i1..i6 de `automovelDetail`), com as condições
/// particulares. [stage]: meio (3 de 6), inicio (0), tudo (6 de 6),
/// condicoes (condições carregadas, 4 cobertos), enviado (leitura).
List<ResponseRow> automovelRows(String stage) {
  final sent = stage == 'enviado';
  final cc = file(
    'l-cc',
    'Cartão de Cidadão - frente e verso.jpg',
    size: 820 * kb,
    archive: true,
    sent: sent,
  );
  final carta = file('l-carta', cartaLonga, size: 1843 * kb, sent: sent);
  final dua = [
    file('l-dua1', 'DUA frente.jpg', size: 640 * kb, sent: sent),
    file('l-dua2', 'DUA verso.jpg', size: 610 * kb, sent: sent),
  ];
  final fotos = [
    for (final (i, n) in [
      'Frente.jpg',
      'Traseira.jpg',
      'Lado esquerdo.jpg',
      'Lado direito.jpg',
    ].indexed)
      file('l-f$i', n, size: (690 + i * 20) * kb, sent: sent),
  ];
  final inicio = stage == 'inicio';
  final tudo = stage == 'tudo' || sent;
  final cond = stage == 'condicoes';
  final docState = cond ? ItemResponseState.covered : null;
  return [
    if (!sent)
      ResponseRow(
        kind: ResponseRowKind.conditions,
        position: 0,
        state: cond ? _done : _todo,
        files: cond
            ? [
                file(
                  'l-cond',
                  'Condições particulares Fidelidade 2025.pdf',
                  size: 2458 * kb,
                ),
              ]
            : const [],
      ),
    _row(
      'i1',
      1,
      ItemKind.document,
      'Dados do tomador (Cartão de Cidadão)',
      docState ?? (inicio ? _todo : _done),
      files: inicio ? const [] : [cc],
    ),
    _row(
      'i2',
      2,
      ItemKind.data,
      'Morada',
      inicio ? _todo : _done,
      text: inicio ? null : morada,
    ),
    _row(
      'i3',
      3,
      ItemKind.document,
      'Carta de condução',
      docState ?? (inicio ? _todo : _done),
      files: inicio ? const [] : [carta],
    ),
    _row(
      'i4',
      4,
      ItemKind.document,
      'Documento Único Automóvel (DUA / livrete)',
      docState ?? (tudo ? _done : _todo),
      files: tudo ? dua : const [],
    ),
    _row(
      'i5',
      5,
      ItemKind.data,
      'Coberturas pretendidas',
      tudo || cond ? _done : _todo,
      text: tudo || cond ? coberturas : null,
    ),
    _row(
      'i6',
      6,
      ItemKind.document,
      'Fotografias do veículo (frente, traseira e lados)',
      docState ?? (tudo ? _done : _todo),
      files: tudo ? fotos : const [],
    ),
  ];
}

RequestProgress automovelProgress(String stage, {String requestId = 'r-auto'}) {
  final sent = stage == 'enviado';
  final cond = stage == 'condicoes';
  return RequestProgress(
    requestId: requestId,
    stage: sent ? RequestStage.documentsSent : RequestStage.created,
    documentsSentAt: sent ? DateTime.utc(2026, 11, 29, 11, 5) : null,
    itemCount: 6,
    requiredCount: cond ? 2 : 6,
    answeredCount: switch (stage) {
      'inicio' => 0,
      'meio' => 3,
      'condicoes' => 1,
      _ => 6,
    },
    covered: cond,
    fileCount: sent ? 8 : null,
    byteCount: sent ? 6920 * kb : null,
  );
}

/// Sugestão do arquivo no Cartão de Cidadão (4.1).
ArchiveSuggestion ccSuggestion() => ArchiveSuggestion(
  requestItemId: 'i1',
  fileId: 'f-arq',
  originalName: 'Cartão de Cidadão - frente e verso.jpg',
  mimeType: FileMime.jpeg,
  sizeBytes: 820 * kb,
  uploadedAt: DateTime.utc(2026, 11, 24, 9),
  sourceTypeName: 'Saúde',
  sourceSentAt: DateTime.utc(2026, 11, 24, 9),
);

/// Respostas com progresso por pedido (Os meus pedidos lê vários).
class MultiProgressResponses extends FakeResponsesRepository {
  MultiProgressResponses(this.byId, {super.rows, super.progressRow});

  final Map<String, RequestProgress> byId;

  @override
  Future<Map<String, RequestProgress>> progress(List<String> ids) async => {
    for (final id in ids)
      if (byId[id] != null) id: byId[id]!,
  };
}

/// Storage que para a meio (45%) até [gate] acabar.
class HeldStorage extends FakeFileStorage {
  final Completer<void> gate = Completer<void>();

  @override
  Future<void> upload(
    String path,
    Uint8List bytes, {
    required String contentType,
    void Function(double progress)? onProgress,
  }) async {
    onProgress?.call(0.45);
    await gate.future;
    onProgress?.call(1);
  }

  @override
  Future<void> remove(List<String> paths) async {}
}
