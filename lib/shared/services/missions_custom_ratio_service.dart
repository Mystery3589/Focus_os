import '../models/focus_session.dart';
import 'mission_rollup_service.dart';

class MissionsVsCustomRatio {
  final int missionSessions;
  final int customSessions;

  const MissionsVsCustomRatio({
    required this.missionSessions,
    required this.customSessions,
  });

  int get total => missionSessions + customSessions;

  double get missionPct => total <= 0 ? 0 : (missionSessions / total) * 100.0;
  double get customPct => total <= 0 ? 0 : (customSessions / total) * 100.0;
}

class MissionsCustomRatioService {
  /// Computes counts of mission vs custom sessions within a time window.
  ///
  /// A log is included when `endedAt >= cutoffMs`.
  static MissionsVsCustomRatio compute({
    required List<FocusSessionLogEntry> history,
    required int cutoffMs,
  }) {
    var missions = 0;
    var custom = 0;

    for (final log in history) {
      if (log.endedAt < cutoffMs) continue;
      if (MissionRollupService.isCustomLog(log)) {
        custom += 1;
      } else {
        missions += 1;
      }
    }

    return MissionsVsCustomRatio(missionSessions: missions, customSessions: custom);
  }
}
