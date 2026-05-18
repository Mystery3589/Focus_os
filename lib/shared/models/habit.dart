class HabitCompletion {
  /// Day key in YYYYMMDD.
  final int dayKey;

  /// Timestamp when the habit was marked complete.
  final int completedAtMs;

  const HabitCompletion({required this.dayKey, required this.completedAtMs});

  factory HabitCompletion.fromJson(Map<String, dynamic> json) {
    return HabitCompletion(
      dayKey: (json['dayKey'] ?? 0) as int,
      completedAtMs: (json['completedAtMs'] ?? 0) as int,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'dayKey': dayKey,
      'completedAtMs': completedAtMs,
    };
  }
}

class Habit {
  static const Object _unset = Object();

  final String id;
  final String title;
  final int createdAtMs;
  final bool archived;

  /// When true, the app may schedule a reminder for this habit (if global
  /// notifications + habit reminders are enabled).
  final bool remind;

  /// Optional user notes for this habit (why it matters, plan, cue, etc.).
  final String? notes;

  /// Optional organization labels.
  ///
  /// The first tag is treated as the "primary" tag for grouping in the UI.
  final List<String> tags;

  /// Completions (supports timestamps for analytics).
  ///
  /// Backward compatibility: older payloads used `completedDays`.
  final List<HabitCompletion> completions;

  const Habit({
    required this.id,
    required this.title,
    required this.createdAtMs,
    required this.archived,
    this.remind = false,
    this.notes,
    this.tags = const [],
    required this.completions,
  });

  /// Returns unique day keys (YYYYMMDD) when this habit was completed.
  List<int> get completedDays {
    final set = <int>{};
    for (final c in completions) {
      if (c.dayKey > 0) set.add(c.dayKey);
    }
    final out = set.toList()..sort();
    return out;
  }

  bool isCompletedForDayKey(int dayKey) {
    return completions.any((c) => c.dayKey == dayKey);
  }

  int? completedAtMsForDayKey(int dayKey) {
    final c = completions.cast<HabitCompletion?>().firstWhere(
      (c) => c != null && c.dayKey == dayKey,
      orElse: () => null,
    );
    return c?.completedAtMs;
  }

  factory Habit.fromJson(Map<String, dynamic> json) {
        String? parseNotes(dynamic raw) {
          if (raw is! String) return null;
          final t = raw.trim();
          return t.isEmpty ? null : t;
        }

    List<String> parseTags(dynamic raw) {
      final list = raw is List ? raw : const [];
      const maxTags = 12;
      const maxLen = 28;

      final out = <String>[];
      final seenLower = <String>{};
      for (final e in list) {
        if (e is! String) continue;
        final t = e.trim();
        if (t.isEmpty) continue;
        final clipped = t.length > maxLen ? t.substring(0, maxLen) : t;
        final key = clipped.toLowerCase();
        if (seenLower.contains(key)) continue;
        seenLower.add(key);
        out.add(clipped);
        if (out.length >= maxTags) break;
      }
      return out;
    }

    // New format.
    final rawCompletions = (json['completions'] as List?)
        ?.whereType<Map>()
        .map((m) => HabitCompletion.fromJson(Map<String, dynamic>.from(m)))
        .toList();

    // Legacy format.
    final legacyDays = (json['completedDays'] as List?)?.map((e) => e as int).toList() ?? <int>[];

    List<HabitCompletion> migrateLegacy() {
      // We don't have a real completion timestamp, so use noon local time
      // (stable + makes "best hour" analytics reasonable).
      int noonFromKey(int key) {
        final y = key ~/ 10000;
        final m = (key % 10000) ~/ 100;
        final d = key % 100;
        return DateTime(y, m, d, 12).millisecondsSinceEpoch;
      }

      final out = <HabitCompletion>[];
      for (final k in legacyDays) {
        if (k <= 0) continue;
        out.add(HabitCompletion(dayKey: k, completedAtMs: noonFromKey(k)));
      }
      return out;
    }

    return Habit(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      archived: (json['archived'] ?? false) as bool,
      remind: (json['remind'] ?? false) as bool,
      notes: parseNotes(json['notes']),
      tags: parseTags(json['tags']),
      completions: rawCompletions ?? migrateLegacy(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'createdAtMs': createdAtMs,
      'archived': archived,
      'remind': remind,
      if (notes != null) 'notes': notes,
      'tags': tags,
      'completions': completions.map((c) => c.toJson()).toList(),
      // Keep legacy field for older clients.
      'completedDays': completedDays,
    };
  }

  Habit copyWith({
    String? id,
    String? title,
    int? createdAtMs,
    bool? archived,
    bool? remind,
    Object? notes = _unset,
    List<String>? tags,
    List<HabitCompletion>? completions,
  }) {
    return Habit(
      id: id ?? this.id,
      title: title ?? this.title,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      archived: archived ?? this.archived,
      remind: remind ?? this.remind,
      notes: notes == _unset ? this.notes : notes as String?,
      tags: tags ?? this.tags,
      completions: completions ?? this.completions,
    );
  }
}
