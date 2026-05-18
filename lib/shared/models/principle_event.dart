class PrincipleEvent {
  /// Unique id for the event (UUID).
  final String id;

  final String principleId;

  /// Event type (string for forward compatibility).
  ///
  /// Examples:
  /// - violation
  /// - adherence
  /// - note
  final String type;

  /// Local timestamp in milliseconds since epoch.
  final int atMs;

  /// Optional context for the event (human-readable).
  final String? context;

  /// Optional confidence 0..1 (when inferred heuristically).
  final double? confidence;

  const PrincipleEvent({
    required this.id,
    required this.principleId,
    required this.type,
    required this.atMs,
    this.context,
    this.confidence,
  });

  factory PrincipleEvent.fromJson(Map<String, dynamic> json) {
    double? d(dynamic v) {
      if (v == null) return null;
      if (v is num) return v.toDouble();
      return double.tryParse(v.toString());
    }

    return PrincipleEvent(
      id: (json['id'] ?? '') as String,
      principleId: (json['principleId'] ?? '') as String,
      type: (json['type'] ?? '') as String,
      atMs: (json['atMs'] ?? 0) as int,
      context: json['context'] as String?,
      confidence: d(json['confidence']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'principleId': principleId,
      'type': type,
      'atMs': atMs,
      'context': context,
      'confidence': confidence,
    };
  }
}
