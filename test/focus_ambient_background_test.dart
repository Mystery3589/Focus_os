import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/features/focus/widgets/focus_ambient_background.dart';

void main() {
  testWidgets('FocusAmbientBackground is disabled when Reduce Motion is enabled', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: const Scaffold(
            body: FocusAmbientBackground(mode: FocusAmbientMode.running),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('focusAmbientBackground-disabled')), findsOneWidget);
    expect(find.byKey(const ValueKey('focusAmbientBackground-running')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('FocusAmbientBackground shows the correct mode key when enabled', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: FocusAmbientBackground(mode: FocusAmbientMode.runningRemote),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('focusAmbientBackground-runningRemote')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
