import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'file_bytes_stub.dart'
    if (dart.library.js_interop) 'file_bytes_web.dart'
    if (dart.library.html) 'file_bytes_web.dart'
    if (dart.library.io) 'file_bytes_io.dart' as platform_bytes;

Future<Uint8List?> readPlatformFileBytes(PlatformFile file) {
  return platform_bytes.readBytes(file);
}