import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/services/audit_log_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuditLogService.instance.clear();
  });

  test('adds and lists newest-first', () async {
    await AuditLogService.instance.add(
      category: 'sync',
      action: 'Upload now',
      details: 'ok',
      atMs: 10,
    );
    await AuditLogService.instance.add(
      category: 'restore',
      action: 'Import backup',
      details: 'file.json',
      atMs: 20,
    );

    final entries = await AuditLogService.instance.list();
    expect(entries.length, 2);
    expect(entries.first.action, 'Import backup');
    expect(entries.last.action, 'Upload now');
  });

  test('trims to maxEntries', () async {
    for (int i = 0; i < AuditLogService.maxEntries + 10; i++) {
      await AuditLogService.instance.add(
        category: 'data',
        action: 'Entry $i',
        atMs: i,
      );
    }

    final entries = await AuditLogService.instance.list();
    expect(entries.length, AuditLogService.maxEntries);
    expect(entries.first.action, 'Entry ${AuditLogService.maxEntries + 9}');
  });
}
