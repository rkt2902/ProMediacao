import 'package:promediacao/features/requests/application/file_preparation.dart';
import 'package:promediacao/features/requests/data/document_picker.dart';

/// "Escolher ficheiro" e "Tirar foto" para os testes: devolve o que lá
/// estiver em [next] / [photo] (e [cameraDenied] lança a recusa).
class FakeDocumentPicker implements DocumentPicker {
  List<PickedDocument> next = const [];
  PickedDocument? photo;
  bool cameraDenied = false;
  int pickCalls = 0;
  int photoCalls = 0;

  @override
  Future<List<PickedDocument>> pickFiles() async {
    pickCalls++;
    final files = next;
    next = const [];
    return files;
  }

  @override
  Future<PickedDocument?> takePhoto() async {
    photoCalls++;
    if (cameraDenied) throw const CameraDeniedException();
    return photo;
  }
}
