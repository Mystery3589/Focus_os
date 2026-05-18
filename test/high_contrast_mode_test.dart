import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/main.dart';
import 'package:focus_flutter/shared/models/user_stats.dart';
import 'package:focus_flutter/shared/widgets/cyber_card.dart';

void main() {
  testWidgets('CyberCard increases border width in high-contrast mode', (tester) async {
    Future<double> pumpAndGetBorderWidth({required bool highContrast}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(highContrast: highContrast),
            child: const Material(
              color: Colors.black,
              child: Center(
                child: CyberCard(
                  child: SizedBox(width: 10, height: 10),
                ),
              ),
            ),
          ),
        ),
      );

      final cardContainer = tester.widget<Container>(
        find.byWidgetPredicate(
          (w) {
            if (w is! Container) return false;
            final d = w.decoration;
            if (d is! BoxDecoration) return false;
            if (d.border == null) return false;
            if (d.borderRadius == null) return false;
            return d.borderRadius == BorderRadius.circular(12.0);
          },
        ).first,
      );

      final decoration = cardContainer.decoration as BoxDecoration;
      final border = decoration.border as Border;
      return border.top.width;
    }

    expect(await pumpAndGetBorderWidth(highContrast: false), 1.0);
    expect(await pumpAndGetBorderWidth(highContrast: true), 2.0);
  });

  testWidgets('MyApp wires UiSettings.highContrast into MediaQuery', (tester) async {
    final stats = UserStats.initial().copyWith(
      ui: UiSettings.defaults.copyWith(highContrast: true),
    );

    SharedPreferences.setMockInitialValues({
      'soloLevelUpUserStats': jsonEncode(stats.toJson()),
    });

    await tester.pumpWidget(const ProviderScope(child: MyApp()));
    await tester.pumpAndSettle();

    final mediaQueries = tester.widgetList<MediaQuery>(find.byType(MediaQuery)).toList(growable: false);
    expect(mediaQueries.any((mq) => mq.data.highContrast), true);
  });
}
