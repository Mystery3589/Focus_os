import 'dart:typed_data';

import 'snapshot_png_saver_stub.dart' if (dart.library.io) 'snapshot_png_saver_io.dart';

/// Saves PNG bytes to a user-chosen location (where supported).
///
/// Returns the saved file path when successful, or null if cancelled/unsupported.
Future<String?> savePngBytes({
  required Uint8List bytes,
  required String suggestedFileName,
}) {
  return savePngBytesImpl(bytes: bytes, suggestedFileName: suggestedFileName);
}
