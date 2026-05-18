import '../models/habit.dart';

class HabitExportService {
  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  static int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static String _fmtDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  static String _weekdayLabel(int weekday) {
    return switch (weekday) {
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

  static int _currentStreak(Set<int> completedDayKeys, {required DateTime now}) {
    var streak = 0;
    var d = _dayStart(now);
    while (completedDayKeys.contains(_dayKey(d))) {
      streak++;
      d = d.subtract(const Duration(days: 1));
    }
    return streak;
  }

  static int _completedInLastNDays(Set<int> completedDayKeys, int n, {required DateTime now}) {
    var count = 0;
    var d = _dayStart(now);
    for (var i = 0; i < n; i++) {
      if (completedDayKeys.contains(_dayKey(d))) count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }

  static ({int weekday, int count})? _bestWeekday(Set<int> completedDayKeys, {required DateTime now, required int lookbackDays}) {
    if (completedDayKeys.isEmpty) return null;

    final end = _dayStart(now);
    final start = end.subtract(Duration(days: lookbackDays - 1));

    final counts = List<int>.filled(7, 0);
    for (final k in completedDayKeys) {
      if (k <= 0) continue;
      final y = k ~/ 10000;
      final m = (k % 10000) ~/ 100;
      final d = k % 100;
      final dt = DateTime(y, m, d);
      if (dt.isBefore(start) || dt.isAfter(end)) continue;
      counts[dt.weekday - 1] += 1;
    }

    var bestIdx = -1;
    var best = 0;
    for (var i = 0; i < 7; i++) {
      final c = counts[i];
      if (c > best) {
        best = c;
        bestIdx = i;
      }
    }

    if (bestIdx < 0 || best <= 0) return null;
    return (weekday: bestIdx + 1, count: best);
  }

  static String buildSummary(Habit habit, {DateTime? now}) {
    final n = now ?? DateTime.now();

    final completed = habit.completedDays.where((k) => k > 0).toSet();

    final streak = _currentStreak(completed, now: n);
    final last7 = _completedInLastNDays(completed, 7, now: n);
    final last30 = _completedInLastNDays(completed, 30, now: n);
    final best = _bestWeekday(completed, now: n, lookbackDays: 90);

    final createdAt = habit.createdAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(habit.createdAtMs) : null;
    final totalCompletions = completed.length;
    final tags = habit.tags.map((t) => t.trim()).where((t) => t.isNotEmpty).toList();

    // Last completed day (if any).
    final lastCompletedKey = completed.isEmpty ? null : (completed.toList()..sort()).last;
    DateTime? lastCompletedDate;
    if (lastCompletedKey != null) {
      final y = lastCompletedKey ~/ 10000;
      final m = (lastCompletedKey % 10000) ~/ 100;
      final d = lastCompletedKey % 100;
      lastCompletedDate = DateTime(y, m, d);
    }

    final lines = <String>[];
    lines.add('Habit: ${habit.title}');
    if (tags.isNotEmpty) lines.add('Tags: ${tags.join(', ')}');
    lines.add('Archived: ${habit.archived ? 'yes' : 'no'}');
    lines.add('Remind me: ${habit.remind ? 'yes' : 'no'}');
    if (createdAt != null) lines.add('Created: ${_fmtDate(createdAt)}');
    if ((habit.notes ?? '').trim().isNotEmpty) {
      lines.add('Notes: ${(habit.notes ?? '').trim()}');
    }
    lines.add('');
    lines.add('Completions: $totalCompletions total');
    lines.add('Streak: $streak day${streak == 1 ? '' : 's'}');
    lines.add('Last 7 days: $last7/7');
    lines.add('Last 30 days: $last30/30');
    if (best != null) {
      lines.add('Best weekday (90d): ${_weekdayLabel(best.weekday)} (${best.count})');
    }
    if (lastCompletedDate != null) {
      lines.add('Last completed: ${_fmtDate(lastCompletedDate)}');
    }

    return lines.join('\n');
  }

  static String _csvEscape(String s) {
    final needs = s.contains(',') || s.contains('"') || s.contains('\n') || s.contains('\r');
    if (!needs) return s;
    final escaped = s.replaceAll('"', '""');
    return '"$escaped"';
  }

  static String buildCsv(Habit habit, {bool includeHeader = true}) {
    final rows = <List<String>>[];

    if (includeHeader) {
      rows.add(['habit_id', 'habit_title', 'day_key', 'completed_at_ms', 'completed_at_iso']);
    }

    final completions = habit.completions.where((c) => c.dayKey > 0).toList()
      ..sort((a, b) => a.dayKey.compareTo(b.dayKey));

    for (final c in completions) {
      final iso = c.completedAtMs > 0 ? DateTime.fromMillisecondsSinceEpoch(c.completedAtMs).toIso8601String() : '';
      rows.add([
        habit.id,
        habit.title,
        c.dayKey.toString(),
        c.completedAtMs.toString(),
        iso,
      ]);
    }

    return rows.map((r) => r.map(_csvEscape).join(',')).join('\n');
  }
}
