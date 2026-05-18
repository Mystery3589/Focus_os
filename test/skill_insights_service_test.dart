import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/services/skill_insights_service.dart';

FocusSessionLogEntry _log({
  required String id,
  required String questId,
  required DateTime start,
  required DateTime end,
  String? difficulty,
}) {
  return FocusSessionLogEntry(
    id: id,
    questId: questId,
    startedAt: start.millisecondsSinceEpoch,
    endedAt: end.millisecondsSinceEpoch,
    segments: const [],
    totalMs: end.difference(start).inMilliseconds,
    earnedExp: 10,
    difficulty: difficulty,
    questTitle: null,
  );
}

void main() {
  Quest quest({
    required String id,
    required String title,
    required String skillId,
    String? parentQuestId,
  }) {
    return Quest(
      id: id,
      title: title,
      description: '',
      reward: '',
      progress: 0,
      difficulty: 'A',
      priority: 'Medium',
      expiry: '',
      expReward: 0,
      statPointsReward: 0,
      active: true,
      completed: false,
      skillId: skillId,
      expectedMinutes: 25,
      parentQuestId: parentQuestId,
    );
  }

  test('bestWindowBySkillId returns best weekday/hour per skill (windowed, custom ignored)', () {
    // Anchor: Wed Apr 15 2026.
    final now = DateTime(2026, 4, 15, 12);

    final quests = <Quest>[
      quest(id: 'q1', title: 'Mission 1', skillId: 's1'),
      quest(id: 'q2', title: 'Mission 2', skillId: 's2'),
    ];

    // Mon Apr 13 2026 is weekday 1 (Mon). A 30-min session starting at 9:00.
    final mon = DateTime(2026, 4, 13, 9, 0);
    // Tue Apr 14 2026 at 10:00, shorter.
    final tue = DateTime(2026, 4, 14, 10, 0);

    final history = <FocusSessionLogEntry>[
      _log(id: '1', questId: 'q1', start: mon, end: mon.add(const Duration(minutes: 30))),
      _log(id: '2', questId: 'q1', start: tue, end: tue.add(const Duration(minutes: 10))),
      _log(id: '3', questId: 'q2', start: tue, end: tue.add(const Duration(minutes: 25))),
      // Custom should be ignored.
      _log(id: '4', questId: 'custom-1', start: tue, end: tue.add(const Duration(minutes: 99)), difficulty: 'CUSTOM'),
    ];

    final map = SkillInsightsService.bestWindowBySkillId(
      history: history,
      quests: quests,
      now: now,
      windowDays: 28,
    );

    final s1 = map['s1']!;
    expect(s1.bestWeekday, 0); // Mon
    expect(s1.bestHour, 9);

    final s2 = map['s2']!;
    expect(s2.bestWeekday, 1); // Tue
    expect(s2.bestHour, 10);
  });

  test('bestWindowBySkillId respects cutoff window', () {
    final now = DateTime(2026, 4, 15, 12);

    final quests = <Quest>[
      quest(id: 'q1', title: 'Mission 1', skillId: 's1'),
    ];

    final within = DateTime(2026, 4, 15, 8);
    final tooOld = DateTime(2026, 4, 1, 9);

    final history = <FocusSessionLogEntry>[
      _log(id: '1', questId: 'q1', start: tooOld, end: tooOld.add(const Duration(minutes: 60))),
      _log(id: '2', questId: 'q1', start: within, end: within.add(const Duration(minutes: 10))),
    ];

    final map = SkillInsightsService.bestWindowBySkillId(
      history: history,
      quests: quests,
      now: now,
      windowDays: 7,
    );

    final s1 = map['s1']!;
    expect(s1.bestHour, 8);
  });
}
