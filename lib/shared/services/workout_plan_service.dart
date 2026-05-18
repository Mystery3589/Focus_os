import '../models/workout.dart';

class WorkoutPlan {
  final int dayKey; // YYYYMMDD
  final String weekdayLabel;
  final String area; // upper, lower, core, full
  final List<WorkoutExercise> warmup;
  final List<WorkoutExercise> exercises;

  const WorkoutPlan({
    required this.dayKey,
    required this.weekdayLabel,
    required this.area,
    required this.warmup,
    required this.exercises,
  });
}

class WorkoutPlanService {
  WorkoutPlanService._();

  static bool _isRestDay({
    required int weekday,
    required WorkoutProfile profile,
  }) {
    if (profile.restDays.isNotEmpty) return profile.restDays.contains(weekday);
    if (profile.workoutDays.isNotEmpty) return !profile.workoutDays.contains(weekday);
    // Legacy fallback: rest Sunday.
    return weekday == 7;
  }

  static String? _exerciseDescription(String name) {
    // Lightweight “AI coach” descriptions (local, deterministic).
    // If you add new exercises later, extend this mapping.
    final n = name.toLowerCase();

    if (n.startsWith('jumping jacks')) {
      return 'Keep a tall posture. If impact bothers you, do marching in place.';
    }
    if (n.contains('dynamic stretches')) {
      return 'Move smoothly through hips/shoulders/ankles. No pain, just range.';
    }
    if (n.contains('brisk march') || n.contains('high knees')) {
      return 'Drive arms, soft knees. Aim for steady breathing, not a sprint.';
    }
    if (n.contains('push-up')) {
      return 'Brace your core, keep elbows ~45°. Scale with incline or knees.';
    }
    if (n.contains('knee push-up') || n.contains('knees ok')) {
      return 'Keep a straight line from shoulders to knees. Control the descent.';
    }
    if (n.contains('close-grip push-up') || n.contains('diamond push-up')) {
      return 'Hands under chest. Keep elbows tucked and move with control.';
    }
    if (n.contains('chair dips')) {
      return 'Shoulders down/back. Keep range comfortable to protect elbows.';
    }
    if (n.contains('bench dips')) {
      return 'Keep shoulders packed. Small, comfortable range of motion.';
    }
    if (n.contains('pike push-up')) {
      return 'Hips high, head moves toward the floor between hands. Control.';
    }
    if (n.contains('band row')) {
      return 'Squeeze shoulder blades, keep ribs down. Smooth pull and return.';
    }
    if (n == 'plank') {
      return 'Glutes tight, ribs down. Stop before your lower back sags.';
    }
    if (n.contains('knee plank')) {
      return 'Same brace as plank, but with knees down. Quality over duration.';
    }
    if (n.contains('side plank')) {
      return 'Stack shoulders/hips. Keep a straight line and breathe steadily.';
    }
    if (n.contains('dead bug')) {
      return 'Press lower back gently into the floor. Slow, controlled reps.';
    }
    if (n.contains('bird dog')) {
      return 'Reach long, keep hips square. Slow and controlled.';
    }
    if (n.contains('mountain climbers')) {
      return 'Hands under shoulders. Keep hips low and move knees quickly.';
    }
    if (n.contains('bodyweight squat')) {
      return 'Feet shoulder-width, sit back, knees track over toes. Chest tall.';
    }
    if (n.contains('box squat')) {
      return 'Sit back to a chair/bench, then stand tall. Smooth and controlled.';
    }
    if (n.contains('reverse lunge')) {
      return 'Step back softly, front knee stays stacked. Push through heel.';
    }
    if (n.contains('split squat')) {
      return 'Stay balanced, small range if needed. Keep front foot planted.';
    }
    if (n.contains('glute bridge')) {
      return 'Drive through heels, squeeze glutes at the top, don’t over-arch.';
    }
    if (n.contains('cardio finisher')) {
      return 'Keep it sustainable. You should be able to talk in short phrases.';
    }
    if (n.contains('recovery walk') || n.contains('easy walk')) {
      return 'Light pace, nasal breathing if possible. The goal is recovery.';
    }
    if (n.contains('mobility flow')) {
      return 'Slow circles and gentle holds. Focus on hips, spine, shoulders.';
    }
    if (n.contains('breathing')) {
      return 'Inhale through the nose, slow exhale. Relax shoulders and jaw.';
    }
    return null;
  }

  static String? describeExercise(String name) => _exerciseDescription(name);

