import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/features/focus/focus_screen.dart';
import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/models/user_stats.dart';
import 'package:focus_flutter/shared/providers/device_identity_provider.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';
import 'package:focus_flutter/shared/services/device_identity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('FocusScreen shows paused banner when session is paused', (WidgetTester tester) async {
    final now = DateTime(2026, 4, 1, 12, 0).millisecondsSinceEpoch;

    final paused = FocusOpenSession(
      id: 'custom-1',
      questId: 'custom-1',
      heading: 'Paused session',
      createdAt: now - 30 * 60 * 1000,
      status: 'paused',
      segments: [
        FocusSegment(startMs: now - 30 * 60 * 1000, endMs: now - 10 * 60 * 1000),
      ],
    );

    final stats = UserStats.initial().copyWith(
      focus: FocusState(
        activeSessionId: 'custom-1',
        openSessions: [paused],
        history: const [],
        settings: FocusSettings.defaultSettings(),
      ),
    );

    final container = ProviderContainer(
      overrides: [
        deviceIdentityProvider.overrideWith((ref) async {
          return const DeviceIdentity(id: 'device-1', label: 'Test device');
        }),
      ],
    );
    addTearDown(container.dispose);

    // Set deterministic user stats before the widget reads from the provider.
    container.read(userProvider.notifier).state = stats;

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: FocusScreen(initialMissionId: 'custom-1'),
        ),
      ),
    );

    // Allow post-frame auto-select logic to run.
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Paused'), findsWidgets);
    expect(find.text('Timer is frozen. Resume when ready.'), findsOneWidget);
    expect(find.byKey(const ValueKey('focusAmbientBackground-paused')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FocusScreen startup callback is safe after dispose', (WidgetTester tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: FocusScreen(),
        ),
      ),
    );

    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.takeException(), isNull);
  });
}
