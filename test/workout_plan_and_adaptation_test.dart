import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/models/workout.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';
import 'package:focus_flutter/shared/services/workout_plan_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('WorkoutPlanService focusAreaForWeekday avoids lower when legs disabled', () {
    final disability = WorkoutDisability.none().copyWith(noLeftLeg: true);

    // Tuesday is normally lower.
    final area = WorkoutPlanService.focusAreaForWeekday(2, disability);
    expect(area, isNot('lower'));
  });

  test('Workout completion is recorded once per day and adapts intensity', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Monday (upper).
    final day = DateTime(2026, 2, 2);

    notifier.recordWorkoutCompletion(difficultyRating: 1, day: day);

    final after1 = container.read(userProvider).workout;
    expect(after1.history.length, 1);
    expect(after1.history.single.dayKey, 20260202);

    // Very easy should increase intensity for the focused area.
    expect(after1.intensityForArea('upper'), 4);

    // Second completion same day should be ignored.
    notifier.recordWorkoutCompletion(difficultyRating: 5, day: day);
    final after2 = container.read(userProvider).workout;
    expect(after2.history.length, 1);
  });

  test('Calories estimate is positive for a normal plan', () {
    final workout = WorkoutState.initial();
    final plan = WorkoutPlanService.generateTodayPlan(today: DateTime(2026, 2, 2), workout: workout);

    final calories = WorkoutPlanService.estimateCalories(
      weightKg: 70,
      allExercises: [...plan.warmup, ...plan.exercises],
    );

    expect(calories, greaterThan(0));
  });

  test('Deload triggers after frequent hard workouts', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Simulate 8 hard workouts in 8 days to exceed the frequency threshold.
    final start = DateTime(2026, 2, 1);
    for (int i = 0; i < 8; i++) {
      notifier.recordWorkoutCompletion(difficultyRating: 5, day: start.add(Duration(days: i)));
    }

    final w = container.read(userProvider).workout;
    expect(w.deloadRemainingSessions, greaterThanOrEqualTo(1));

    // Effective intensity should be reduced by 1 while deload is active.
    final base = (w.intensityByArea['upper'] ?? 3).clamp(1, 5);
    final effective = w.intensityForArea('upper');
    expect(effective, (base - 1).clamp(1, 5));
  });

  test('Deload does not trigger before enough history exists', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // 5 hard workouts in 5 days: below the >= 6 history threshold.
    final start = DateTime(2026, 2, 1);
    for (int i = 0; i < 5; i++) {
      notifier.recordWorkoutCompletion(difficultyRating: 5, day: start.add(Duration(days: i)));
    }

    final w = container.read(userProvider).workout;
    expect(w.deloadRemainingSessions, 0);
  });

  test('Deload remaining sessions counts down on each workout while active', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Trigger deload via 7 hard workouts (freq14 must be >= 0.5).
    final start = DateTime(2026, 2, 1);
    for (int i = 0; i < 7; i++) {
      notifier.recordWorkoutCompletion(difficultyRating: 5, day: start.add(Duration(days: i)));
    }

    final afterTrigger = container.read(userProvider).workout;
    expect(afterTrigger.deloadRemainingSessions, 2);

    // Next workout should decrement the remaining count by 1.
    notifier.recordWorkoutCompletion(difficultyRating: 5, day: start.add(const Duration(days: 7)));
    final afterOneMore = container.read(userProvider).workout;
    expect(afterOneMore.deloadRemainingSessions, 1);
  });

  test('Consistent easy workouts apply a +1 bonus bump (when not deloading)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Three easy workouts in the last 7 days on non-upper areas.
    // (Feb 2, 2026 is Monday as asserted by earlier tests.)
    notifier.recordWorkoutCompletion(difficultyRating: 2, day: DateTime(2026, 2, 3)); // Tue: lower
    notifier.recordWorkoutCompletion(difficultyRating: 2, day: DateTime(2026, 2, 4)); // Wed: core
    notifier.recordWorkoutCompletion(difficultyRating: 2, day: DateTime(2026, 2, 7)); // Sat: full

    // On the 4th easy workout, bonus should apply.
    // Upper hasn't been trained yet, so it should start at the default 3.
    notifier.recordWorkoutCompletion(difficultyRating: 2, day: DateTime(2026, 2, 9)); // Mon: upper

    final w = container.read(userProvider).workout;
    expect(w.deloadRemainingSessions, 0);

    // Without the bonus this would be 4; with bonus it becomes 5.
    expect(w.intensityByArea['upper'], 5);
  });

  test('Workout exercise substitutions are applied when recording completion', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    final day = DateTime(2026, 2, 2);

    final baseWorkout = container.read(userProvider).workout;
    final basePlan = WorkoutPlanService.generateTodayPlan(today: day, workout: baseWorkout);
    final baseExercises = [...basePlan.warmup, ...basePlan.exercises];
    expect(baseExercises, isNotEmpty);

    final baseName = baseExercises.first.name;
    final substituteName = 'Incline push-up (knees ok)';

    notifier.setWorkoutExerciseSubstitution(baseName, substituteExerciseName: substituteName);
    notifier.recordWorkoutCompletion(difficultyRating: 3, day: day);

    final after = container.read(userProvider).workout;
    expect(after.history, hasLength(1));

    final completion = after.history.single;
    final expectedPlan = WorkoutPlanService.applyExerciseSubstitutions(
      plan: basePlan,
      substitutions: {baseName: substituteName},
    );

    expect(
      completion.exercises.map((e) => e.name).toList(),
      [...expectedPlan.warmup, ...expectedPlan.exercises].map((e) => e.name).toList(),
    );
  });

  test('toggleWorkoutScheduleDay keeps schedule valid', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Flip every weekday once (a mix of rest->workout and workout->rest)
    // to stress the invariants.
    for (var d = 1; d <= 7; d++) {
      notifier.toggleWorkoutScheduleDay(d);
    }

    final p = container.read(userProvider).workout.profile;
    expect(p.workoutDays, isNotEmpty, reason: 'Should always keep at least one workout day');
    expect(p.restDays, isNotEmpty, reason: 'Should always keep at least one rest day');

    final overlap = p.workoutDays.toSet().intersection(p.restDays.toSet());
    expect(overlap, isEmpty, reason: 'Workout/rest days should never overlap');

    // Everything must be within 1..7.
    expect(p.workoutDays.every((d) => d >= 1 && d <= 7), isTrue);
    expect(p.restDays.every((d) => d >= 1 && d <= 7), isTrue);
  });

  test('Workout streak milestones unlock titles', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    // Feb 2, 2026 is Monday; default schedule has Mon-Sat as workout days.
    final days = <DateTime>[
      DateTime(2026, 2, 2),
      DateTime(2026, 2, 3),
      DateTime(2026, 2, 4),
      DateTime(2026, 2, 5),
      DateTime(2026, 2, 6),
    ];

    for (final d in days) {
      notifier.recordWorkoutCompletion(difficultyRating: 3, day: d);
    }

    final unlockedTitles = container.read(userProvider).unlockedTitles;
    expect(unlockedTitles, contains('Streak Starter'));
    expect(unlockedTitles, contains('Streak Keeper'));
  });

  test('Workout history export/import (JSON/CSV) is merge-safe', () {
    final container1 = ProviderContainer();
    addTearDown(container1.dispose);
    final n1 = container1.read(userProvider.notifier);

    n1.recordWorkoutCompletion(difficultyRating: 3, day: DateTime(2026, 2, 2));
    n1.recordWorkoutCompletion(difficultyRating: 4, day: DateTime(2026, 2, 3));
    n1.logWorkoutWeight(72.5, day: DateTime(2026, 2, 3));

    final exportJson = n1.exportWorkoutHistoryJson(pretty: false);

    final container2 = ProviderContainer();
    addTearDown(container2.dispose);
    final n2 = container2.read(userProvider.notifier);

    final res1 = n2.importWorkoutHistoryJson(exportJson);
    expect(res1.ok, isTrue, reason: res1.error);
    expect(res1.addedCompletions, 2);
    expect(container2.read(userProvider).workout.history, hasLength(2));
    expect(container2.read(userProvider).workout.weightLog, hasLength(1));

    // Importing the same export again should not add duplicates.
    final res2 = n2.importWorkoutHistoryJson(exportJson);
    expect(res2.ok, isTrue);
    expect(res2.addedCompletions, 0);
    expect(container2.read(userProvider).workout.history, hasLength(2));

    final csv = n2.exportWorkoutHistoryCsv();
    expect(csv, contains('dayKey'));
    expect(csv, contains('20260202'));
  });
}