  /// Suggests a small set of safe substitutions for a given *base* exercise.
  ///
  /// The returned names are intended to be swapped in while keeping the same
  /// sets/reps/time/met from the base exercise.
  static List<String> substitutionOptionsFor(String baseExerciseName) {
    final n = baseExerciseName.toLowerCase();
    final out = <String>[];

    void add(String name) {
      if (name.trim().isEmpty) return;
      if (!out.contains(name)) out.add(name);
    }

    // Warm-up
    if (n.contains('jumping jacks')) {
      add('Jumping jacks (or marching)');
      add('Brisk march / high knees');
    }
    if (n.contains('dynamic stretches')) {
      add('Dynamic stretches');
      add('Mobility flow');
    }

    // Upper
    if (n.contains('push-up')) {
      add('Push-up');
      add('Incline push-up (knees ok)');
      add('Knee push-up');
      add('Close-grip push-up');
      add('Pike push-up');
    }
    if (n.contains('dips')) {
      add('Chair dips');
      add('Bench dips (short range)');
      add('Close-grip push-up');
    }
    if (n.contains('pike push-up')) {
      add('Pike push-up');
      add('Incline push-up (knees ok)');
      add('Band row (if possible)');
    }
    if (n.contains('band row')) {
      add('Band row (if possible)');
      add('Incline push-up (knees ok)');
      add('Pike push-up');
    }

    // Core
    if (n == 'plank' || n.contains('plank')) {
      add('Plank');
      add('Knee plank');
      add('Side plank');
    }
    if (n.contains('dead bug')) {
      add('Dead bug');
      add('Bird dog');
      add('Plank');
    }
    if (n.contains('mountain climbers')) {
      add('Mountain climbers');
      add('Brisk march / high knees');
      add('Plank');
    }

    // Lower
    if (n.contains('squat')) {
      add('Bodyweight squat');
      add('Box squat (chair)');
    }
    if (n.contains('lunge')) {
      add('Reverse lunge');
      add('Split squat');
    }
    if (n.contains('glute bridge')) {
      add('Glute bridge');
      add('Bodyweight squat');
    }

    // Recovery
    if (n.contains('recovery walk') || n.contains('easy walk')) {
      add('Recovery walk (easy)');
      add('Mobility flow');
    }

    // Keep at most 6 so the dialog stays tidy.
    return out.take(6).toList();
  }

  static WorkoutExercise applyExerciseSubstitution({
    required WorkoutExercise base,
    required Map<String, String> substitutions,
  }) {
    final newName = substitutions[base.name];
    if (newName == null || newName.trim().isEmpty) return base;
    if (newName == base.name) return base;

    return WorkoutExercise(
      name: newName,
      description: _exerciseDescription(newName) ?? base.description,
      area: base.area,
      sets: base.sets,
      reps: base.reps,
      secondsPerSet: base.secondsPerSet,
      met: base.met,
    );
  }

  static WorkoutPlan applyExerciseSubstitutions({
    required WorkoutPlan plan,
    required Map<String, String> substitutions,
  }) {
    if (substitutions.isEmpty) return plan;

    return WorkoutPlan(
      dayKey: plan.dayKey,
      weekdayLabel: plan.weekdayLabel,
      area: plan.area,
      warmup: [for (final e in plan.warmup) applyExerciseSubstitution(base: e, substitutions: substitutions)],
      exercises: [for (final e in plan.exercises) applyExerciseSubstitution(base: e, substitutions: substitutions)],
    );
  }

  static String weekdayLabel(int weekday) {
    switch (weekday) {
      case 1:
        return 'Monday';
      case 2:
        return 'Tuesday';
      case 3:
        return 'Wednesday';
      case 4:
        return 'Thursday';
      case 5:
        return 'Friday';
      case 6:
        return 'Saturday';
      case 7:
        return 'Sunday';
      default:
        return '';
    }
  }

  static String focusAreaForWeekday(int weekday, WorkoutDisability disability) {
    // Classic split with disability-aware fallback.
    // Mon: upper, Tue: lower, Wed: core, Thu: upper, Fri: lower, Sat: full, Sun: recovery(core/light)
    String base;
    switch (weekday) {
      case 1:
      case 4:
        base = 'upper';
        break;
      case 2:
      case 5:
        base = 'lower';
        break;
      case 3:
        base = 'core';
        break;
      case 6:
        base = 'full';
        break;
      case 7:
      default:
        base = 'core';
        break;
    }

    // If legs are disabled, steer away from lower-heavy days.
    if (base == 'lower' && disability.hasAnyLegDisabled) return 'upper';
    // If arms are disabled, steer away from upper-heavy days.
    if (base == 'upper' && disability.hasAnyArmDisabled) return 'core';

    return base;
  }

  static int _scaleFromIntensity(int intensity) {
    // 1..5 → -2..+2
    return intensity.clamp(1, 5) - 3;
  }

