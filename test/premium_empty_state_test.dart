import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/premium_empty_state.dart';

void main() {
  testWidgets('PremiumEmptyState renders title/message and actions', (tester) async {
    var tapped = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: PremiumEmptyState(
              icon: const Icon(Icons.search_off),
              title: 'Nothing here',
              message: 'Try again later',
              actions: [
                ElevatedButton(
                  onPressed: () => tapped++,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Nothing here'), findsOneWidget);
    expect(find.text('Try again later'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('PremiumEmptyState can render without CyberCard wrapper', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PremiumEmptyState(
            icon: Icon(Icons.info_outline),
            title: 'Empty',
            wrapInCard: false,
          ),
        ),
      ),
    );

    // Not asserting internal styling; just ensure the widget tree builds.
    expect(find.text('Empty'), findsOneWidget);
  });
}
