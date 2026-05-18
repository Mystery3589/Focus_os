import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/main.dart';
import 'package:focus_flutter/shared/models/user_stats.dart';

void main() {
  testWidgets('MyApp shows perf overlay + rebuild HUD when devPerfOverlay is enabled (debug only)', (tester) async {
    final stats = UserStats.initial().copyWith(
      ui: UiSettings.defaults.copyWith(devPerfOverlay: true),
    );

    SharedPreferences.setMockInitialValues({
      'soloLevelUpUserStats': jsonEncode(stats.toJson()),
    });

    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    // Flutter's built-in overlay should be present when MaterialApp.showPerformanceOverlay is true.
    expect(find.byType(PerformanceOverlay), findsOneWidget);

    // Our HUD should be present.
    expect(find.textContaining('Rebuilds/s:'), findsOneWidget);
  });
}
