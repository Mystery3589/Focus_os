import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/user_stats.dart';

void main() {
  test('Migration: UserStats.fromJson migrates legacy Habit.completedDays into completions', () {
    final legacy = <String, dynamic>{
      'name': 'Tester',
      'habits': [
        {
          'id': 'h1',
          'title': 'Read',
          'createdAtMs': 1,
          'archived': false,
          // Legacy field only.
          'completedDays': [20250101, 20250102],
        },
      ],
    };

    final parsed = UserStats.fromJson(legacy);
    expect(parsed.habits, isNotEmpty);

    final h = parsed.habits.first;
    expect(h.completedDays, containsAll(<int>[20250101, 20250102]));
    expect(h.completions.length, 2);

    // Ensure we keep writing legacy field too (older clients).
    final encoded = parsed.toJson();
    final habits = (encoded['habits'] as List).cast<Map>();
    expect(habits.first.containsKey('completedDays'), true);
  });

  test('Migration: WorkoutProfile.fromJson defaults workout/rest days for legacy payloads', () {
    final legacy = <String, dynamic>{
      'name': 'Tester',
      'workout': {
        'profile': {
          // Legacy: missing workoutDays/restDays
        },
      },
    };

    final parsed = UserStats.fromJson(legacy);
    expect(parsed.workout.profile.workoutDays, isNotEmpty);
    expect(parsed.workout.profile.restDays, isNotEmpty);

    // Default is Mon–Sat workout, Sunday rest.
    expect(parsed.workout.profile.workoutDays, <int>[1, 2, 3, 4, 5, 6]);
    expect(parsed.workout.profile.restDays, <int>[7]);
  });

  test('Migration: FocusSettings.fromJson tolerates missing sections and legacy white noise preset', () {
    final legacy = <String, dynamic>{
      'name': 'Tester',
      'focus': {
        'settings': {
          // Missing breaks/aiDirector/etc should not throw.
          'whiteNoise': {
            'enabled': true,
            // Legacy value that should normalize.
            'preset': 'thunder',
            // Older payloads sometimes stored as int and/or out of range.
            'volume': 2,
          },
        },
      },
    };

    final parsed = UserStats.fromJson(legacy);
    expect(parsed.focus.settings.breaks.enabled, true);
    expect(parsed.focus.settings.aiDirector.fatigueCapBase, greaterThan(0));

    expect(parsed.focus.settings.whiteNoise.enabled, true);
    expect(parsed.focus.settings.whiteNoise.preset, 'thunderstorm');
    expect(parsed.focus.settings.whiteNoise.volume, 1.0);
  });
}
