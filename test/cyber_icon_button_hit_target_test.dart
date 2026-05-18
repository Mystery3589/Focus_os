import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/cyber_icon_button.dart';

void main() {
  testWidgets('CyberIconButton clamps to 44×44 on touch platforms', (tester) async {
    const key = ValueKey('cyber-icon-button');

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        home: Scaffold(
          body: CyberIconButton.icon(
            key: key,
            iconData: Icons.add,
            tooltip: 'Add',
            onPressed: () {},
          ),
        ),
      ),
    );

    final surfaceFinder = find.descendant(
      of: find.byKey(key),
      matching: find.byType(AnimatedContainer),
    );
    expect(surfaceFinder, findsOneWidget);

    final surfaceSize = tester.getSize(surfaceFinder);
    expect(surfaceSize.width, greaterThanOrEqualTo(44));
    expect(surfaceSize.height, greaterThanOrEqualTo(44));
  });

  testWidgets('CyberIconButton keeps compact default size on desktop platforms', (tester) async {
    const key = ValueKey('cyber-icon-button');

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        home: Scaffold(
          body: CyberIconButton.icon(
            key: key,
            iconData: Icons.add,
            tooltip: 'Add',
            onPressed: () {},
          ),
        ),
      ),
    );

    final surfaceFinder = find.descendant(
      of: find.byKey(key),
      matching: find.byType(AnimatedContainer),
    );
    expect(surfaceFinder, findsOneWidget);

    final surfaceSize = tester.getSize(surfaceFinder);
    expect(surfaceSize.width, 36);
    expect(surfaceSize.height, 36);
  });
}
