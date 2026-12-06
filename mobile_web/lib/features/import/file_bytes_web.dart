import 'dart:typed_data';
import 'package:cross_file/cross_file.dart';
import 'package:file_picker/file_picker.dart';

Future<Uint8List?> readBytes(PlatformFile file) async {
  if (file.path != null && file.path!.isNotEmpty) {
    return XFile(file.path!).readAsBytes();
  }
  return null;
}