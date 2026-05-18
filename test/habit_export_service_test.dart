import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/habit.dart';
import 'package:focus_flutter/shared/services/habit_export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('HabitExportService.buildCsv outputs header and rows sorted by dayKey', () {
    final h = Habit(
      id: 'h1',
      title: 'Test Habit',
      createdAtMs: 0,
      archived: false,
      completions: const [
        HabitCompletion(dayKey: 20260412, completedAtMs: 1200),
        HabitCompletion(dayKey: 20260410, completedAtMs: 1000),
        HabitCompletion(dayKey: 0, completedAtMs: 999), // ignored
      ],
    );

    final csv = HabitExportService.buildCsv(h);
    final lines = csv.split('\n');

    expect(lines.first, 'habit_id,habit_title,day_key,completed_at_ms,completed_at_iso');
    expect(lines.length, 1 + 2);

    // Should be sorted ascending by day_key.
    expect(lines[1].contains(',20260410,'), isTrue);
    expect(lines[2].contains(',20260412,'), isTrue);
  });

  test('HabitExportService.buildCsv escapes commas/quotes/newlines', () {
    final h = Habit(
      id: 'h1',
      title: 'Read, write "reflect"\nDaily',
      createdAtMs: 0,
      archived: false,
      completions: const [
        HabitCompletion(dayKey: 20260412, completedAtMs: 0),
      ],
    );

    final csv = HabitExportService.buildCsv(h);

    final firstNewline = csv.indexOf('\n');
    expect(firstNewline, isNot(-1));

    final header = csv.substring(0, firstNewline);
    final row = csv.substring(firstNewline + 1);

    expect(header, 'habit_id,habit_title,day_key,completed_at_ms,completed_at_iso');

    // Title field should be quoted, with commas/newlines preserved, and quotes doubled.
    expect(row, startsWith('h1,'));
    expect(row, contains('"Read, write ""reflect""\nDaily"'));
    expect(row, contains(',20260412,0,'));
  });

  test('HabitExportService.buildSummary includes key stats deterministically with injected now', () {
    final now = DateTime(2026, 4, 12, 9);

    final h = Habit(
      id: 'h1',
      title: 'Walk',
      createdAtMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      archived: false,
      remind: true,
      tags: const ['Health'],
      notes: 'After lunch',
      completions: const [
        HabitCompletion(dayKey: 20260410, completedAtMs: 10),
        HabitCompletion(dayKey: 20260411, completedAtMs: 11),
        HabitCompletion(dayKey: 20260412, completedAtMs: 12),
      ],
    );

    final s = HabitExportService.buildSummary(h, now: now);

    expect(s, contains('Habit: Walk'));
    expect(s, contains('Tags: Health'));
    expect(s, contains('Remind me: yes'));
    expect(s, contains('Notes: After lunch'));

    // 3-day streak ending today.
    expect(s, contains('Streak: 3 days'));
    expect(s, contains('Last 7 days: 3/7'));
  });
}
