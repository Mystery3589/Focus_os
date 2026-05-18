class StreakTimelineCell {
  final int dayKey; // YYYYMMDD
  final int minutes;

  const StreakTimelineCell({required this.dayKey, required this.minutes});
}

class StreakTimelineService {
  static int dayKeyFromDate(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static DateTime dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  /// Builds a contiguous list of cells for the last [days] days (inclusive of today),
  /// ordered from oldest -> newest.
  static List<StreakTimelineCell> buildCells(
    Map<int, int> minutesByDay, {
    DateTime? now,
    int days = 28,
  }) {
    final anchor = dayStart(now ?? DateTime.now());
    final start = anchor.subtract(Duration(days: days - 1));

    final out = <StreakTimelineCell>[];
    for (int i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final key = dayKeyFromDate(d);
      final minutes = minutesByDay[key] ?? 0;
      out.add(StreakTimelineCell(dayKey: key, minutes: minutes));
    }
    return out;
  }

  /// Bucket minutes into 4 intensity levels for UI shading.
  ///
  /// 0 = none, 1 = light, 2 = medium, 3 = heavy
  static int intensityBucket(int minutes) {
    if (minutes <= 0) return 0;
    if (minutes < 25) return 1;
    if (minutes < 60) return 2;
    return 3;
  }
}
