import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/user_stats.dart';

void main() {
  test('UserStats JSON roundtrip (backup payload) does not throw', () {
    final original = UserStats.initial().copyWith(
      name: 'Tester',
      level: 3,
      gold: 123,
      notes: const [
        NoteEntry(
          id: 'n1',
          title: 'Hello',
          body: 'World',
          createdAtMs: 1,
          updatedAtMs: 2,
        ),
      ],
      diary: const [
        DiaryEntry(
          id: 'd1',
          date: '2026-01-02',
          body: 'Entry',
          createdAtMs: 3,
          updatedAtMs: 4,
        ),
      ],
      customAchievements: const [
        CustomAchievement(
          id: 'a1',
          title: 'Ship it',
          description: 'Finish the feature',
          reward: Reward(xp: 10, gold: 5),
          createdAtMs: 5,
          completedAtMs: 6,
          rewardClaimedAtMs: 7,
        ),
      ],
      distractionControls: const DistractionControlSettings(
        enabled: true,
        blockNotificationsDuringFocus: true,
        blockedNotificationPackages: ['com.instagram.android'],
        blockAppsDuringFocus: true,
        allowedAppPackages: ['com.example.focus_flutter'],
      ),
      ui: const UiSettings(fullscreen: true),
    );

    final json = original.toJson();
    final restored = UserStats.fromJson(json);

    expect(restored.name, 'Tester');
    expect(restored.level, 3);
    expect(restored.gold, 123);
    expect(restored.quests, isA<List>());
    expect(restored.focus.openSessions, isA<List>());

    expect(restored.notes.length, 1);
    expect(restored.notes.first.title, 'Hello');
    expect(restored.diary.length, 1);
    expect(restored.diary.first.date, '2026-01-02');

    expect(restored.customAchievements.length, 1);
    expect(restored.customAchievements.first.reward.xp, 10);

    expect(restored.distractionControls.enabled, true);
    expect(restored.distractionControls.blockedNotificationPackages, contains('com.instagram.android'));
    expect(restored.ui.fullscreen, true);
  });
}
