import '../models/focus_session.dart';
import '../models/quest.dart';
import 'mission_rollup_service.dart';

class MissionDetailsStats {
  final int last7DaysMinutes;
  final int last7DaysSessions;

  /// Total minutes in [bestLookbackDays] used for best hour/day computations.
  final int lookbackMinutes;
  final int lookbackSessions;

  /// 0-23 or null if no data.
  final int? bestHour;

  /// 1-7 (DateTime.weekday) or null if no data.
  final int? bestWeekday;

  const MissionDetailsStats({
    required this.last7DaysMinutes,
    required this.last7DaysSessions,
    required this.lookbackMinutes,
    required this.lookbackSessions,
    required this.bestHour,
    required this.bestWeekday,
  });

  String get bestHourLabel {
    final h = bestHour;
    if (h == null) return '—';

    final suffix = h >= 12 ? 'PM' : 'AM';
    var hour12 = h % 12;
    if (hour12 == 0) hour12 = 12;
    return '$hour12 $suffix';
  }

  String get bestWeekdayLabel {
    final w = bestWeekday;
    if (w == null) return '—';

    return switch (w) {
      DateTime.monday => 'Mon',
      DateTime.tuesday => 'Tue',
      DateTime.wednesday => 'Wed',
      DateTime.thursday => 'Thu',
      DateTime.friday => 'Fri',
      DateTime.saturday => 'Sat',
      DateTime.sunday => 'Sun',
      _ => '—',
    };
  }
}

class MissionDetailsService {
  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _roundedMinutesFromMs(int ms) {
    if (ms <= 0) return 0;
    return (ms + 30000) ~/ 60000; // nearest minute
  }

  static MissionDetailsStats compute({
    required Quest quest,
    required List<FocusSessionLogEntry> history,
    required Map<String, Quest> questsById,
    DateTime? now,
    bool rollupSubMissions = false,
    int bestLookbackDays = 30,
  }) {
    final n = now ?? DateTime.now();

    final last7Start = _dayStart(n).subtract(const Duration(days: 6));
    final lookbackStart = _dayStart(n).subtract(Duration(days: bestLookbackDays - 1));

    bool isRelevant(FocusSessionLogEntry log) {
      if (MissionRollupService.isCustomLog(log)) return false;
      final id = rollupSubMissions
          ? MissionRollupService.rolledUpMissionIdFor(questId: log.questId, questsById: questsById)
          : log.questId;
      return id == quest.id;
    }

    var last7Minutes = 0;
    var last7Sessions = 0;

    var lookbackMinutes = 0;
    var lookbackSessions = 0;

    final minutesByHour = List<int>.filled(24, 0);
    final minutesByWeekday = List<int>.filled(7, 0); // 0..6 for Mon..Sun

    for (final log in history) {
      if (!isRelevant(log)) continue;

      final started = DateTime.fromMillisecondsSinceEpoch(log.startedAt);
      final minutes = _roundedMinutesFromMs(log.totalMs);

      if (!started.isBefore(last7Start) && !started.isAfter(n)) {
        last7Sessions++;
        last7Minutes += minutes;
      }

      if (!started.isBefore(lookbackStart) && !started.isAfter(n)) {
        lookbackSessions++;
        lookbackMinutes += minutes;

        final hour = started.hour.clamp(0, 23);
        minutesByHour[hour] += minutes;

        final w = (started.weekday - 1).clamp(0, 6);
        minutesByWeekday[w] += minutes;
      }
    }

    int? bestIndex(List<int> buckets) {
      var bestI = -1;
      var bestV = 0;
      for (var i = 0; i < buckets.length; i++) {
        final v = buckets[i];
        if (v > bestV) {
          bestV = v;
          bestI = i;
        }
      }
      if (bestI < 0 || bestV <= 0) return null;
      return bestI;
    }

    final bestHour = bestIndex(minutesByHour);
    final bestWeekday0 = bestIndex(minutesByWeekday);

    return MissionDetailsStats(
      last7DaysMinutes: last7Minutes,
      last7DaysSessions: last7Sessions,
      lookbackMinutes: lookbackMinutes,
      lookbackSessions: lookbackSessions,
      bestHour: bestHour,
      bestWeekday: bestWeekday0 == null ? null : (bestWeekday0 + 1),
    );
  }
}
