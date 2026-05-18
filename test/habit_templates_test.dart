import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('UserNotifier.addHabitsBulk creates multiple habits and applies shared tag', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addHabitsBulk(['  Drink water  ', '', 'Walk 8k steps'], tag: '  Health  ');

    final habits = container.read(userProvider).habits;
    expect(habits.length, 2);
    expect(habits.map((h) => h.title), ['Drink water', 'Walk 8k steps']);
    expect(habits.every((h) => h.tags.length == 1 && h.tags.first == 'Health'), isTrue);
  });

  test('UserNotifier.addHabitsBulk de-dupes existing habits case-insensitively', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addHabit('Read 10 pages');
    notifier.addHabitsBulk(['read 10 pages', 'Read 10 pages', 'Journal (3 lines)'], tag: 'Mind');

    final habits = container.read(userProvider).habits;
    expect(habits.length, 2);
    expect(habits.map((h) => h.title).toList()..sort(), ['Journal (3 lines)', 'Read 10 pages']);
  });

  test('UserNotifier.addHabitsBulk sanitizes tag length', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addHabitsBulk(['A'], tag: '012345678901234567890123456789'); // 30 chars

    final habit = container.read(userProvider).habits.single;
    expect(habit.tags.single.length, 28);
  });
}
