import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flutter/shared/services/drive_sync_service.dart';

void main() {
  test('uploadLatest completes and returns a bool', () async {
    final svc = DriveSyncService.instance;
    final ok = await svc.uploadLatest('{"test":"x"}', allowDailySnapshot: false);
    expect(ok, isA<bool>());
  }, timeout: Timeout(Duration(seconds: 30)));

  test('downloadLatest completes (may be null)', () async {
    final svc = DriveSyncService.instance;
    await svc.downloadLatest();
  }, timeout: Timeout(Duration(seconds: 30)));
}
