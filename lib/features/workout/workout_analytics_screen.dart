import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/workout.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/cyber_progress.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';

class WorkoutAnalyticsScreen extends ConsumerWidget {
  /// When true, renders only the page body (no Scaffold/AppBar).
  /// Used by the Analytics hub switcher.
  final bool embed;

  const WorkoutAnalyticsScreen({super.key, this.embed = false});

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  DateTime _fromDayKey(int key) {
    final y = key ~/ 10000;
    final m = (key % 10000) ~/ 100;
    final d = key % 100;
    return DateTime(y, m, d);
  }

  DateTime _weekStart(DateTime d) {
    // Monday as start of week.
    final s = _dayStart(d);
    final delta = (s.weekday - DateTime.monday) % 7;
    return s.subtract(Duration(days: delta));
  }

  Widget _workoutFrequencyCard(List<WorkoutCompletion> history, {int weeks = 12}) {
    final now = _dayStart(DateTime.now());
    final endWeek = _weekStart(now);
    final startWeek = endWeek.subtract(Duration(days: 7 * (weeks - 1)));

    final uniqueByWeek = List<Set<int>>.generate(weeks, (_) => <int>{});
    for (final h in history) {
      if (h.dayKey <= 0) continue;
      final dt = _fromDayKey(h.dayKey);
      final w = _weekStart(dt);
      final idx = w.difference(startWeek).inDays ~/ 7;
      if (idx < 0 || idx >= weeks) continue;
      uniqueByWeek[idx].add(h.dayKey);
    }

    final counts = uniqueByWeek.map((s) => s.length).toList();
    final maxV = counts.isEmpty ? 1 : counts.reduce(max);
    final safeMax = max(1, maxV);

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Workout frequency (weekly)',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: safeMax.toDouble() + 1,
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 18,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        // Show fewer labels to keep it clean.
                        if (i % 3 != 0) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'W${i + 1}',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: [
                  for (int i = 0; i < weeks; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: counts[i].toDouble(),
                          width: 12,
                          color: AppTheme.primary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Counts unique workout days per week (last $weeks weeks).',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _intensityDistributionCard(List<WorkoutCompletion> history, {int days = 90}) {
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));
    final startKey = _dayKey(start);

    final buckets = List<int>.filled(5, 0); // 1..5
    for (final h in history) {
      if (h.dayKey < startKey) continue;
      final r = h.difficultyRating.clamp(1, 5);
      buckets[r - 1] += 1;
    }

    final maxV = buckets.isEmpty ? 1 : buckets.reduce(max);
    final safeMax = max(1, maxV);

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Intensity distribution',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 150,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: safeMax.toDouble() + 1,
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 18,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= 5) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            '${i + 1}',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: [
                  for (int i = 0; i < 5; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: buckets[i].toDouble(),
                          width: 18,
                          color: AppTheme.secondary,
                          borderRadius: BorderRadius.circular(6),
                        )
                      ],
                    )
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'How hard your completed workouts were (1–5) in the last $days days.',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _areaBreakdownCard(List<WorkoutCompletion> history, {int days = 90}) {
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));
    final startKey = _dayKey(start);

    final counts = <String, int>{};
    for (final h in history) {
      if (h.dayKey < startKey) continue;
      final area = h.area.trim().isEmpty ? 'unknown' : h.area.trim().toLowerCase();
      counts[area] = (counts[area] ?? 0) + 1;
    }

    final entries = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    if (entries.isEmpty) {
      return CyberCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Areas trained',
              style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'No area data yet.',
              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
            ),
          ],
        ),
      );
    }

    final top = entries.take(5).toList();
    final other = entries.skip(5).fold<int>(0, (s, e) => s + e.value);
    final data = <MapEntry<String, int>>[...top, if (other > 0) MapEntry('other', other)];

    final maxV = data.map((e) => e.value).reduce(max);
    final safeMax = max(1, maxV);

    String titleCase(String s) {
      if (s.isEmpty) return s;
      return s.split(RegExp(r'\s+')).map((w) {
        if (w.isEmpty) return '';
        return w[0].toUpperCase() + w.substring(1);
      }).join(' ');
    }

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Areas trained',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 170,
            child: BarChart(
              BarChartData(
                minY: 0,
                maxY: safeMax.toDouble() + 1,
                gridData: const FlGridData(show: false),
                titlesData: FlTitlesData(
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= data.length) return const SizedBox.shrink();
                        final label = titleCase(data[i].key);
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            label.length > 7 ? '${label.substring(0, 7)}…' : label,
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: [
                  for (int i = 0; i < data.length; i++)
                    BarChartGroupData(
                      x: i,
                      barRods: [
                        BarChartRodData(
                          toY: data[i].value.toDouble(),
                          width: 16,
                          color: AppTheme.primary.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(6),
                        )
                      ],
                    )
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Where your workouts are focused (last $days days).',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  ({int current, int best}) _computeStreak(Set<int> dayKeys) {
    if (dayKeys.isEmpty) return (current: 0, best: 0);

    final now = _dayStart(DateTime.now());
    var cur = 0;
    var cursor = now;
    while (dayKeys.contains(_dayKey(cursor))) {
      cur += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final sorted = dayKeys.toList()..sort();
    var best = 1;
    var run = 1;
    for (int i = 1; i < sorted.length; i++) {
      if (sorted[i] == sorted[i - 1] + 1) {
        run += 1;
        best = max(best, run);
      } else {
        run = 1;
      }
    }

    return (current: cur, best: best);
  }

  List<FlSpot> _caloriesSpots(List<WorkoutCompletion> history, {required int days}) {
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));

    final caloriesByDay = <int, double>{};
    for (final h in history) {
      final c = h.caloriesBurned;
      final safe = (!c.isFinite || c <= 0) ? 0.0 : c;
      caloriesByDay[h.dayKey] = (caloriesByDay[h.dayKey] ?? 0) + safe;
    }

    final spots = <FlSpot>[];
    for (int i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final key = _dayKey(d);
      final y = (caloriesByDay[key] ?? 0);
      spots.add(FlSpot(i.toDouble(), y));
    }

    return spots;
  }

  List<FlSpot> _difficultySpots(List<WorkoutCompletion> history, {required int days}) {
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));

    final sumByDay = <int, int>{};
    final countByDay = <int, int>{};
    for (final h in history) {
      sumByDay[h.dayKey] = (sumByDay[h.dayKey] ?? 0) + h.difficultyRating;
      countByDay[h.dayKey] = (countByDay[h.dayKey] ?? 0) + 1;
    }

    final spots = <FlSpot>[];
    for (int i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final key = _dayKey(d);
      final sum = sumByDay[key] ?? 0;
      final count = countByDay[key] ?? 0;
      final y = count == 0 ? 0.0 : (sum / count);
      spots.add(FlSpot(i.toDouble(), y));
    }

    return spots;
  }

  Map<int, int> _bestHourBuckets(List<WorkoutCompletion> history) {
    // Buckets: 0–3, 4–7, 8–11, 12–15, 16–19, 20–23
    final buckets = <int, int>{for (var i = 0; i < 6; i++) i: 0};

    for (final h in history) {
      final dt = DateTime.fromMillisecondsSinceEpoch(h.completedAtMs);
      final hour = dt.hour;
      int b;
      if (hour <= 3) {
        b = 0;
      } else if (hour <= 7) {
        b = 1;
      } else if (hour <= 11) {
        b = 2;
      } else if (hour <= 15) {
        b = 3;
      } else if (hour <= 19) {
        b = 4;
      } else {
        b = 5;
      }
      buckets[b] = (buckets[b] ?? 0) + 1;
    }

    return buckets;
  }

  String _bucketLabel(int bucket) {
    switch (bucket) {
      case 0:
        return '0-3';
      case 1:
        return '4-7';
      case 2:
        return '8-11';
      case 3:
        return '12-15';
      case 4:
        return '16-19';
      case 5:
        return '20-23';
      default:
        return '';
    }
  }

  ({double? slopeKgPerDay, int? daysSpan}) _weightSlope(List<WorkoutWeightEntry> entries) {
    if (entries.length < 2) return (slopeKgPerDay: null, daysSpan: null);
    final sorted = entries.toList()..sort((a, b) => a.atMs.compareTo(b.atMs));

    final first = sorted.first;
    final last = sorted.last;
    final days = max(1e-6, (last.atMs - first.atMs) / 86400000.0);
    final slope = (last.weightKg - first.weightKg) / days;
    return (slopeKgPerDay: slope, daysSpan: days.round());
  }

  int _uniqueWorkoutDaysInLastNDays(List<WorkoutCompletion> history, int n) {
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: n - 1));
    final startKey = _dayKey(start);
    return history.where((h) => h.dayKey >= startKey).map((h) => h.dayKey).toSet().length;
  }

  ({double maintenance, double target}) _calorieTargets({required double weightKg, required double? goalKg}) {
    // Very rough estimate: maintenance ≈ 30 kcal/kg/day.
    final maintenance = weightKg * 30.0;
    if (goalKg == null) return (maintenance: maintenance, target: maintenance);
    if ((goalKg - weightKg).abs() < 0.2) return (maintenance: maintenance, target: maintenance);
    final delta = goalKg < weightKg ? -300.0 : 300.0;
    return (maintenance: maintenance, target: (maintenance + delta).clamp(1200, 4500));
  }

  double? _goalProgressPercent({
    required double? startKg,
    required double? currentKg,
    required double? goalKg,
  }) {
    if (startKg == null || currentKg == null || goalKg == null) return null;
    if ((goalKg - startKg).abs() < 0.001) return null;

    if (goalKg < startKg) {
      final denom = (startKg - goalKg);
      final num = (startKg - currentKg);
      return (num / denom).clamp(0.0, 1.0) * 100.0;
    }

    final denom = (goalKg - startKg);
    final num = (currentKg - startKg);
    return (num / denom).clamp(0.0, 1.0) * 100.0;
  }

  String _intakeSuggestion({required double currentKg, required double? goalKg}) {
    if (goalKg == null) return 'Set a goal weight for intake suggestions.';
    if ((goalKg - currentKg).abs() < 0.2) return 'You are at your goal weight. Maintain with a steady intake.';
    if (goalKg < currentKg) {
      return 'Goal: reduce weight. Consider a small calorie deficit and prioritize protein + steps.';
    }
    return 'Goal: gain weight. Consider a small calorie surplus and prioritize strength training + protein.';
  }

  double _safeWeightKg(double? raw) {
    if (raw == null || !raw.isFinite || raw <= 0) return 70.0;
    // If someone enters a wildly wrong value, clamp instead of producing nonsense targets.
    return raw.clamp(30.0, 250.0);
  }

  double _burnoutScore(List<WorkoutCompletion> history) {
    // Heuristic: difficulty * frequency.
    final last14 = history.toList()..sort((a, b) => b.completedAtMs.compareTo(a.completedAtMs));
    final slice = last14.take(14).toList();
    if (slice.isEmpty) return 0;

    final avgDifficulty = slice.fold<double>(0, (s, e) => s + e.difficultyRating) / slice.length;
    final uniqueDays = slice.map((e) => e.dayKey).toSet().length;
    final freq = uniqueDays / 14.0; // 0..1

    final score = (avgDifficulty / 5.0) * (0.35 + 0.65 * freq) * 100;
    return score.clamp(0, 100);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userProvider);
    final workout = stats.workout;

    final history = workout.history.toList()..sort((a, b) => a.dayKey.compareTo(b.dayKey));
    final completedDays = history.map((h) => h.dayKey).toSet();
    final streak = _computeStreak(completedDays);

    final totalCalories = history.fold<double>(0, (s, e) {
      final c = e.caloriesBurned;
      return s + ((!c.isFinite || c <= 0) ? 0.0 : c);
    });
    final avgCalories = history.isEmpty ? 0.0 : (totalCalories / history.length);

    final avgDifficulty = history.isEmpty
      ? 0.0
      : (history.fold<int>(0, (s, e) => s + e.difficultyRating) / history.length);

    final days7 = _uniqueWorkoutDaysInLastNDays(history, 7);
    final days30 = _uniqueWorkoutDaysInLastNDays(history, 30);
    final consistency7 = (days7 / 7.0) * 100.0;
    final consistency30 = (days30 / 30.0) * 100.0;

    final currentLimit = workout.intensityByArea.isEmpty
      ? 3
      : workout.intensityByArea.values.map((v) => v.clamp(1, 5)).reduce(max);

    final caloriesSpots = _caloriesSpots(history, days: 30);
    final maxY = caloriesSpots.isEmpty ? 1.0 : caloriesSpots.map((s) => s.y).reduce(max);
    final safeMaxY = maxY <= 0 ? 1.0 : maxY;

    final difficultySpots = _difficultySpots(history, days: 30);

    final buckets = _bestHourBuckets(history);
    final maxBucket = buckets.values.isEmpty ? 1 : buckets.values.reduce(max);
    final safeMaxBucket = max(1, maxBucket);

    final weightLog = workout.weightLog;
    final startWeight = weightLog.isEmpty
      ? workout.profile.weightKg
      : (weightLog.toList()..sort((a, b) => a.atMs.compareTo(b.atMs))).first.weightKg;
    final latestWeight = weightLog.isEmpty
        ? workout.profile.weightKg
        : (weightLog.toList()..sort((a, b) => b.atMs.compareTo(a.atMs))).first.weightKg;

    final slope = _weightSlope(weightLog);
    String etaText = '--';
    if (latestWeight != null && workout.profile.goalWeightKg != null && slope.slopeKgPerDay != null) {
      final remaining = workout.profile.goalWeightKg! - latestWeight;
      final perDay = slope.slopeKgPerDay!;

      if (remaining.abs() < 0.2) {
        etaText = 'At goal';
      } else if (perDay.abs() < 0.005) {
        // Avoid nonsense ETAs when slope is near zero.
        etaText = 'Trend too flat';
      } else if (perDay.abs() > 0.5) {
        // If the log is jumpy (or inconsistent units), show something safer than a bogus ETA.
        etaText = 'Trend noisy';
      } else if (remaining.sign != perDay.sign) {
        // Moving away from the goal at the current trend.
        etaText = 'Trend away';
      } else {
        final days = (remaining / perDay).abs();
        if (!days.isFinite) {
          etaText = '--';
        } else if (days > 3650) {
          etaText = '>10y';
        } else {
          etaText = '${days.round()} days';
        }
      }
    }

    final burnout = _burnoutScore(history);

    final weightForCalories = _safeWeightKg(latestWeight ?? workout.profile.weightKg);
    final targets = _calorieTargets(weightKg: weightForCalories, goalKg: workout.profile.goalWeightKg);
    final goalProgress = _goalProgressPercent(
      startKg: startWeight,
      currentKg: latestWeight,
      goalKg: workout.profile.goalWeightKg,
    );

    final body = PageEntrance(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 96),
        child: PageContainer(
          padding: embed ? EdgeInsets.zero : const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _chip('Workouts', '${history.length}'),
                      _chip('Total kcal (est.)', totalCalories.toStringAsFixed(0)),
                      _chip('Avg kcal (est.)', avgCalories.toStringAsFixed(0)),
                      _chip('Avg difficulty', avgDifficulty == 0 ? '--' : avgDifficulty.toStringAsFixed(1)),
                      _chip('7d consistency', '${consistency7.toStringAsFixed(0)}%'),
                      _chip('30d consistency', '${consistency30.toStringAsFixed(0)}%'),
                      _chip('Streak', '${streak.current}d'),
                      _chip('Best streak', '${streak.best}d'),
                      _chip('Current limit', '$currentLimit/5'),
                      _chip('Burnout risk', '${burnout.toStringAsFixed(0)}/100'),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final frequency = _workoutFrequencyCard(history, weeks: 12);
                    final intensity = _intensityDistributionCard(history, days: 90);
                    final areas = _areaBreakdownCard(history, days: 90);

                    if (!wide) {
                      return Column(
                        children: [
                          frequency,
                          const SizedBox(height: 14),
                          intensity,
                          const SizedBox(height: 14),
                          areas,
                        ],
                      );
                    }

                    return Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: frequency),
                            const SizedBox(width: 14),
                            Expanded(child: intensity),
                          ],
                        ),
                        const SizedBox(height: 14),
                        areas,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Calories (last 30 days)', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 150,
                        child: LineChart(
                          LineChartData(
                            minY: 0,
                            maxY: safeMaxY + 10,
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: caloriesSpots,
                                isCurved: true,
                                color: AppTheme.primary,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: AppTheme.primary.withValues(alpha: 0.12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Y-axis = calories burned per day (estimated)',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                      if (goalProgress != null) ...[
                        const SizedBox(height: 10),
                        CyberProgress(
                          value: goalProgress,
                          height: 10,
                          backgroundColor: AppTheme.background,
                          progressColor: AppTheme.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Progress to goal: ${goalProgress.toStringAsFixed(0)}%',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'Estimated maintenance (rough): ${targets.maintenance.toStringAsFixed(0)} kcal/day',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Suggested target (rough): ${targets.target.toStringAsFixed(0)} kcal/day',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Burnout risk is a simple calculator based on recent workout frequency and difficulty.\n'
                        'If it stays high, consider a lighter day, longer warm-up, or extra sleep.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.9), fontSize: 12, height: 1.25),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Difficulty (last 30 days)', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 150,
                        child: LineChart(
                          LineChartData(
                            minY: 0,
                            maxY: 5.2,
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineBarsData: [
                              LineChartBarData(
                                spots: difficultySpots,
                                isCurved: true,
                                color: AppTheme.secondary,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(
                                  show: true,
                                  color: AppTheme.secondary.withValues(alpha: 0.12),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Daily average difficulty (1–5). 0 = rest day.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Best hours', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 150,
                        child: BarChart(
                          BarChartData(
                            minY: 0,
                            maxY: safeMaxBucket.toDouble() + 1,
                            gridData: const FlGridData(show: false),
                            titlesData: FlTitlesData(
                              show: true,
                              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                              bottomTitles: AxisTitles(
                                sideTitles: SideTitles(
                                  showTitles: true,
                                  reservedSize: 22,
                                  getTitlesWidget: (value, meta) {
                                    final i = value.toInt();
                                    return Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: Text(
                                        _bucketLabel(i),
                                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 10),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            borderData: FlBorderData(show: false),
                            barGroups: [
                              for (int i = 0; i < 6; i++)
                                BarChartGroupData(
                                  x: i,
                                  barRods: [
                                    BarChartRodData(
                                      toY: (buckets[i] ?? 0).toDouble(),
                                      width: 14,
                                      color: AppTheme.primary,
                                      borderRadius: BorderRadius.circular(6),
                                    )
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Counts your completions by time of day.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Goals', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 10),
                      Text(
                        'Current weight: ${latestWeight == null ? '--' : '${latestWeight.toStringAsFixed(1)} kg'}',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Goal weight: ${workout.profile.goalWeightKg == null ? '--' : '${workout.profile.goalWeightKg!.toStringAsFixed(1)} kg'}',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'ETA (est., based on weight trend): $etaText',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        latestWeight == null
                            ? 'Log your weight a couple of times to unlock trend/ETA.'
                            : _intakeSuggestion(currentKg: latestWeight, goalKg: workout.profile.goalWeightKg),
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    if (embed) return body;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/workout'),
        ),
        title: const Text('Workout analytics', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          IconButton(
            tooltip: 'Open in Analytics hub',
            onPressed: () => context.go('/stats?tab=workout'),
            icon: const Icon(LucideIcons.layoutGrid),
          ),
        ],
      ),
      body: body,
    );
  }

  static Widget _chip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12),
          children: [
            TextSpan(text: '$label: ', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95))),
            TextSpan(text: value, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
