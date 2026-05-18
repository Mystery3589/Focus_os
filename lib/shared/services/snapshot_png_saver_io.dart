import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';

Future<String?> savePngBytesImpl({
  required Uint8List bytes,
  required String suggestedFileName,
}) async {
  String normalizeName(String s) {
    final trimmed = s.trim().isEmpty ? 'analytics_snapshot.png' : s.trim();
    return trimmed.toLowerCase().endsWith('.png') ? trimmed : '$trimmed.png';
  }

  final fileName = normalizeName(suggestedFileName);

  try {
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Save snapshot image',
      fileName: fileName,
      type: FileType.custom,
      allowedExtensions: const ['png'],
    );

    if (path == null) return null; // user cancelled

    final filePath = path.toLowerCase().endsWith('.png') ? path : '$path.png';
    final f = File(filePath);
    await f.writeAsBytes(bytes, flush: true);
    return filePath;
  } catch (_) {
    // Fallback: save to app documents directory.
    final dir = await getApplicationDocumentsDirectory();
    final sep = Platform.pathSeparator;
    final safeName = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    final filePath = '${dir.path}$sep$safeName';
    final f = File(filePath);
    await f.writeAsBytes(bytes, flush: true);
    return filePath;
  }
}
