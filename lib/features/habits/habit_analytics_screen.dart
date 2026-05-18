import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'dart:math';

import '../../config/theme.dart';
import '../../shared/models/habit.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/premium_empty_state.dart';

class HabitAnalyticsScreen extends ConsumerWidget {
  /// When true, renders only the page body (no Scaffold/AppBar).
  /// Used by the Analytics hub switcher.
  final bool embed;

  const HabitAnalyticsScreen({super.key, this.embed = false});

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  int _currentStreak(Habit h) {
    final set = h.completedDays.toSet();
    var streak = 0;
    var d = _dayStart(DateTime.now());
    while (set.contains(_dayKey(d))) {
      streak++;
      d = d.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int _bestStreak(Habit h) {
    final days = List<int>.from(h.completedDays)..sort();
    if (days.isEmpty) return 0;

    int best = 1;
    int cur = 1;

    DateTime fromKey(int key) {
      final y = key ~/ 10000;
      final m = (key % 10000) ~/ 100;
      final d = key % 100;
      return DateTime(y, m, d);
    }

    for (var i = 1; i < days.length; i++) {
      final prev = fromKey(days[i - 1]);
      final now = fromKey(days[i]);
      final diff = _dayStart(now).difference(_dayStart(prev)).inDays;
      if (diff == 1) {
        cur++;
        if (cur > best) best = cur;
      } else if (diff == 0) {
        // duplicate day key (shouldn't happen, but be resilient)
        continue;
      } else {
        cur = 1;
      }
    }

    return best;
  }

  int _completedLastNDays(Habit h, int n) {
    final set = h.completedDays.toSet();
    var count = 0;
    var d = _dayStart(DateTime.now());
    for (var i = 0; i < n; i++) {
      if (set.contains(_dayKey(d))) count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }

  /// 6 buckets: 0-3, 4-7, 8-11, 12-15, 16-19, 20-23
  int _hourBucket(int hour) {
    if (hour < 0) return 0;
    if (hour <= 3) return 0;
    if (hour <= 7) return 1;
    if (hour <= 11) return 2;
    if (hour <= 15) return 3;
    if (hour <= 19) return 4;
    return 5;
  }

  List<int> _hourBucketsForHabit(Habit h) {
    final buckets = List<int>.filled(6, 0);
    for (final c in h.completions) {
      if (c.completedAtMs <= 0) continue;
      final hour = DateTime.fromMillisecondsSinceEpoch(c.completedAtMs).hour;
      buckets[_hourBucket(hour)]++;
    }
    return buckets;
  }

  String _bucketLabel(int i) {
    switch (i) {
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

  int _bestBucketIndex(List<int> buckets) {
    var bestI = 0;
    var bestV = -1;
    for (var i = 0; i < buckets.length; i++) {
      final v = buckets[i];
      if (v > bestV) {
        bestV = v;
        bestI = i;
      }
    }
    return bestI;
  }

  Widget _overallTrendCard(List<Habit> habits) {
    final now = _dayStart(DateTime.now());

    int countForDayKey(int key) {
      var total = 0;
      for (final h in habits) {
        if (h.isCompletedForDayKey(key)) total++;
      }
      return total;
    }

    final spots = <FlSpot>[];
    for (var i = 13; i >= 0; i--) {
      final d = now.subtract(Duration(days: i));
      final key = _dayKey(d);
      final y = countForDayKey(key).toDouble();
      spots.add(FlSpot((13 - i).toDouble(), y));
    }

    final maxY = spots.isEmpty ? 1.0 : spots.map((s) => s.y).reduce((a, b) => a > b ? a : b);
    final safeMaxY = maxY <= 0 ? 1.0 : maxY;

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Last 14 days trend',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 140,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: safeMaxY + 1,
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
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
          const SizedBox(height: 8),
          Text(
            'Y-axis = number of habits completed per day',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _overallCompletionRateCard(List<Habit> habits, {int days = 30}) {
    final active = habits.where((h) => !h.archived).toList();
    final denom = max(1, active.length);
    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));

    int countForDayKey(int key) {
      var total = 0;
      for (final h in active) {
        if (h.isCompletedForDayKey(key)) total++;
      }
      return total;
    }

    final spots = <FlSpot>[];
    for (int i = 0; i < days; i++) {
      final d = start.add(Duration(days: i));
      final key = _dayKey(d);
      final pct = (countForDayKey(key) / denom) * 100.0;
      spots.add(FlSpot(i.toDouble(), pct));
    }

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Completion rate (last 30 days)',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 140,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (days - 1).toDouble(),
                minY: 0,
                maxY: 100,
                gridData: const FlGridData(show: false),
                titlesData: const FlTitlesData(show: false),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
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
          const SizedBox(height: 8),
          Text(
            'Y-axis = % of active habits completed each day.',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _overallTimeOfDayCard(List<Habit> habits) {
    final active = habits.where((h) => !h.archived).toList();
    final buckets = List<int>.filled(6, 0);
    for (final h in active) {
      for (final c in h.completions) {
        if (c.completedAtMs <= 0) continue;
        final hour = DateTime.fromMillisecondsSinceEpoch(c.completedAtMs).hour;
        buckets[_hourBucket(hour)]++;
      }
    }

    final bestBucket = _bestBucketIndex(buckets);
    final bestLabel = _bucketLabel(bestBucket);

    final maxBucket = buckets.isEmpty ? 1 : buckets.reduce(max);
    final safeMax = max(1, maxBucket);

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Completions by time of day',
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
                      reservedSize: 22,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 0 || i >= 6) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            _bucketLabel(i),
                            style: TextStyle(
                              color: AppTheme.textSecondary.withValues(alpha: 0.95),
                              fontSize: 10,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(6, (i) {
                  final v = buckets[i].toDouble();
                  final isBest = i == bestBucket;
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: v,
                        width: 14,
                        borderRadius: BorderRadius.circular(6),
                        color: isBest ? AppTheme.primary : AppTheme.primary.withValues(alpha: 0.35),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Most common completion window: $bestLabel',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _topHabitsCard(List<Habit> habits, {int days = 30}) {
    final active = habits.where((h) => !h.archived).toList();
    if (active.isEmpty) return const SizedBox.shrink();

    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: days - 1));
    final startKey = _dayKey(start);

    final counts = <Habit, int>{};
    for (final h in active) {
      final c = h.completedDays.where((k) => k >= startKey).length;
      if (c > 0) counts[h] = c;
    }

    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (sorted.isEmpty) {
      return CyberCard(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Top habits (30d)',
              style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'No completions in the last 30 days yet.',
              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
            ),
          ],
        ),
      );
    }

    final top = sorted.take(5).toList();
    final maxV = top.map((e) => e.value).reduce(max);

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Top habits (30d)',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          ...top.map((e) {
            final pct = maxV <= 0 ? 0.0 : (e.value / maxV).clamp(0.0, 1.0);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.key.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        '${e.value}',
                        style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: pct,
                      minHeight: 8,
                      backgroundColor: AppTheme.background,
                      valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primary),
                    ),
                  ),
                ],
              ),
            );
          }),
          Text(
            'Counts completions in the last 30 days.',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userProvider);

    final habits = List<Habit>.from(stats.habits);
    habits.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final activeCount = habits.where((h) => !h.archived).length;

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
                child: Row(
                  children: [
                    const Icon(LucideIcons.activity, color: AppTheme.primary, size: 18),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Habits: $activeCount active • ${habits.length - activeCount} archived',
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (habits.isNotEmpty) ...[
                _overallTrendCard(habits.where((h) => !h.archived).toList()),
                const SizedBox(height: 14),
                _overallCompletionRateCard(habits, days: 30),
                const SizedBox(height: 14),
                LayoutBuilder(
                  builder: (context, constraints) {
                    final wide = constraints.maxWidth >= 900;
                    final tod = _overallTimeOfDayCard(habits);
                    final top = _topHabitsCard(habits, days: 30);
                    if (!wide) {
                      return Column(
                        children: [
                          tod,
                          const SizedBox(height: 14),
                          top,
                        ],
                      );
                    }

                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: tod),
                        const SizedBox(width: 14),
                        Expanded(child: top),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
              ],
              if (habits.isEmpty)
                Center(
                  child: PremiumEmptyState(
                    icon: const Icon(LucideIcons.barChart3),
                    title: 'No data yet',
                    message:
                        'Create a habit and come back after a few checkmarks. Science says it only takes… well… more than one day.',
                    actions: [
                      ElevatedButton.icon(
                        onPressed: () => context.go('/habits'),
                        icon: const Icon(LucideIcons.plusCircle, size: 18),
                        label: const Text('Add a habit'),
                      ),
                    ],
                  ),
                )
              else
                ...habits.map((h) {
                  final current = _currentStreak(h);
                  final best = _bestStreak(h);
                  final last7 = _completedLastNDays(h, 7);
                  final last30 = _completedLastNDays(h, 30);

                  final buckets = _hourBucketsForHabit(h);
                  final bestBucket = _bestBucketIndex(buckets);
                  final bestBucketLabel = _bucketLabel(bestBucket);

                  final total = h.completedDays.length;
                  final created = DateTime.fromMillisecondsSinceEpoch(h.createdAtMs);
                  final daysSince = _dayStart(DateTime.now()).difference(_dayStart(created)).inDays + 1;
                  final completionRate = daysSince <= 0 ? 0.0 : (total / daysSince).clamp(0.0, 1.0);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: CyberCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  h.title,
                                  style: TextStyle(
                                    color: h.archived ? AppTheme.textSecondary : AppTheme.textPrimary,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (h.archived)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.textSecondary.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
                                  ),
                                  child: const Text('Archived', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              _MetricChip(label: 'Current streak', value: '$current'),
                              _MetricChip(label: 'Best streak', value: '$best'),
                              _MetricChip(label: 'Last 7 days', value: '$last7/7'),
                              _MetricChip(label: 'Last 30 days', value: '$last30/30'),
                              _MetricChip(label: 'Total', value: '$total'),
                              _MetricChip(label: 'Rate', value: '${(completionRate * 100).round()}%'),
                              _MetricChip(label: 'Best hours', value: bestBucketLabel),
                            ],
                          ),
                          const SizedBox(height: 12),
                          SizedBox(
                            height: 110,
                            child: BarChart(
                              BarChartData(
                                gridData: const FlGridData(show: false),
                                titlesData: FlTitlesData(
                                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                                  bottomTitles: AxisTitles(
                                    sideTitles: SideTitles(
                                      showTitles: true,
                                      getTitlesWidget: (value, meta) {
                                        final i = value.toInt();
                                        if (i < 0 || i >= 6) return const SizedBox.shrink();
                                        return Padding(
                                          padding: const EdgeInsets.only(top: 6),
                                          child: Text(
                                            _bucketLabel(i),
                                            style: TextStyle(
                                              color: AppTheme.textSecondary.withValues(alpha: 0.95),
                                              fontSize: 10,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                                borderData: FlBorderData(show: false),
                                barGroups: List.generate(6, (i) {
                                  final v = buckets[i].toDouble();
                                  final isBest = i == bestBucket;
                                  return BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: v,
                                        width: 14,
                                        borderRadius: BorderRadius.circular(6),
                                        color: isBest ? AppTheme.primary : AppTheme.primary.withValues(alpha: 0.35),
                                      ),
                                    ],
                                  );
                                }),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Most common completion window: $bestBucketLabel',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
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
          onPressed: () => context.go('/habits'),
        ),
        title: const Text('Habit analytics', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          IconButton(
            tooltip: 'Open in Analytics hub',
            onPressed: () => context.go('/stats?tab=habits'),
            icon: const Icon(LucideIcons.layoutGrid),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _MetricChip extends StatelessWidget {
  final String label;
  final String value;

  const _MetricChip({
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.cardBg.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 11)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}
