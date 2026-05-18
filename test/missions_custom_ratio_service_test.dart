import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/services/missions_custom_ratio_service.dart';

FocusSessionLogEntry _log({
  required String id,
  required String questId,
  required int endedAt,
  String? difficulty,
}) {
  return FocusSessionLogEntry(
    id: id,
    questId: questId,
    startedAt: endedAt - 1000,
    endedAt: endedAt,
    segments: const [],
    totalMs: 1000,
    earnedExp: 10,
    difficulty: difficulty,
    questTitle: null,
  );
}

void main() {
  test('compute counts mission vs custom with cutoff', () {
    final history = <FocusSessionLogEntry>[
      _log(id: '1', questId: 'q1', endedAt: 1000),
      _log(id: '2', questId: 'custom-123', endedAt: 2000),
      _log(id: '3', questId: 'q2', endedAt: 3000),
      _log(id: '4', questId: 'q3', endedAt: 4000, difficulty: 'CUSTOM'),
      _log(id: '5', questId: 'q4', endedAt: 500), // before cutoff
    ];

    final r = MissionsCustomRatioService.compute(history: history, cutoffMs: 1000);

    // Included: endedAt >= 1000 => ids 1..4
    expect(r.missionSessions, 2);
    expect(r.customSessions, 2);
    expect(r.total, 4);
    expect(r.missionPct, closeTo(50.0, 0.0001));
    expect(r.customPct, closeTo(50.0, 0.0001));
  });

  test('compute handles empty history', () {
    final r = MissionsCustomRatioService.compute(history: const [], cutoffMs: 0);
    expect(r.total, 0);
    expect(r.missionPct, 0);
    expect(r.customPct, 0);
  });
}
