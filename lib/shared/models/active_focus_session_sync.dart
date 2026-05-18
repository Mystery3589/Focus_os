class ActiveFocusSessionSyncState {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;

  /// Identifier of the open focus session.
  final String sessionId;

  /// Quest/mission identifier. For custom sessions this may also start with "custom-".
  final String questId;

  /// Optional heading/title (mostly used for custom sessions).
  final String? heading;

  /// "running" | "paused"
  final String status;

  /// Session creation timestamp (ms since epoch).
  final int createdAtMs;

  /// Accumulated time (ms) for fully-closed segments.
  ///
  /// When [status] is "running", the currently-running segment is represented
  /// separately via [runningSinceMs].
  final int accumulatedMs;

  /// When [status] is "running", this is the start timestamp (ms since epoch)
  /// of the current segment; otherwise null.
  final int? runningSinceMs;

  /// The device id that currently owns the session.
  final String? controlledByDeviceId;

  /// Human-friendly label for [controlledByDeviceId].
  final String? controlledByDeviceLabel;

  /// Heartbeat timestamp (ms since epoch) written by the controller device.
  final int lastHeartbeatAtMs;

  const ActiveFocusSessionSyncState({
    required this.schemaVersion,
    required this.sessionId,
    required this.questId,
    required this.heading,
    required this.status,
    required this.createdAtMs,
    required this.accumulatedMs,
    required this.runningSinceMs,
    required this.controlledByDeviceId,
    required this.controlledByDeviceLabel,
    required this.lastHeartbeatAtMs,
  });

  bool get isRunning => status == 'running';

  bool get isPaused => status == 'paused';

  int elapsedMsAt(int nowMs) {
    final base = accumulatedMs < 0 ? 0 : accumulatedMs;
    if (!isRunning) return base;
    final since = runningSinceMs;
    if (since == null) return base;
    final delta = nowMs - since;
    return base + (delta > 0 ? delta : 0);
  }

  ActiveFocusSessionSyncState copyWith({
    int? schemaVersion,
    String? sessionId,
    String? questId,
    String? heading,
    String? status,
    int? createdAtMs,
    int? accumulatedMs,
    int? runningSinceMs,
    String? controlledByDeviceId,
    String? controlledByDeviceLabel,
    int? lastHeartbeatAtMs,
  }) {
    return ActiveFocusSessionSyncState(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      sessionId: sessionId ?? this.sessionId,
      questId: questId ?? this.questId,
      heading: heading ?? this.heading,
      status: status ?? this.status,
      createdAtMs: createdAtMs ?? this.createdAtMs,
      accumulatedMs: accumulatedMs ?? this.accumulatedMs,
      runningSinceMs: runningSinceMs ?? this.runningSinceMs,
      controlledByDeviceId: controlledByDeviceId ?? this.controlledByDeviceId,
      controlledByDeviceLabel: controlledByDeviceLabel ?? this.controlledByDeviceLabel,
      lastHeartbeatAtMs: lastHeartbeatAtMs ?? this.lastHeartbeatAtMs,
    );
  }

  static int _asInt(dynamic v, int fallback) {
    if (v is int) return v;
    if (v is num) return v.toInt();
    if (v is String) return int.tryParse(v) ?? fallback;
    return fallback;
  }

  factory ActiveFocusSessionSyncState.fromJson(Map<String, dynamic> json) {
    final schemaV = _asInt(json['schemaVersion'], currentSchemaVersion);
    final runningSince = json['runningSinceMs'];
    final runningSinceMs = (runningSince == null) ? null : _asInt(runningSince, 0);
    return ActiveFocusSessionSyncState(
      schemaVersion: schemaV,
      sessionId: (json['sessionId'] ?? '') as String,
      questId: (json['questId'] ?? '') as String,
      heading: json['heading'] as String?,
      status: (json['status'] ?? 'paused') as String,
      createdAtMs: _asInt(json['createdAtMs'], 0),
      accumulatedMs: _asInt(json['accumulatedMs'], 0),
      runningSinceMs: runningSinceMs == 0 ? null : runningSinceMs,
      controlledByDeviceId: json['controlledByDeviceId'] as String?,
      controlledByDeviceLabel: json['controlledByDeviceLabel'] as String?,
      lastHeartbeatAtMs: _asInt(json['lastHeartbeatAtMs'], 0),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'sessionId': sessionId,
      'questId': questId,
      'heading': heading,
      'status': status,
      'createdAtMs': createdAtMs,
      'accumulatedMs': accumulatedMs,
      'runningSinceMs': runningSinceMs,
      'controlledByDeviceId': controlledByDeviceId,
      'controlledByDeviceLabel': controlledByDeviceLabel,
      'lastHeartbeatAtMs': lastHeartbeatAtMs,
    };
  }
}
