class WorkoutDisability {
  final bool noLeftArm;
  final bool noRightArm;
  final bool noLeftLeg;
  final bool noRightLeg;

  const WorkoutDisability({
    required this.noLeftArm,
    required this.noRightArm,
    required this.noLeftLeg,
    required this.noRightLeg,
  });

  factory WorkoutDisability.none() {
    return const WorkoutDisability(
      noLeftArm: false,
      noRightArm: false,
      noLeftLeg: false,
      noRightLeg: false,
    );
  }

  bool get hasAnyArmDisabled => noLeftArm || noRightArm;
  bool get hasAnyLegDisabled => noLeftLeg || noRightLeg;

  factory WorkoutDisability.fromJson(Map<String, dynamic> json) {
    return WorkoutDisability(
      noLeftArm: (json['noLeftArm'] ?? false) as bool,
      noRightArm: (json['noRightArm'] ?? false) as bool,
      noLeftLeg: (json['noLeftLeg'] ?? false) as bool,
      noRightLeg: (json['noRightLeg'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'noLeftArm': noLeftArm,
      'noRightArm': noRightArm,
      'noLeftLeg': noLeftLeg,
      'noRightLeg': noRightLeg,
    };
  }

  WorkoutDisability copyWith({
    bool? noLeftArm,
    bool? noRightArm,
    bool? noLeftLeg,
    bool? noRightLeg,
  }) {
    return WorkoutDisability(
      noLeftArm: noLeftArm ?? this.noLeftArm,
      noRightArm: noRightArm ?? this.noRightArm,
      noLeftLeg: noLeftLeg ?? this.noLeftLeg,
      noRightLeg: noRightLeg ?? this.noRightLeg,
    );
  }
}

class WorkoutProfile {
  final double? heightCm;
  final double? weightKg;
  final double? goalHeightCm;
  final double? goalWeightKg;
  final WorkoutDisability disability;
  /// Weekdays (1..7) the user intends to train.
  ///
  /// If empty, the app falls back to defaults.
  final List<int> workoutDays;

  /// Weekdays (1..7) the user intends to rest.
  ///
  /// If empty, the app falls back to defaults.
  final List<int> restDays;

  const WorkoutProfile({
    required this.heightCm,
    required this.weightKg,
    required this.goalHeightCm,
    required this.goalWeightKg,
    required this.disability,
    required this.workoutDays,
    required this.restDays,
  });

  factory WorkoutProfile.initial() {
    return WorkoutProfile(
      heightCm: null,
      weightKg: null,
      goalHeightCm: null,
      goalWeightKg: null,
      disability: WorkoutDisability.none(),
      // Default: train Mon–Sat, rest Sunday.
      workoutDays: const [1, 2, 3, 4, 5, 6],
      restDays: const [7],
    );
  }

  factory WorkoutProfile.fromJson(Map<String, dynamic> json) {
    double? d(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    List<int> readWeekdays(dynamic v) {
      if (v is List) {
        return v
            .map((e) {
              if (e is num) return e.toInt();
              return int.tryParse(e.toString()) ?? -1;
            })
            .where((e) => e >= 1 && e <= 7)
            .toSet()
            .toList()
          ..sort();
      }
      return <int>[];
    }

    final rawWorkoutDays = readWeekdays(json['workoutDays']);
    final rawRestDays = readWeekdays(json['restDays']);

    // Defaults for legacy payloads.
    var workoutDays = rawWorkoutDays;
    var restDays = rawRestDays;
    if (workoutDays.isEmpty && restDays.isEmpty) {
      workoutDays = const [1, 2, 3, 4, 5, 6];
      restDays = const [7];
    } else if (workoutDays.isEmpty && restDays.isNotEmpty) {
      // Compute workoutDays as complement of restDays.
      final restSet = restDays.toSet();
      workoutDays = [for (var i = 1; i <= 7; i++) if (!restSet.contains(i)) i];
    } else if (workoutDays.isNotEmpty && restDays.isEmpty) {
      // Compute restDays as complement of workoutDays.
      final wSet = workoutDays.toSet();
      restDays = [for (var i = 1; i <= 7; i++) if (!wSet.contains(i)) i];
      if (restDays.isEmpty) restDays = const [7];
    }

    // Ensure no overlap (rest wins).
    final restSet = restDays.toSet();
    workoutDays = workoutDays.where((d) => !restSet.contains(d)).toSet().toList()..sort();
    restDays = restSet.toList()..sort();

    // Safety: never allow an empty workout schedule.
    if (workoutDays.isEmpty) {
      workoutDays = const [1, 3, 5];
      restDays = [2, 4, 6, 7];
    }

    return WorkoutProfile(
      heightCm: d(json['heightCm']),
      weightKg: d(json['weightKg']),
      goalHeightCm: d(json['goalHeightCm']),
      goalWeightKg: d(json['goalWeightKg']),
      disability: json['disability'] != null
          ? WorkoutDisability.fromJson(Map<String, dynamic>.from(json['disability'] as Map))
          : WorkoutDisability.none(),
      workoutDays: workoutDays,
      restDays: restDays,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'heightCm': heightCm,
      'weightKg': weightKg,
      'goalHeightCm': goalHeightCm,
      'goalWeightKg': goalWeightKg,
      'disability': disability.toJson(),
      'workoutDays': workoutDays,
      'restDays': restDays,
    };
  }

  WorkoutProfile copyWith({
    double? heightCm,
    double? weightKg,
    double? goalHeightCm,
    double? goalWeightKg,
    WorkoutDisability? disability,
    List<int>? workoutDays,
    List<int>? restDays,
  }) {
    return WorkoutProfile(
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      goalHeightCm: goalHeightCm ?? this.goalHeightCm,
      goalWeightKg: goalWeightKg ?? this.goalWeightKg,
      disability: disability ?? this.disability,
      workoutDays: workoutDays ?? this.workoutDays,
      restDays: restDays ?? this.restDays,
    );
  }
}

class WorkoutWeightEntry {
  final int dayKey; // YYYYMMDD
  final double weightKg;
  final int atMs;

  const WorkoutWeightEntry({required this.dayKey, required this.weightKg, required this.atMs});

  factory WorkoutWeightEntry.fromJson(Map<String, dynamic> json) {
    return WorkoutWeightEntry(
      dayKey: (json['dayKey'] ?? 0) as int,
      weightKg: (json['weightKg'] ?? 0).toDouble(),
      atMs: (json['atMs'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dayKey': dayKey,
      'weightKg': weightKg,
      'atMs': atMs,
    };
  }
}

class WorkoutExercise {
  final String name;
  final String? description;
  final String area; // e.g. upper, lower, core, full
  final int sets;
  final int reps;
  final int secondsPerSet;
  final double met;

  const WorkoutExercise({
    required this.name,
    this.description,
    required this.area,
    required this.sets,
    required this.reps,
    required this.secondsPerSet,
    required this.met,
  });

  factory WorkoutExercise.fromJson(Map<String, dynamic> json) {
    return WorkoutExercise(
      name: (json['name'] ?? '') as String,
      description: json['description'] as String?,
      area: (json['area'] ?? '') as String,
      sets: (json['sets'] ?? 0) as int,
      reps: (json['reps'] ?? 0) as int,
      secondsPerSet: (json['secondsPerSet'] ?? 0) as int,
      met: (json['met'] ?? 0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'description': description,
      'area': area,
      'sets': sets,
      'reps': reps,
      'secondsPerSet': secondsPerSet,
      'met': met,
    };
  }
}

class WorkoutCompletion {
  final int dayKey; // YYYYMMDD
  final int completedAtMs;
  /// 1..5: very easy..very difficult
  final int difficultyRating;
  final String area;
  final double caloriesBurned;
  final List<WorkoutExercise> exercises;

  const WorkoutCompletion({
    required this.dayKey,
    required this.completedAtMs,
    required this.difficultyRating,
    required this.area,
    required this.caloriesBurned,
    required this.exercises,
  });

  factory WorkoutCompletion.fromJson(Map<String, dynamic> json) {
    return WorkoutCompletion(
      dayKey: (json['dayKey'] ?? 0) as int,
      completedAtMs: (json['completedAtMs'] ?? 0) as int,
      difficultyRating: (json['difficultyRating'] ?? 3) as int,
      area: (json['area'] ?? '') as String,
      caloriesBurned: (json['caloriesBurned'] ?? 0).toDouble(),
      exercises: (json['exercises'] as List?)
              ?.whereType<Map>()
              .map((m) => WorkoutExercise.fromJson(Map<String, dynamic>.from(m)))
              .toList() ??
          const <WorkoutExercise>[],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dayKey': dayKey,
      'completedAtMs': completedAtMs,
      'difficultyRating': difficultyRating,
      'area': area,
      'caloriesBurned': caloriesBurned,
      'exercises': exercises.map((e) => e.toJson()).toList(),
    };
  }
}

class WorkoutState {
  final WorkoutProfile profile;
  final List<WorkoutCompletion> history;
  final List<WorkoutWeightEntry> weightLog;

  /// User-selected exercise substitutions.
  ///
  /// Key: the original (generated) exercise name.
  /// Value: the substitute exercise name to display/use instead.
  ///
  /// These are applied at render/record time so we can still identify the
  /// original slot by its base name.
  final Map<String, String> exerciseSubstitutions;

  /// When > 0, the next N workouts should be a "deload" (reduced intensity).
  ///
  /// This is a lightweight recovery mechanism driven by recent difficulty +
  /// frequency.
  final int deloadRemainingSessions;

  /// Adaptive intensity per area: 1..5 (default 3).
  final Map<String, int> intensityByArea;

  const WorkoutState({
    required this.profile,
    required this.history,
    required this.weightLog,
    required this.exerciseSubstitutions,
    required this.deloadRemainingSessions,
    required this.intensityByArea,
  });

  factory WorkoutState.initial() {
    return WorkoutState(
      profile: WorkoutProfile.initial(),
      history: const [],
      weightLog: const [],
      exerciseSubstitutions: const {},
      deloadRemainingSessions: 0,
      intensityByArea: const {},
    );
  }

  int intensityForArea(String area) {
    final v = intensityByArea[area];
    final base = (v ?? 3).clamp(1, 5);
    if (deloadRemainingSessions <= 0) return base;
    return (base - 1).clamp(1, 5);
  }

  factory WorkoutState.fromJson(Map<String, dynamic> json) {
    final rawIntensity = (json['intensityByArea'] as Map?)
            ?.map((k, v) => MapEntry(k.toString(), (v as num).toInt())) ??
        <String, int>{};

    final rawSubs = (json['exerciseSubstitutions'] as Map?)
        ?.map((k, v) => MapEntry(k.toString(), v.toString())) ??
      <String, String>{};

    return WorkoutState(
      profile: json['profile'] != null
          ? WorkoutProfile.fromJson(Map<String, dynamic>.from(json['profile'] as Map))
          : WorkoutProfile.initial(),
      history: (json['history'] as List?)
              ?.whereType<Map>()
              .map((m) => WorkoutCompletion.fromJson(Map<String, dynamic>.from(m)))
              .toList() ??
          const <WorkoutCompletion>[],
      weightLog: (json['weightLog'] as List?)
              ?.whereType<Map>()
              .map((m) => WorkoutWeightEntry.fromJson(Map<String, dynamic>.from(m)))
              .toList() ??
          const <WorkoutWeightEntry>[],
      exerciseSubstitutions: rawSubs,
      deloadRemainingSessions: (json['deloadRemainingSessions'] ?? 0) as int,
      intensityByArea: rawIntensity,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'profile': profile.toJson(),
      'history': history.map((h) => h.toJson()).toList(),
      'weightLog': weightLog.map((w) => w.toJson()).toList(),
      'exerciseSubstitutions': exerciseSubstitutions,
      'deloadRemainingSessions': deloadRemainingSessions,
      'intensityByArea': intensityByArea,
    };
  }

  WorkoutState copyWith({
    WorkoutProfile? profile,
    List<WorkoutCompletion>? history,
    List<WorkoutWeightEntry>? weightLog,
    Map<String, String>? exerciseSubstitutions,
    int? deloadRemainingSessions,
    Map<String, int>? intensityByArea,
  }) {
    return WorkoutState(
      profile: profile ?? this.profile,
      history: history ?? this.history,
      weightLog: weightLog ?? this.weightLog,
      exerciseSubstitutions: exerciseSubstitutions ?? this.exerciseSubstitutions,
      deloadRemainingSessions: deloadRemainingSessions ?? this.deloadRemainingSessions,
      intensityByArea: intensityByArea ?? this.intensityByArea,
    );
  }
}
