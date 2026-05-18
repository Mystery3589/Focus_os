import 'dart:math';

import '../models/focus_session.dart';
import '../models/quest.dart';
import 'mission_rollup_service.dart';

class SkillBestWindow {
  /// Best hour of day (0-23). Null when there is no data.
  final int? bestHour;

  /// Best weekday (0=Mon..6=Sun). Null when there is no data.
  final int? bestWeekday;

  /// Minutes in the best (weekday,hour) cell.
  final int bestCellMinutes;

  const SkillBestWindow({
    required this.bestHour,
    required this.bestWeekday,
    required this.bestCellMinutes,
  });

  static const empty = SkillBestWindow(bestHour: null, bestWeekday: null, bestCellMinutes: 0);
}

class SkillInsightsService {
  static Map<String, SkillBestWindow> bestWindowBySkillId({
    required List<FocusSessionLogEntry> history,
    required List<Quest> quests,
    DateTime? now,
    int windowDays = 28,
  }) {
    final anchor = now ?? DateTime.now();
    final cutoff = DateTime(anchor.year, anchor.month, anchor.day).subtract(Duration(days: windowDays - 1));

    final questsById = <String, Quest>{for (final q in quests) q.id: q};

    // skillId -> heatmap[weekday][hour]
    final heatmapBySkill = <String, List<List<int>>>{};

    List<List<int>> heatmapFor(String skillId) {
      return heatmapBySkill.putIfAbsent(skillId, () => List.generate(7, (_) => List<int>.filled(24, 0)));
    }

    for (final log in history) {
      final end = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      if (end.isBefore(cutoff)) continue;

      if (MissionRollupService.isCustomLog(log)) continue;

      final rolledUpId = MissionRollupService.rolledUpMissionIdFor(
        questId: log.questId,
        questsById: questsById,
      );

      final q = questsById[rolledUpId] ?? questsById[log.questId];
      final skillId = q?.skillId;
      if (skillId == null || skillId.trim().isEmpty) continue;

      final start = DateTime.fromMillisecondsSinceEpoch(log.startedAt);

      _accumulateHeatmap(
        heatmapMinutes: heatmapFor(skillId),
        start: start,
        endExclusive: end,
      );
    }

    final out = <String, SkillBestWindow>{};
    for (final entry in heatmapBySkill.entries) {
      final heatmap = entry.value;
      var maxCell = 0;
      int? bestHour;
      int? bestWeekday;
      for (int wd = 0; wd < 7; wd++) {
        for (int h = 0; h < 24; h++) {
          final v = heatmap[wd][h];
          if (v > maxCell) {
            maxCell = v;
            bestHour = h;
            bestWeekday = wd;
          }
        }
      }

      out[entry.key] = SkillBestWindow(
        bestHour: bestHour,
        bestWeekday: bestWeekday,
        bestCellMinutes: maxCell,
      );
    }

    return out;
  }

  static String weekdayLabel(int weekdayIndex) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    if (weekdayIndex < 0 || weekdayIndex >= labels.length) return '--';
    return labels[weekdayIndex];
  }

  static String formatHourRange(int hour24) {
    String h(int x) {
      final hour = x % 24;
      final suffix = hour >= 12 ? 'pm' : 'am';
      final twelve = hour % 12 == 0 ? 12 : hour % 12;
      return '$twelve$suffix';
    }

    return '${h(hour24)}–${h(hour24 + 1)}';
  }

  /// Distributes focus minutes across hour boundaries to avoid
  /// misleading “all minutes go to the start hour” artifacts.
  static void _accumulateHeatmap({
    required List<List<int>> heatmapMinutes,
    required DateTime start,
    required DateTime endExclusive,
  }) {
    if (!start.isBefore(endExclusive)) return;

    var cursor = start;
    while (cursor.isBefore(endExclusive)) {
      final nextHour = DateTime(cursor.year, cursor.month, cursor.day, cursor.hour).add(const Duration(hours: 1));
      final segEnd = nextHour.isBefore(endExclusive) ? nextHour : endExclusive;

      final ms = segEnd.difference(cursor).inMilliseconds;
      final minutes = (ms / 60000.0);

      // weekday: Mon=1..Sun=7
      final wd = cursor.weekday - DateTime.monday;
      if (wd >= 0 && wd < 7) {
        heatmapMinutes[wd][cursor.hour] += minutes.round();
      }

      cursor = segEnd;
    }
  }
}
