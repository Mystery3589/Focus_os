import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';
import 'package:focus_flutter/shared/services/quest_sorting_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Quest quest(
    String id, {
    bool active = true,
    bool completed = false,
    String priority = 'B',
    String? domain,
    String? skillId,
  }) {
    return Quest(
      id: id,
      title: 'Quest $id',
      description: 'Desc $id',
      reward: 'XP',
      progress: completed ? 100 : 0,
      difficulty: 'B',
      priority: priority,
      expiry: '',
      expReward: 0,
      statPointsReward: 0,
      active: active,
      completed: completed,
      domain: domain,
      skillId: skillId,
      createdAt: 0,
      completedAt: completed ? 1 : null,
    );
  }

  test('filterAndSortQuests hides inactive missions from Active list', () {
    final quests = [
      quest('q1', active: true, completed: false),
      quest('q2', active: false, completed: false),
      quest('q3', active: false, completed: true),
    ];

    final active = filterAndSortQuests(
      quests: quests,
      isCompleted: false,
      openSessions: const [],
      sortRules: const [QuestSortRule('latest', false)],
    );

    expect(active.map((q) => q.id).toList(), ['q1']);

    // Completed list should still include completed missions regardless of active.
    final completed = filterAndSortQuests(
      quests: quests,
      isCompleted: true,
      openSessions: const [],
      sortRules: const [QuestSortRule('latest', false)],
    );
    expect(completed.map((q) => q.id).toList(), ['q3']);
  });

  test('UserNotifier.updateQuests applies bulk updates in one go', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addQuest(quest('q1', priority: 'B', skillId: null));
    notifier.addQuest(quest('q2', priority: 'B', skillId: null));

    final before = container.read(userProvider);
    expect(before.quests.map((q) => q.priority).toSet(), {'B'});

    notifier.updateQuests([
      before.quests.firstWhere((q) => q.id == 'q1').copyWith(priority: 'S', skillId: 'skill-1'),
      before.quests.firstWhere((q) => q.id == 'q2').copyWith(priority: 'A', skillId: 'skill-1'),
    ]);

    final after = container.read(userProvider);
    final q1 = after.quests.firstWhere((q) => q.id == 'q1');
    final q2 = after.quests.firstWhere((q) => q.id == 'q2');

    expect(q1.priority, 'S');
    expect(q2.priority, 'A');
    expect(q1.skillId, 'skill-1');
    expect(q2.skillId, 'skill-1');
  });
}
