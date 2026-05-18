import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/premium_chip.dart';

void main() {
  testWidgets('PremiumChoiceChip wraps tooltip when provided', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PremiumChoiceChip(
            selected: false,
            label: 'Body',
            tooltip: 'Body missions',
            onSelected: (_) {},
          ),
        ),
      ),
    );

    expect(find.byType(ChoiceChip), findsOneWidget);
    expect(find.byType(Tooltip), findsOneWidget);
    expect(find.text('Body'), findsOneWidget);

    final tooltip = tester.widget<Tooltip>(find.byType(Tooltip));
    expect(tooltip.message, 'Body missions');
  });

  testWidgets('PremiumFilterChip calls onSelected and shows icon', (tester) async {
    var tapped = false;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PremiumFilterChip(
            selected: false,
            label: 'Due',
            icon: Icons.calendar_today,
            onSelected: (_) {
              tapped = true;
            },
          ),
        ),
      ),
    );

    expect(find.byType(FilterChip), findsOneWidget);
    expect(find.byIcon(Icons.calendar_today), findsOneWidget);

    await tester.tap(find.text('Due'));
    await tester.pump();

    expect(tapped, isTrue);
  });
}
