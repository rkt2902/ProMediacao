// Escolhe o backend: no navegador o motor real, fora dele indisponível.
export 'backend_stub.dart' if (dart.library.js_interop) 'backend_web.dart';
