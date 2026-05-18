import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/services/mission_details_service.dart';

Quest _quest(
  String id, {
  String? parentQuestId,
}) {
  return Quest(
    id: id,
    title: 'Quest $id',
    description: 'Desc',
    reward: 'Reward',
    progress: 0,
    difficulty: 'C',
    priority: 'Medium',
    expiry: '',
    expReward: 0,
    statPointsReward: 0,
    active: true,
    completed: false,
    parentQuestId: parentQuestId,
  );
}

FocusSessionLogEntry _log(
  String id, {
  required String questId,
  required DateTime start,
  required Duration duration,
  String? difficulty,
}) {
  final end = start.add(duration);
  return FocusSessionLogEntry(
    id: id,
    questId: questId,
    startedAt: start.millisecondsSinceEpoch,
    endedAt: end.millisecondsSinceEpoch,
    segments: const [],
    totalMs: duration.inMilliseconds,
    earnedExp: 0,
    difficulty: difficulty,
  );
}

void main() {
  test('computes last-7-days minutes/sessions and best hour/day', () {
    final now = DateTime(2026, 2, 4, 12);

    final q = _quest('q1');
    final questsById = <String, Quest>{q.id: q};

    final history = <FocusSessionLogEntry>[
      // Outside last-7-days window (last7Start is 2026-01-29 00:00).
      _log(
        's_old',
        questId: q.id,
        start: DateTime(2026, 1, 28, 9),
        duration: const Duration(minutes: 30),
      ),
      // In window.
      _log(
        's1',
        questId: q.id,
        start: DateTime(2026, 1, 29, 9),
        duration: const Duration(minutes: 60),
      ),
      _log(
        's2',
        questId: q.id,
        start: DateTime(2026, 2, 4, 10),
        duration: const Duration(minutes: 15),
      ),
      // Custom logs are excluded.
      _log(
        's_custom',
        questId: 'custom-123',
        start: DateTime(2026, 2, 4, 11),
        duration: const Duration(minutes: 200),
        difficulty: 'CUSTOM',
      ),
    ];

    final stats = MissionDetailsService.compute(
      quest: q,
      history: history,
      questsById: questsById,
      now: now,
      rollupSubMissions: false,
      bestLookbackDays: 30,
    );

    expect(stats.last7DaysSessions, 2);
    expect(stats.last7DaysMinutes, 75);

    // Best patterns computed from lookback window; 60 min @ 9:00 vs 15 min @ 10:00.
    expect(stats.bestHour, 9);
    expect(stats.bestWeekday, DateTime.thursday); // 2026-01-29 is a Thursday.
  });

  test('rolls up child mission logs when enabled', () {
    final now = DateTime(2026, 2, 4, 12);

    final parent = _quest('parent');
    final child = _quest('child', parentQuestId: parent.id);

    final questsById = <String, Quest>{
      parent.id: parent,
      child.id: child,
    };

    final history = <FocusSessionLogEntry>[
      _log(
        's1',
        questId: child.id,
        start: DateTime(2026, 2, 2, 14),
        duration: const Duration(minutes: 40),
      ),
    ];

    final noRollup = MissionDetailsService.compute(
      quest: parent,
      history: history,
      questsById: questsById,
      now: now,
      rollupSubMissions: false,
    );
    expect(noRollup.last7DaysMinutes, 0);
    expect(noRollup.last7DaysSessions, 0);

    final rolledUp = MissionDetailsService.compute(
      quest: parent,
      history: history,
      questsById: questsById,
      now: now,
      rollupSubMissions: true,
    );
    expect(rolledUp.last7DaysMinutes, 40);
    expect(rolledUp.last7DaysSessions, 1);
  });
}
