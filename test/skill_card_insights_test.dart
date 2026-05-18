import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/skill.dart';
import 'package:focus_flutter/shared/widgets/skill_card.dart';

void main() {
  testWidgets('SkillCard renders best day/time chips', (tester) async {
    final skill = SkillGoal(
      id: 's1',
      title: 'Deep Work',
      description: null,
      missions: const [],
      level: 1,
      exp: 0,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SkillCard(
            skill: skill,
            completedMissions: 0,
            totalMissions: 0,
            missionProgress: 0,
            xpProgress: 0,
            xpToNext: 100,
            bestDayLabel: 'Mon',
            bestTimeLabel: '9am–10am',
            insightsWindowDays: 28,
            missionTiles: const [],
            onEdit: () {},
            onDelete: () {},
            onAddMission: () {},
          ),
        ),
      ),
    );

    expect(find.text('Best day'), findsOneWidget);
    expect(find.text('Mon'), findsOneWidget);
    expect(find.text('Best time'), findsOneWidget);
    expect(find.text('9am–10am'), findsOneWidget);
    expect(find.text('28d'), findsNWidgets(2));
  });
}
