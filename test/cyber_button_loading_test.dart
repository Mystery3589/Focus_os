import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/cyber_button.dart';

void main() {
  testWidgets('CyberButton shows spinner and disables onPressed when loading', (tester) async {
    var pressed = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: CyberButton(
              text: 'Continue',
              onPressed: () => pressed++,
              isLoading: true,
            ),
          ),
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    final elevatedFinder = find.descendant(
      of: find.byType(CyberButton),
      matching: find.byType(ElevatedButton),
    );
    expect(elevatedFinder, findsOneWidget);

    final elevated = tester.widget<ElevatedButton>(elevatedFinder);
    expect(elevated.onPressed, isNull);

    await tester.tap(find.byType(CyberButton));
    await tester.pump();
    expect(pressed, 0);
  });

  testWidgets('CyberButton enforces >=44px height on touch platforms', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: Center(
            child: CyberButton(
              text: 'Start',
              onPressed: () {},
            ),
          ),
        ),
      ),
    );

    final elevatedFinder = find.descendant(
      of: find.byType(CyberButton),
      matching: find.byType(ElevatedButton),
    );
    expect(elevatedFinder, findsOneWidget);

    final size = tester.getSize(elevatedFinder);
    expect(size.height, greaterThanOrEqualTo(44));
  });
}
