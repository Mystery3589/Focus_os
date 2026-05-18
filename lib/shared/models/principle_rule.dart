class PrincipleRule {
  /// Rule type identifier (string for forward compatibility).
  ///
  /// Supported kinds (MVP):
  /// - no_break_taken_during_focus
  /// - no_mission_abandon
  /// - require_habit_daily
  /// - require_workout_daily
  final String kind;

  /// Arbitrary parameters for the rule.
  ///
  /// Examples:
  /// - {"habitId": "..."}
  /// - {"habitTitle": "Meditate"}
  final Map<String, dynamic> params;

  const PrincipleRule({
    required this.kind,
    required this.params,
  });

  factory PrincipleRule.fromJson(Map<String, dynamic> json) {
    return PrincipleRule(
      kind: (json['kind'] ?? '') as String,
      params: (json['params'] is Map)
          ? Map<String, dynamic>.from(json['params'] as Map)
          : <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'kind': kind,
      'params': params,
    };
  }
}