  static WorkoutPlan generateTodayPlan({
    required DateTime today,
    required WorkoutState workout,
  }) {
    final dayKey = today.year * 10000 + today.month * 100 + today.day;
    final weekday = today.weekday;
    final label = weekdayLabel(weekday);

    final disability = workout.profile.disability;
    final profile = workout.profile;

    // If today is configured as a rest day, generate an active recovery plan.
    if (_isRestDay(weekday: weekday, profile: profile)) {
      final warmup = <WorkoutExercise>[
        WorkoutExercise(
          name: 'Breathing reset',
          description: _exerciseDescription('Breathing reset'),
          area: 'rest',
          sets: 1,
          reps: 1,
          secondsPerSet: 180,
          met: 1.2,
        ),
      ];

      final exercises = <WorkoutExercise>[
        WorkoutExercise(
          name: 'Mobility flow',
          description: _exerciseDescription('Mobility flow'),
          area: 'rest',
          sets: 1,
          reps: 1,
          secondsPerSet: 600,
          met: 2.3,
        ),
        WorkoutExercise(
          name: 'Recovery walk (easy)',
          description: _exerciseDescription('Recovery walk (easy)'),
          area: 'rest',
          sets: 1,
          reps: 1,
          secondsPerSet: 900,
          met: 2.8,
        ),
      ];

      return WorkoutPlan(
        dayKey: dayKey,
        weekdayLabel: label,
        area: 'rest',
        warmup: warmup,
        exercises: exercises,
      );
    }

    final area = focusAreaForWeekday(weekday, disability);
    final intensity = workout.intensityForArea(area);
    final scale = _scaleFromIntensity(intensity);

    final double? weightKg = workout.profile.weightKg;
    final double? goalWeightKg = workout.profile.goalWeightKg;
    final bool goalLoseWeight = weightKg != null && goalWeightKg != null && goalWeightKg < weightKg;
    final bool goalGainWeight = weightKg != null && goalWeightKg != null && goalWeightKg > weightKg;

    final warmup = <WorkoutExercise>[
      const WorkoutExercise(
        name: 'Jumping jacks (or marching)',
        description: 'Keep a tall posture. If impact bothers you, do marching in place.',
        area: 'warmup',
        sets: 1,
        reps: 40,
        secondsPerSet: 60,
        met: 8.0,
      ),
      const WorkoutExercise(
        name: 'Dynamic stretches',
        description: 'Move smoothly through hips/shoulders/ankles. No pain, just range.',
        area: 'warmup',
        sets: 1,
        reps: 1,
        secondsPerSet: 180,
        met: 3.0,
      ),
    ];

    if (goalLoseWeight) {
      warmup.add(
        const WorkoutExercise(
          name: 'Brisk march / high knees',
          description: 'Drive arms, soft knees. Aim for steady breathing, not a sprint.',
          area: 'warmup',
          sets: 1,
          reps: 1,
          secondsPerSet: 120,
          met: 7.0,
        ),
      );
    }

    List<WorkoutExercise> buildUpper() {
      // Avoid unilateral movements if an arm is disabled.
      final ex = <WorkoutExercise>[
        WorkoutExercise(
          name: disability.hasAnyArmDisabled ? 'Incline push-up (knees ok)' : 'Push-up',
          description: _exerciseDescription(disability.hasAnyArmDisabled ? 'Incline push-up (knees ok)' : 'Push-up'),
          area: 'upper',
          sets: 3 + (scale > 0 ? 1 : 0) + (goalGainWeight ? 1 : 0),
          reps: (10 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(6, 22),
          secondsPerSet: 45,
          met: 8.0,
        ),
        WorkoutExercise(
          name: 'Chair dips',
          description: _exerciseDescription('Chair dips'),
          area: 'upper',
          sets: 3 + (goalGainWeight ? 1 : 0),
          reps: (10 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(6, 22),
          secondsPerSet: 45,
          met: 6.0,
        ),
        WorkoutExercise(
          name: disability.hasAnyArmDisabled ? 'Band row (if possible)' : 'Pike push-up',
          description: _exerciseDescription(disability.hasAnyArmDisabled ? 'Band row (if possible)' : 'Pike push-up'),
          area: 'upper',
          sets: 2 + (scale > 1 ? 1 : 0) + (goalGainWeight ? 1 : 0),
          reps: (8 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(6, 18),
          secondsPerSet: 45,
          met: 6.0,
        ),
      ];

      return ex;
    }

    List<WorkoutExercise> buildCore() {
      return <WorkoutExercise>[
        WorkoutExercise(
          name: 'Plank',
          description: _exerciseDescription('Plank'),
          area: 'core',
          sets: 3,
          reps: 1,
          secondsPerSet: (30 + 10 * scale + (goalGainWeight ? 10 : 0)).clamp(20, 90),
          met: 3.8,
        ),
        WorkoutExercise(
          name: 'Dead bug',
          description: _exerciseDescription('Dead bug'),
          area: 'core',
          sets: 3,
          reps: (10 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(6, 22),
          secondsPerSet: 45,
          met: 3.5,
        ),
        WorkoutExercise(
          name: 'Mountain climbers',
          description: _exerciseDescription('Mountain climbers'),
          area: 'core',
          sets: 3,
          reps: (20 + 4 * scale + (goalLoseWeight ? 6 : 0)).clamp(12, 60),
          secondsPerSet: 40,
          met: 8.0,
        ),
      ];
    }

    List<WorkoutExercise> buildLower() {
      if (disability.hasAnyLegDisabled) {
        // Fallback to core.
        return buildCore();
      }
      return <WorkoutExercise>[
        WorkoutExercise(
          name: 'Bodyweight squat',
          description: _exerciseDescription('Bodyweight squat'),
          area: 'lower',
          sets: 3 + (scale > 0 ? 1 : 0) + (goalGainWeight ? 1 : 0),
          reps: (12 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(8, 28),
          secondsPerSet: 50,
          met: 5.5,
        ),
        WorkoutExercise(
          name: 'Reverse lunge',
          description: _exerciseDescription('Reverse lunge'),
          area: 'lower',
          sets: 3 + (goalGainWeight ? 1 : 0),
          reps: (10 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(6, 22),
          secondsPerSet: 50,
          met: 5.5,
        ),
        WorkoutExercise(
          name: 'Glute bridge',
          description: _exerciseDescription('Glute bridge'),
          area: 'lower',
          sets: 3 + (goalGainWeight ? 1 : 0),
          reps: (15 + 2 * scale + (goalGainWeight ? 2 : 0)).clamp(10, 32),
          secondsPerSet: 45,
          met: 4.0,
        ),
      ];
    }

    List<WorkoutExercise> exercises;
    switch (area) {
      case 'upper':
        exercises = buildUpper();
        break;
      case 'lower':
        exercises = buildLower();
        break;
      case 'core':
        exercises = buildCore();
        break;
      case 'full':
      default:
        exercises = <WorkoutExercise>[
          ...buildUpper(),
          ...buildLower(),
        ];
        break;
    }

    if (goalLoseWeight && !disability.hasAnyLegDisabled) {
      exercises = <WorkoutExercise>[
        ...exercises,
        const WorkoutExercise(
          name: 'Cardio finisher (fast walk or jog in place)',
          description: 'Keep it sustainable. You should be able to talk in short phrases.',
          area: 'full',
          sets: 1,
          reps: 1,
          secondsPerSet: 300,
          met: 7.5,
        ),
      ];
    }

    return WorkoutPlan(
      dayKey: dayKey,
      weekdayLabel: label,
      area: area,
      warmup: warmup,
      exercises: exercises,
    );
  }

  /// Simple calories estimate using MET.
  ///
  /// calories = MET * 3.5 * weightKg / 200 * minutes
  static double estimateCalories({
    required double weightKg,
    required List<WorkoutExercise> allExercises,
  }) {
    // Guardrails: keep results sane even if upstream data is incomplete or corrupted.
    if (!weightKg.isFinite || weightKg <= 0) return 0;
    final safeWeightKg = weightKg.clamp(30.0, 250.0);

    double total = 0;
    for (final e in allExercises) {
      final sets = e.sets <= 0 ? 0 : e.sets;
      final secondsPerSet = e.secondsPerSet <= 0 ? 0 : e.secondsPerSet;
      final seconds = sets * secondsPerSet;
      final minutes = seconds / 60.0;
      if (minutes <= 0) continue;

      final met = (!e.met.isFinite || e.met <= 0) ? 0.0 : e.met.clamp(0.0, 20.0);
      if (met == 0.0) continue;

      // calories = MET * 3.5 * weightKg / 200 * minutes
      total += met * 3.5 * safeWeightKg / 200.0 * minutes;
    }

    if (!total.isFinite || total < 0) return 0;
    // Soft cap: this is an estimate; huge values are almost certainly bad inputs.
    return total.clamp(0.0, 5000.0);
  }

  static int nextIntensity({required int current, required int difficultyRating}) {
    // difficultyRating: 1..5 (very easy..very difficult)
    // Map to intensity adjustment.
    int delta;
    switch (difficultyRating) {
      case 1: // very easy
        delta = 1;
        break;
      case 2: // easy
        delta = 1;
        break;
      case 3: // normal
        delta = 0;
        break;
      case 4: // difficult
        delta = -1;
        break;
      case 5: // very difficult
      default:
        delta = -2;
        break;
    }
    return (current + delta).clamp(1, 5);
  }
}
