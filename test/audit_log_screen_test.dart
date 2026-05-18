import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/features/settings/audit_log_screen.dart';
import 'package:focus_flutter/shared/services/audit_log_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AuditLogService.instance.clear();
  });

  testWidgets('AuditLogScreen shows entries', (tester) async {
    await AuditLogService.instance.add(category: 'sync', action: 'Sync now requested', atMs: 100);
    await AuditLogService.instance.add(category: 'restore', action: 'Import backup (file)', atMs: 200);

    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: AuditLogScreen(),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Audit log'), findsOneWidget);
    expect(find.text('Import backup (file)'), findsOneWidget);
    expect(find.text('Sync now requested'), findsOneWidget);

    // Filter to Sync should hide restore entry.
    await tester.tap(find.text('Sync'));
    await tester.pumpAndSettle();

    expect(find.text('Import backup (file)'), findsNothing);
    expect(find.text('Sync now requested'), findsOneWidget);
  });
}
