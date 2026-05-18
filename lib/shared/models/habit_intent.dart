class HabitIntent {
  final String id;

  /// User-provided text for the intent.
  final String text;

  /// "build" or "break".
  final String kind;

  final int createdAtMs;
  final bool archived;

  const HabitIntent({
    required this.id,
    required this.text,
    required this.kind,
    required this.createdAtMs,
    required this.archived,
  });

  factory HabitIntent.fromJson(Map<String, dynamic> json) {
    return HabitIntent(
      id: (json['id'] ?? '') as String,
      text: (json['text'] ?? '') as String,
      kind: (json['kind'] ?? 'build') as String,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      archived: (json['archived'] ?? false) as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'text': text,
      'kind': kind,
      'createdAtMs': createdAtMs,
      'archived': archived,
    };
  }

  HabitIntent copyWith({
    String? id,
    String? text,
    String? kind,
    int? createdAtMs,
    bool? archived,
  }) {
    return HabitIntent(
      id: id ?? this.id,
      text: text ?? this.text,
      kind: kind ?? this.kind,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      archived: archived ?? this.archived,
    );
  }
}
