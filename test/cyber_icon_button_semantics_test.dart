import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/cyber_icon_button.dart';

void main() {
  testWidgets('CyberIconButton uses tooltip as semantics label', (tester) async {
    final handle = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CyberIconButton.icon(
              iconData: Icons.close,
              tooltip: 'Close dialog',
              onPressed: () {},
            ),
          ),
        ),
      );

      final semanticsFinder = find.bySemanticsLabel('Close dialog');
      expect(semanticsFinder, findsOneWidget);
      expect(
        tester.getSemantics(semanticsFinder),
        matchesSemantics(
          label: 'Close dialog',
          hasTapAction: true,
          hasFocusAction: true,
          hasEnabledState: true,
          isEnabled: true,
          isButton: true,
          isFocusable: true,
        ),
      );
    } finally {
      handle.dispose();
    }
  });
}
