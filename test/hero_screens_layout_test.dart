import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/features/analytics/analytics_screen.dart';
import 'package:focus_flutter/features/dashboard/dashboard_screen.dart';
import 'package:focus_flutter/features/focus/focus_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpHero(WidgetTester tester, Widget child) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: child,
        ),
      ),
    );

    // Let initial frames and best-effort async loads progress.
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('Dashboard screen does not overflow on phone-sized layout', (WidgetTester tester) async {
    await pumpHero(tester, const DashboardScreen());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Focus screen does not overflow on phone-sized layout', (WidgetTester tester) async {
    await pumpHero(tester, const FocusScreen());
    expect(tester.takeException(), isNull);
  });

  testWidgets('Analytics screen does not overflow on phone-sized layout', (WidgetTester tester) async {
    await pumpHero(tester, const AnalyticsScreen());
    expect(tester.takeException(), isNull);
  });
}
