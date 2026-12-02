// Entrega do ficheiro ao utilizador. No navegador, descarga por `<a download>`
// a partir de um Blob local; nas outras plataformas, a janela "Guardar como"
// do sistema (o utilizador escolhe onde). Em nenhum caso o ficheiro passa
// pelo servidor.
export 'deliver_other.dart' if (dart.library.js_interop) 'deliver_web.dart';
