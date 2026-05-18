import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/widgets/analytics_snapshot_card.dart';

void main() {
  testWidgets('AnalyticsSnapshotCard renders key fields', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: AnalyticsSnapshotCard(
              title: 'Analytics',
              rangeLabel: '30D',
              generatedAt: DateTime(2026, 4, 12, 9, 15),
              focusMinutes: 123,
              sessions: 9,
              points: 456,
              consistencyPct: 80,
              bestLabel: 'Wk 4/7',
              bestMinutes: 60,
            ),
          ),
        ),
      ),
    );

    expect(find.text('Analytics'), findsOneWidget);
    expect(find.text('30D'), findsOneWidget);

    expect(find.text('Focus'), findsOneWidget);
    expect(find.text('123m'), findsOneWidget);

    expect(find.text('Sessions'), findsOneWidget);
    expect(find.text('9'), findsOneWidget);

    expect(find.text('Points'), findsOneWidget);
    expect(find.text('456'), findsOneWidget);

    expect(find.text('Consistency'), findsOneWidget);
    expect(find.text('80%'), findsOneWidget);

    expect(find.textContaining('Generated:'), findsOneWidget);
  });
}
