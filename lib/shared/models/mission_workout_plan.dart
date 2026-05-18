class MissionWorkoutExercise {
  final String name;
  final int sets;
  final int reps;
  final int secondsPerSet;
  final String? notes;

  const MissionWorkoutExercise({
    required this.name,
    required this.sets,
    required this.reps,
    required this.secondsPerSet,
    this.notes,
  });

  factory MissionWorkoutExercise.fromJson(Map<String, dynamic> json) {
    final rawName = (json['name'] ?? '') as String;
    final rawNotes = json['notes'];

    int asInt(dynamic v) {
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse((v ?? '').toString()) ?? 0;
    }

    final sets = asInt(json['sets']).clamp(0, 1000);
    final reps = asInt(json['reps']).clamp(0, 100000);
    final seconds = asInt(json['secondsPerSet']).clamp(0, 24 * 60 * 60);

    return MissionWorkoutExercise(
      name: rawName,
      sets: sets,
      reps: reps,
      secondsPerSet: seconds,
      notes: rawNotes is String ? rawNotes : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'sets': sets,
      'reps': reps,
      'secondsPerSet': secondsPerSet,
      'notes': notes,
    };
  }

  MissionWorkoutExercise copyWith({
    String? name,
    int? sets,
    int? reps,
    int? secondsPerSet,
    String? notes,
  }) {
    return MissionWorkoutExercise(
      name: name ?? this.name,
      sets: sets ?? this.sets,
      reps: reps ?? this.reps,
      secondsPerSet: secondsPerSet ?? this.secondsPerSet,
      notes: notes ?? this.notes,
    );
  }
}

class MissionWorkoutPlan {
  final List<MissionWorkoutExercise> exercises;

  /// Optional warm-up block.
  ///
  /// Not required for the first UI version, but included so we can expand
  /// without changing the payload shape later.
  final List<MissionWorkoutExercise> warmup;

  const MissionWorkoutPlan({
    required this.exercises,
    this.warmup = const <MissionWorkoutExercise>[],
  });

  factory MissionWorkoutPlan.empty() => const MissionWorkoutPlan(exercises: <MissionWorkoutExercise>[]);

  factory MissionWorkoutPlan.fromJson(Map<String, dynamic> json) {
    List<MissionWorkoutExercise> parseList(dynamic raw) {
      if (raw is! List) return <MissionWorkoutExercise>[];
      return raw
          .whereType<Map>()
          .map((e) => MissionWorkoutExercise.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return MissionWorkoutPlan(
      exercises: parseList(json['exercises']),
      warmup: parseList(json['warmup']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'exercises': exercises.map((e) => e.toJson()).toList(),
      'warmup': warmup.map((e) => e.toJson()).toList(),
    };
  }

  MissionWorkoutPlan copyWith({
    List<MissionWorkoutExercise>? exercises,
    List<MissionWorkoutExercise>? warmup,
  }) {
    return MissionWorkoutPlan(
      exercises: exercises ?? this.exercises,
      warmup: warmup ?? this.warmup,
    );
  }
}
