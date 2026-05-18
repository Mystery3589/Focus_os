import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/config/routes.dart';
import 'package:focus_flutter/main.dart';

void main() {
  testWidgets('Navigate main routes (smoke)', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});

    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pump();

    Future<void> go(String path, {Duration extraPump = Duration.zero}) async {
      final captured = <FlutterErrorDetails>[];
      final prevOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        captured.add(details);
      };

      router.go(path);
      await tester.pump();
      // Allow the custom transitions/entrance animations to progress a bit.
      await tester.pump(const Duration(milliseconds: 320));

      // Some screens start background work with timeouts (e.g., Drive sign-in).
      // Give those a chance to complete so the test doesn't fail on pending timers.
      if (extraPump != Duration.zero) {
        await tester.pump(extraPump);
      }

      FlutterError.onError = prevOnError;

      final exception = tester.takeException();

      if (exception != null || captured.isNotEmpty) {
        // ignore: avoid_print
        print('--- Route diagnostics: $path ---');

        if (exception != null) {
          // ignore: avoid_print
          print('tester.takeException(): $exception');
        }

        for (final d in captured) {
          // ignore: avoid_print
          print(d.toString());
        }
      }

      expect(exception, isNull, reason: 'Route $path should not throw');
    }

    await go('/');
    await go('/quests');
    await go('/quests/analytics');
    await go('/focus');
    await go('/stats');
    await go('/calendar');
    await go('/habits');
    await go('/habits/analytics');

    // Legacy redirects should still be safe.
    await go('/workout');
    await go('/combat');
    await go('/inventory');
    await go('/equipment');

    await go('/skills');
    await go('/settings');
    await go('/settings/profile');
    await go('/settings/instructions');
    // Cloud sync screen attempts Drive sign-in with a timeout timer.
    // In widget tests, pending timers at teardown fail the test, so we let it elapse.
    await go('/settings/sync', extraPump: const Duration(seconds: 20));
    await go('/settings/env');
    await go('/settings/display');
    await go('/settings/distractions');
    await go('/settings/app-data');
    await go('/settings/diary-privacy');
    await go('/notes');
    await go('/diary');
    await go('/achievements');
    await go('/ai-inbox');
    await go('/doctrine');
    await go('/allocate-stats');
  });
}
