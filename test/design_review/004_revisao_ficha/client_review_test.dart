@Tags(['design-review'])
library;

// Goldens de revisão de design da 004a (QA, tarefa 7): ecrã do cliente com a
// verificação no envio (dúvida, bloqueio com saída para o mediador),
// confirmação antes de enviar e coberturas pretendidas, com as fontes reais,
// nos três tamanhos e na escala 1.3. Fora da regressão:
//   flutter test --update-goldens test/design_review/004_revisao_ficha

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:promediacao/features/client_requests/presentation/respond_copy.dart';
import 'package:promediacao/features/extraction/extraction.dart';
import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/domain/reopen_models.dart';
import 'package:promediacao/features/requests/domain/request_models.dart';
import 'package:promediacao/features/requests/domain/response_models.dart';

import '../../features/client_requests/client_requests_test_helpers.dart';
import '../../features/client_requests/fake_document_picker.dart';
import '../../features/requests/fake_extraction_engine.dart';
import '../../features/requests/fake_requests_repository.dart';
import '../../features/requests/fake_responses_repository.dart';
import '../003_responde_pedido/review_helpers.dart';

const _id = FakeResponsesRepository.requestId;
const _cc = FakeResponsesRepository.itemCc;
const _carta = FakeResponsesRepository.itemCarta;

const _variants = <String, (Size, double)>{
  'telemovel': (Size(390, 844), 1.0),
  'tablet': (Size(768, 1024), 1.0),
  'desktop': (Size(1280, 800), 1.0),
  'telemovel-1.3': (Size(390, 844), 1.3),
};

ResponseRow _doc(String id, int pos, String label) => ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: id,
  position: pos,
  itemKind: ItemKind.document,
  label: label,
  state: ItemResponseState.toAnswer,
  files: const [],
);

const _wishesRow = ResponseRow(
  kind: ResponseRowKind.item,
  requestItemId: 'i-wishes',
  position: 3,
  itemKind: ItemKind.data,
  label: 'Coberturas pretendidas',
  state: ItemResponseState.toAnswer,
  files: [],
);

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Carta com uma foto desfocada (dúvida) e CC fora de validade (bloqueio).
Future<FakeResponsesRepository> _verification(
  WidgetTester tester,
  Size size,
  double scale,
) async {
  await loadReviewFonts();
  setTextScale(tester, scale);
  final engine = FakeExtractionEngine()
    ..quick['CC verso.jpg'] = const FileCheck(
      issues: [CheckIssue.ccForaValidade],
    )
    ..quick['Carta frente.jpg'] = const FileCheck(
      issues: [CheckIssue.desfocada],
    );
  final responses =
      FakeResponsesRepository(
          rows: [
            _doc(_cc, 1, 'Dados do tomador (Cartão de Cidadão)'),
            _doc(_carta, 2, 'Carta de condução'),
            _wishesRow,
          ],
          progressRow: FakeResponsesRepository.sampleProgress(),
        )
        ..contacts = const RequestContacts(
          officeName: 'Ribeira Seguros',
          mediatorName: 'Ana Martins',
          mediatorEmail: 'ana.martins@ribeira.exemplo.pt',
          mediatorPhone: '912 345 678',
        );
  final picker = FakeDocumentPicker()
    ..next = [PickedDocument.bytes('CC verso.jpg', jpegBytes())];
  await pumpClient(
    tester,
    requests: FakeRequestsRepository()..details[_id] = detail(id: _id),
    location: '/cliente/pedidos/$_id',
    responses: responses,
    picker: picker,
    engine: engine,
    size: size,
  );
  await _tap(tester, find.text(RespondCopy.chooseFile).first);
  picker.next = [PickedDocument.bytes('Carta frente.jpg', jpegBytes(20))];
  await _tap(tester, find.text(RespondCopy.chooseFile).at(1));
  await _tap(tester, find.text('Danos no seu carro (danos próprios)'));
  await _tap(tester, find.text('Vidros partidos'));
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
  return responses;
}

void main() {
  for (final v in _variants.entries) {
    testWidgets('cliente-verificar-${v.key}', skip: skipReview, (tester) async {
      await _verification(tester, v.value.$1, v.value.$2);
      await scrollToTop(tester);
      await shoot(tester, 'cliente-verificar-${v.key}');
    });
  }
  for (final v in ['telemovel', 'desktop']) {
    testWidgets('cliente-verificar-completo-$v', skip: skipReview, (
      tester,
    ) async {
      final (size, scale) = _variants[v]!;
      await _verification(tester, size, scale);
      await growToFullPage(tester);
      await shoot(tester, 'cliente-verificar-completo-$v');
    });
  }
}
