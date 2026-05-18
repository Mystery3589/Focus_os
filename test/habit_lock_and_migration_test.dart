import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:focus_flutter/shared/models/habit.dart';
import 'package:focus_flutter/shared/models/principle.dart';
import 'package:focus_flutter/shared/models/principle_event.dart';
import 'package:focus_flutter/shared/models/principle_rule.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';
import 'package:focus_flutter/shared/services/doctrine_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
  int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Habit.fromJson migrates legacy completedDays into timestamped completions', () {
    final h = Habit.fromJson({
      'id': 'h1',
      'title': 'Test',
      'createdAtMs': 0,
      'archived': false,
      'completedDays': [20260101, 20260102],
    });

    expect(h.completions.length, 2);
    expect(h.completedDays, [20260101, 20260102]);

    final noon1 = DateTime(2026, 1, 1, 12).millisecondsSinceEpoch;
    expect(h.completions.firstWhere((c) => c.dayKey == 20260101).completedAtMs, noon1);

    // New field should default safely.
    expect(h.remind, isFalse);
  });

  test('Habit.fromJson prefers completions over legacy completedDays when both are present', () {
    final h = Habit.fromJson({
      'id': 'h1',
      'title': 'Test',
      'createdAtMs': 0,
      'archived': false,
      'completedDays': [20260101],
      'completions': [
        {'dayKey': 20260301, 'completedAtMs': 555},
      ],
    });

    // completedDays getter is derived from completions, so the legacy list
    // should not override newer, timestamped data.
    expect(h.completions.length, 1);
    expect(h.completedDays, [20260301]);
    expect(h.completedAtMsForDayKey(20260301), 555);
    expect(h.isCompletedForDayKey(20260101), isFalse);
  });

  test('Habit.completedDays ignores invalid completion entries', () {
    final h = Habit.fromJson({
      'id': 'h1',
      'title': 'Test',
      'createdAtMs': 0,
      'archived': false,
      'completions': [
        {'dayKey': 0, 'completedAtMs': 123},
        {'dayKey': -1, 'completedAtMs': 456},
        {'dayKey': 20260404, 'completedAtMs': 789},
      ],
    });

    expect(h.completedDays, [20260404]);
    expect(h.isCompletedForDayKey(20260404), isTrue);
    expect(h.completedAtMsForDayKey(20260404), 789);
  });

  test('toggleHabitCompletion cannot undo a completion for the same day', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addHabit('Lock test');
    final habitId = container.read(userProvider).habits.single.id;

    final day = DateTime(2026, 2, 7);

    notifier.toggleHabitCompletion(habitId, day: day);
    final after1 = container.read(userProvider).habits.single;
    expect(after1.isCompletedForDayKey(20260207), isTrue);

    // Second toggle should not remove it.
    notifier.toggleHabitCompletion(habitId, day: day);
    final after2 = container.read(userProvider).habits.single;
    expect(after2.isCompletedForDayKey(20260207), isTrue);
    expect(after2.completedDays.where((k) => k == 20260207).length, 1);
  });

  test('Habit serializes completions and keeps legacy completedDays', () {
    final h = Habit(
      id: 'h2',
      title: 'Serialize',
      createdAtMs: 0,
      archived: false,
      remind: true,
      tags: const ['Health', 'Morning'],
      completions: const [
        HabitCompletion(dayKey: 20260207, completedAtMs: 123),
      ],
    );

    final json = jsonDecode(jsonEncode(h.toJson())) as Map<String, dynamic>;
    expect(json['completions'], isA<List>());
    expect(json['completedDays'], [20260207]);
    expect(json['tags'], ['Health', 'Morning']);
    expect(json['remind'], isTrue);

    final roundTrip = Habit.fromJson(json);
    expect(roundTrip.isCompletedForDayKey(20260207), isTrue);
    expect(roundTrip.completedAtMsForDayKey(20260207), 123);
    expect(roundTrip.tags, ['Health', 'Morning']);
    expect(roundTrip.remind, isTrue);
  });

  test('Habit.fromJson defaults tags to empty when missing', () {
    final h = Habit.fromJson({
      'id': 'h3',
      'title': 'No tags',
      'createdAtMs': 0,
      'archived': false,
      'completions': const [],
    });

    expect(h.tags, isEmpty);
  });

  test('Habit.fromJson parses tags and de-dupes case-insensitively', () {
    final h = Habit.fromJson({
      'id': 'h4',
      'title': 'Tags',
      'createdAtMs': 0,
      'archived': false,
      'completions': const [],
      'tags': ['  Health  ', '', 'health', 'Work', 123, 'WORK'],
    });

    expect(h.tags, ['Health', 'Work']);
  });

  test('Habit notes roundtrip persists and trims, and empty notes become null', () {
    final h = Habit.fromJson({
      'id': 'h5',
      'title': 'Notes',
      'createdAtMs': 0,
      'archived': false,
      'notes': '  Do it after coffee  ',
      'completions': const [],
    });

    expect(h.notes, 'Do it after coffee');

    final json = jsonDecode(jsonEncode(h.toJson())) as Map<String, dynamic>;
    expect(json['notes'], 'Do it after coffee');

    final empty = Habit.fromJson({
      'id': 'h6',
      'title': 'Empty notes',
      'createdAtMs': 0,
      'archived': false,
      'notes': '   ',
      'completions': const [],
    });
    expect(empty.notes, isNull);
  });

  test('UserNotifier.setHabitNotes sets and clears notes', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    notifier.addHabit('Notes test');
    final habitId = container.read(userProvider).habits.single.id;

    notifier.setHabitNotes(habitId, '  hello  ');
    expect(container.read(userProvider).habits.single.notes, 'hello');

    notifier.setHabitNotes(habitId, '');
    expect(container.read(userProvider).habits.single.notes, isNull);
  });

  test('UserNotifier.setHabitReminder toggles per-habit remind flag', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    notifier.addHabit('Reminder test');
    final habitId = container.read(userProvider).habits.single.id;

    expect(container.read(userProvider).habits.single.remind, isFalse);

    notifier.setHabitReminder(habitId, remind: true);
    expect(container.read(userProvider).habits.single.remind, isTrue);

    notifier.setHabitReminder(habitId, remind: false);
    expect(container.read(userProvider).habits.single.remind, isFalse);
  });

  test('undoHabitCompletionToday undoes recent completion and rolls back doctrine adherence', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addHabit('Undo test');
    final habit = container.read(userProvider).habits.single;

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final p = Principle(
      id: 'p1',
      title: 'Require habit daily',
      notes: null,
      strictness: 3,
      active: true,
      createdAtMs: nowMs,
      rule: PrincipleRule(
        kind: DoctrineService.ruleRequireHabitDaily,
        params: {'habitId': habit.id},
      ),
      lastTriggeredAtMs: null,
      lastNotifiedAtMs: null,
    );

    notifier.state = notifier.state.copyWith(principles: [p], principleEvents: const []);

    final today = dayStart(DateTime.now());
    final todayKey = dayKey(today);

    notifier.toggleHabitCompletion(habit.id, day: today);

    final afterDone = container.read(userProvider);
    final hDone = afterDone.habits.single;
    expect(hDone.isCompletedForDayKey(todayKey), isTrue);
    expect(afterDone.principleEvents.where((e) => e.type == 'adherence').length, 1);
    expect(afterDone.principles.single.lastTriggeredAtMs, isNotNull);

    final ok = notifier.undoHabitCompletionToday(habit.id, window: const Duration(minutes: 10));
    expect(ok, isTrue);

    final afterUndo = container.read(userProvider);
    final hUndo = afterUndo.habits.single;
    expect(hUndo.isCompletedForDayKey(todayKey), isFalse);
    expect(afterUndo.principleEvents.where((e) => e.type == 'adherence').length, 0);
    expect(afterUndo.principles.single.lastTriggeredAtMs, isNull);
  });

  test('undoHabitCompletionToday fails when completion is older than the undo window', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    notifier.addHabit('Old completion');
    final habit = container.read(userProvider).habits.single;

    final today = dayStart(DateTime.now());
    final todayKey = dayKey(today);
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final oldMs = nowMs - const Duration(minutes: 11).inMilliseconds;

    final h2 = habit.copyWith(
      completions: [HabitCompletion(dayKey: todayKey, completedAtMs: oldMs)],
    );

    final p = Principle(
      id: 'p2',
      title: 'Require habit daily',
      notes: null,
      strictness: 3,
      active: true,
      createdAtMs: nowMs,
      rule: PrincipleRule(
        kind: DoctrineService.ruleRequireHabitDaily,
        params: {'habitId': habit.id},
      ),
      lastTriggeredAtMs: oldMs,
      lastNotifiedAtMs: null,
    );

    notifier.state = notifier.state.copyWith(
      habits: [h2],
      principles: [p],
      principleEvents: [
        PrincipleEvent(
          id: 'e1',
          principleId: p.id,
          type: 'adherence',
          atMs: oldMs,
          context: 'Completed "${habit.title}" for $todayKey.',
          confidence: 1.0,
        ),
      ],
    );

    final ok = notifier.undoHabitCompletionToday(habit.id, window: const Duration(minutes: 10));
    expect(ok, isFalse);

    final after = container.read(userProvider);
    expect(after.habits.single.isCompletedForDayKey(todayKey), isTrue);
    expect(after.principleEvents, hasLength(1));
    expect(after.principles.single.lastTriggeredAtMs, oldMs);
  });

  test('undoHabitCompletionToday does not undo non-today completions', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    notifier.addHabit('Yesterday completion');
    final habit = container.read(userProvider).habits.single;

    final today = dayStart(DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final yesterdayKey = dayKey(yesterday);

    notifier.toggleHabitCompletion(habit.id, day: yesterday);
    expect(container.read(userProvider).habits.single.isCompletedForDayKey(yesterdayKey), isTrue);

    final ok = notifier.undoHabitCompletionToday(habit.id, window: const Duration(minutes: 10));
    expect(ok, isFalse);

    expect(container.read(userProvider).habits.single.isCompletedForDayKey(yesterdayKey), isTrue);
  });
}
