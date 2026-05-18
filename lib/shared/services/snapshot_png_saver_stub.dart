import 'dart:typed_data';

/// Stub implementation used on platforms where we don't support saving via file system.
Future<String?> savePngBytesImpl({
  required Uint8List bytes,
  required String suggestedFileName,
}) async {
  return null;
}
