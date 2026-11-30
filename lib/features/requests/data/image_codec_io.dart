import 'image_codec.dart';
import 'image_codec_dart.dart';

/// Fora da web: codec em Dart (JPEG e PNG; HEIC dá [ImageDecodeException]).
ImageCodec platformImageCodec() => const DartImageCodec();
