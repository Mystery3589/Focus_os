import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flutter/shared/services/drive_sync_service.dart';

void main() {
  test('DriveSyncService schedule and flush do not throw', () async {
    final svc = DriveSyncService.instance;

    // Schedule a small payload and flush immediately.
    svc.scheduleAutoUploadLatest('{"test":"payload"}');

    // flushPendingAutoUploadLatest should complete (best-effort) without throwing.
    await svc.flushPendingAutoUploadLatest();
  }, timeout: Timeout(Duration(seconds: 20)));
}
