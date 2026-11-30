import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../application/file_preparation.dart';

/// A câmara foi recusada (permissão negada): o ecrã mostra o aviso com
/// "Escolher ficheiro" como alternativa.
class CameraDeniedException implements Exception {
  const CameraDeniedException();
}

/// "Escolher ficheiro" e "Tirar foto". Os bytes só se leem depois de ver o
/// tamanho (entrada máxima de 25 MB, spec 2.6).
abstract interface class DocumentPicker {
  /// Vários ficheiros (PDF, JPG, PNG, HEIC). Vazio = cancelou.
  Future<List<PickedDocument>> pickFiles();

  /// Câmara do aparelho. `null` = cancelou. Lança [CameraDeniedException].
  Future<PickedDocument?> takePhoto();
}

/// Implementação com `file_picker` (ficheiros) e `image_picker` (câmara).
/// Na web a câmara abre o `<input capture>` do navegador (no desktop cai no
/// seletor de ficheiros; o ecrã só mostra "Tirar foto" em telemóvel).
class PlatformDocumentPicker implements DocumentPicker {
  PlatformDocumentPicker({ImagePicker? imagePicker})
    : _images = imagePicker ?? ImagePicker();

  final ImagePicker _images;

  @override
  Future<List<PickedDocument>> pickFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: FilePreparer.pickerExtensions,
    );
    return [for (final f in files) _fromXFile(f.xFile)];
  }

  @override
  Future<PickedDocument?> takePhoto() async {
    try {
      // Sem `imageQuality`/`maxWidth`: a redução é sempre a nossa (2.3).
      final x = await _images.pickImage(
        source: ImageSource.camera,
        requestFullMetadata: false,
      );
      return x == null ? null : _fromXFile(x);
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied') || e.code.contains('denied')) {
        throw const CameraDeniedException();
      }
      rethrow;
    }
  }

  static PickedDocument _fromXFile(XFile x) => PickedDocument(
    name: x.name,
    mimeType: x.mimeType,
    length: x.length,
    read: x.readAsBytes,
  );
}

/// "Tirar foto" só onde há câmara provável (telemóvel e tablet; na web o
/// ecrã decide também pelo tamanho).
bool get platformMayHaveCamera =>
    kIsWeb ||
    defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS;
