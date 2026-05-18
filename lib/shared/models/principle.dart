import 'principle_rule.dart';

class Principle {
  static const Object _unset = Object();

  final String id;
  final String title;
  final String? notes;

  /// 1..5 (higher = stricter). Used for severity/wording.
  final int strictness;

  final bool active;
  final int createdAtMs;

  /// Interpreted rule (internal). Keep it in JSON for determinism.
  final PrincipleRule rule;

  /// Throttling fields to avoid spamming the inbox.
  final int? lastTriggeredAtMs;
  final int? lastNotifiedAtMs;

  const Principle({
    required this.id,
    required this.title,
    required this.notes,
    required this.strictness,
    required this.active,
    required this.createdAtMs,
    required this.rule,
    required this.lastTriggeredAtMs,
    required this.lastNotifiedAtMs,
  });

  factory Principle.fromJson(Map<String, dynamic> json) {
    final ruleJson = json['rule'] is Map ? Map<String, dynamic>.from(json['rule'] as Map) : <String, dynamic>{};
    return Principle(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      notes: json['notes'] as String?,
      strictness: (json['strictness'] is int)
          ? (json['strictness'] as int)
          : (json['strictness'] is num ? (json['strictness'] as num).toInt() : 3),
      active: (json['active'] ?? true) as bool,
      createdAtMs: (json['createdAtMs'] ?? 0) as int,
      rule: PrincipleRule.fromJson(ruleJson),
      lastTriggeredAtMs: json['lastTriggeredAtMs'] is int ? (json['lastTriggeredAtMs'] as int) : (json['lastTriggeredAtMs'] is num ? (json['lastTriggeredAtMs'] as num).toInt() : null),
      lastNotifiedAtMs: json['lastNotifiedAtMs'] is int ? (json['lastNotifiedAtMs'] as int) : (json['lastNotifiedAtMs'] is num ? (json['lastNotifiedAtMs'] as num).toInt() : null),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'notes': notes,
      'strictness': strictness,
      'active': active,
      'createdAtMs': createdAtMs,
      'rule': rule.toJson(),
      'lastTriggeredAtMs': lastTriggeredAtMs,
      'lastNotifiedAtMs': lastNotifiedAtMs,
    };
  }

  Principle copyWith({
    String? id,
    String? title,
    String? notes,
    int? strictness,
    bool? active,
    int? createdAtMs,
    PrincipleRule? rule,
    Object? lastTriggeredAtMs = _unset,
    Object? lastNotifiedAtMs = _unset,
  }) {
    return Principle(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      strictness: strictness ?? this.strictness,
      active: active ?? this.active,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      rule: rule ?? this.rule,
      lastTriggeredAtMs: lastTriggeredAtMs == _unset ? this.lastTriggeredAtMs : lastTriggeredAtMs as int?,
      lastNotifiedAtMs: lastNotifiedAtMs == _unset ? this.lastNotifiedAtMs : lastNotifiedAtMs as int?,
    );
  }
}
