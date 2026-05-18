import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/services/mission_details_service.dart';
import 'package:focus_flutter/shared/services/mission_summary_service.dart';

void main() {
  test('Mission summary includes key mission fields and stats', () {
    final quest = Quest(
      id: 'q1',
      title: 'Write Chapter 1',
      description: 'Draft the outline and first 2 pages.',
      reward: 'Victory lap',
      progress: 30,
      difficulty: 'A',
      priority: 'High',
      expiry: 'None',
      expReward: 120,
      statPointsReward: 2,
      goldReward: 50,
      active: true,
      completed: false,
      domain: 'mind',
      skillId: 's1',
      startDateMs: DateTime(2026, 1, 2).millisecondsSinceEpoch,
      dueDateMs: DateTime(2026, 1, 10).millisecondsSinceEpoch,
      expectedMinutes: 45,
      frequency: 'daily',
      lastPenaltyDate: null,
    );

    final stats = MissionDetailsStats(
      last7DaysMinutes: 42,
      last7DaysSessions: 3,
      lookbackMinutes: 300,
      lookbackSessions: 12,
      bestHour: 13,
      bestWeekday: DateTime.tuesday,
    );

    final text = MissionSummaryService.build(
      quest: quest,
      stats: stats,
      rollupSubMissions: true,
      skillName: 'Writing',
    );

    expect(text, contains('Mission: Write Chapter 1'));
    expect(text, contains('Status: Active (Progress: 30%)'));
    expect(text, contains('Priority: High  Difficulty: A'));
    expect(text, contains('Domain: Mind  Skill: Writing'));
    expect(text, contains('Expected: 45 min  Frequency: Daily'));
    expect(text, contains('Start: 2026-01-02  Due: 2026-01-10'));
    expect(text, contains('Includes sub-missions: yes'));

    expect(text, contains('Notes: Draft the outline and first 2 pages.'));

    expect(text, contains('Focus (last 7d): 42 min across 3 sessions'));
    expect(text, contains('Best patterns (30d): best hour 1 PM, best day Tue'));
    expect(text, contains('(from 300 min / 12 sessions)'));

    expect(text, contains('Rewards: 120 XP • 2 SP • 50 gold • Victory lap'));
  });

  test('Mission summary omits notes when description is blank', () {
    final quest = Quest(
      id: 'q2',
      title: 'Meditate',
      description: '   ',
      reward: '',
      progress: 0,
      difficulty: 'C',
      priority: 'Medium',
      expiry: 'None',
      expReward: 0,
      statPointsReward: 0,
      active: false,
      completed: false,
    );

    final stats = MissionDetailsStats(
      last7DaysMinutes: 0,
      last7DaysSessions: 0,
      lookbackMinutes: 0,
      lookbackSessions: 0,
      bestHour: null,
      bestWeekday: null,
    );

    final text = MissionSummaryService.build(
      quest: quest,
      stats: stats,
      rollupSubMissions: false,
      skillName: null,
    );

    expect(text, isNot(contains('Notes:')));
    expect(text, contains('Best patterns (30d): best hour —, best day —'));
  });
}
