import 'package:file_picker/file_picker.dart';

import 'export_file.dart';

/// Fora do navegador: "Guardar como" do sistema (o utilizador escolhe onde).
/// Cancelar não é erro.
Future<void> deliverExport(ExportFile f) async {
  await FilePicker.saveFile(
    fileName: f.fileName,
    bytes: f.bytes,
    mimeType: f.mimeType,
  );
}
