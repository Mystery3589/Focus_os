class WellbeingState {
  final int bodyPct;
  final int mindPct;

  /// When the scores were last updated (ms since epoch).
  final int? lastScoredAtMs;

  /// Model identifier used for the last update (if any).
  final String? lastAiModel;

  /// Last AI error message (if any). This is intended for user-facing diagnostics
  /// and should be short.
  final String? lastAiError;

  /// Optional explanation / rationale of the last update.
  final String? lastAiExplanation;

  const WellbeingState({
    required this.bodyPct,
    required this.mindPct,
    this.lastScoredAtMs,
    this.lastAiModel,
    this.lastAiError,
    this.lastAiExplanation,
  });

  static int _clampPct(int v) => v.clamp(0, 100);

  static const WellbeingState initial = WellbeingState(
    bodyPct: 50,
    mindPct: 50,
    lastScoredAtMs: null,
    lastAiModel: null,
    lastAiError: null,
    lastAiExplanation: null,
  );

  factory WellbeingState.fromJson(Map<String, dynamic> json) {
    final rawBody = json['bodyPct'] ?? json['body'] ?? 50;
    final rawMind = json['mindPct'] ?? json['mind'] ?? 50;

    final body = (rawBody is num ? rawBody.toInt() : (rawBody is int ? rawBody : 50));
    final mind = (rawMind is num ? rawMind.toInt() : (rawMind is int ? rawMind : 50));

    return WellbeingState(
      bodyPct: _clampPct(body),
      mindPct: _clampPct(mind),
      lastScoredAtMs: (json['lastScoredAtMs'] is num) ? (json['lastScoredAtMs'] as num).toInt() : json['lastScoredAtMs'] as int?,
      lastAiModel: json['lastAiModel'] as String?,
      lastAiError: json['lastAiError'] as String?,
      lastAiExplanation: json['lastAiExplanation'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bodyPct': bodyPct,
      'mindPct': mindPct,
      'lastScoredAtMs': lastScoredAtMs,
      'lastAiModel': lastAiModel,
      'lastAiError': lastAiError,
      'lastAiExplanation': lastAiExplanation,
    };
  }

  WellbeingState copyWith({
    int? bodyPct,
    int? mindPct,
    Object? lastScoredAtMs = _wbUnset,
    Object? lastAiModel = _wbUnset,
    Object? lastAiError = _wbUnset,
    Object? lastAiExplanation = _wbUnset,
  }) {
    return WellbeingState(
      bodyPct: _clampPct(bodyPct ?? this.bodyPct),
      mindPct: _clampPct(mindPct ?? this.mindPct),
      lastScoredAtMs: lastScoredAtMs is _WbUnset ? this.lastScoredAtMs : lastScoredAtMs as int?,
      lastAiModel: lastAiModel is _WbUnset ? this.lastAiModel : lastAiModel as String?,
      lastAiError: lastAiError is _WbUnset ? this.lastAiError : lastAiError as String?,
      lastAiExplanation: lastAiExplanation is _WbUnset ? this.lastAiExplanation : lastAiExplanation as String?,
    );
  }
}

/// Internal sentinel used for copyWith optional nulls.
class _WbUnset {
  const _WbUnset();
}

const _wbUnset = _WbUnset();
