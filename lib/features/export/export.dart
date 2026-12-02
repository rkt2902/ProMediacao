// Exportação da ficha (004a, tarefa 5): PDF A4 e Excel gerados na app a
// partir do [FormSnapshot] (`FormController.snapshot`), sem pedidos de rede
// nem cópias no servidor. O registo da auditoria
// (`FormController.registerExport`) é do ecrã, não daqui.
//
// API:
//   buildFormPdf(snapshot)   -> ExportFile (application/pdf)
//   buildFormXlsx(snapshot)  -> ExportFile (.xlsx)
//   deliverExport(file)      -> descarga no navegador; "Guardar como" do
//                               sistema nas outras plataformas.
// Revisão por item (coluna "Revisão" de "Documentos recebidos" e da folha
// Documentos): `reviews` = mapa id do item do pedido -> [ExportReview]. A
// tarefa 4 constrói-o a partir do `ReviewController`:
//   {for (final i in reviewController.items)
//     i.requestItemId: switch (i.status) {
//       ReviewStatus.aceite => ExportReview.accepted,
//       ReviewStatus.pedidoDeNovo => ExportReview.reopened,
//       ReviewStatus.porRever => ExportReview.toReview,
//     }}
// (a chave é `ReviewItemRow.requestItemId`, igual a `ResponseRow.requestItemId`
// do snapshot). Sem `reviews` a coluna chama-se "Estado" e mostra o estado da
// resposta (Respondido, Sem resposta...).
// Ambas aceitam, em nomeado, `exportedBy` (nome de quem exporta, para o
// cabeçalho e a nota de pontos por resolver) e `now` (para testes).
//
// Nome do ficheiro (5.1): `<tipo>-<aaaa-mm-dd>.pdf|.xlsx`, com o código do
// tipo de seguro (ex.: `automovel-2026-11-30.pdf`) e a data local da
// exportação. Sem nome do cliente, do mediador nem do escritório: os dados
// pessoais ficam dentro do ficheiro, não no nome (que fica em históricos de
// descargas e em listas de ficheiros recentes).
//
// Pontos por resolver (5.3a): obrigatórios em falta, conflitos e coberturas
// por associar saem marcados "EM FALTA" / "EM CONFLITO" no PDF e com o estado
// na folha. Defesa contra fórmulas (5.5): texto que começa por = + - @ vai
// como texto literal (inlineStr + quotePrefix).
library;

import 'dart:typed_data';

import '../mediator/application/form_controller.dart';
import 'export_content.dart';
import 'export_file.dart';
import 'pdf_builder.dart';
import 'xlsx_builder.dart';

export 'deliver.dart' show deliverExport;
export 'export_content.dart' show ExportReview;
export 'export_file.dart' show ExportFile;

const String pdfMimeType = 'application/pdf';
const String xlsxMimeType =
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

Future<ExportFile> buildFormPdf(
  FormSnapshot s, {
  String? exportedBy,
  Map<String, ExportReview>? reviews,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final content = ExportContent.from(s, reviews: reviews);
  final name = exportFileName(s.detail, at, 'pdf');
  final bytes = await renderPdf(
    content: content,
    fileName: name,
    exportedAt: at,
    exportedBy: exportedBy,
  );
  return ExportFile(fileName: name, mimeType: pdfMimeType, bytes: bytes);
}

Future<ExportFile> buildFormXlsx(
  FormSnapshot s, {
  String? exportedBy,
  Map<String, ExportReview>? reviews,
  DateTime? now,
}) async {
  final at = now ?? DateTime.now();
  final Uint8List bytes = buildXlsx(
    ExportContent.from(s, reviews: reviews),
    exportedAt: at,
  );
  return ExportFile(
    fileName: exportFileName(s.detail, at, 'xlsx'),
    mimeType: xlsxMimeType,
    bytes: bytes,
  );
}
