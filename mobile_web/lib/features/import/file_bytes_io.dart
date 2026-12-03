import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';

Future<Uint8List?> readBytes(PlatformFile file) async {
  if (file.path != null && file.path!.isNotEmpty) {
    return File(file.path!).readAsBytes();
  }
  return null;
}