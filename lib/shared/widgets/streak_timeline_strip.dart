import 'package:flutter/material.dart';

import '../../config/theme.dart';
import '../services/streak_timeline_service.dart';

class StreakTimelineStrip extends StatelessWidget {
  final Map<int, int> minutesByDay;
  final int days;
  final DateTime? now;

  const StreakTimelineStrip({
    super.key,
    required this.minutesByDay,
    this.days = 28,
    this.now,
  });

  Color _cellColor(int minutes) {
    final b = StreakTimelineService.intensityBucket(minutes);
    if (b == 0) return AppTheme.background;

    // Use a small stepped scale for a clean “calendar heatmap” look.
    final alpha = switch (b) {
      1 => 0.18,
      2 => 0.32,
      _ => 0.48,
    };
    return AppTheme.primary.withValues(alpha: alpha);
  }

  @override
  Widget build(BuildContext context) {
    final cells = StreakTimelineService.buildCells(minutesByDay, now: now, days: days);

    // Always render a full number of weeks so the grid is tidy.
    final weekCount = (cells.length / 7).ceil();
    final paddedCount = weekCount * 7;
    final padded = <StreakTimelineCell>[...cells];
    while (padded.length < paddedCount) {
      padded.insert(0, const StreakTimelineCell(dayKey: 0, minutes: 0));
    }

    String dayLabel(int key) {
      if (key <= 0) return '';
      final d = key % 100;
      return '$d';
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        // 7 columns + gaps (6 * gap)
        const gap = 6.0;
        final cell = ((w - (6 * gap)) / 7).clamp(14.0, 30.0);

        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: List.generate(padded.length, (i) {
            final c = padded[i];
            final key = c.dayKey;
            final minutes = c.minutes;

            final isBlank = key <= 0;
            final color = isBlank ? AppTheme.background : _cellColor(minutes);
            final border = isBlank
                ? AppTheme.borderColor.withValues(alpha: 0.18)
                : AppTheme.borderColor.withValues(alpha: 0.35);

            final label = isBlank ? '' : '${minutes}m';

            return Semantics(
              label: isBlank ? 'Empty day' : 'Day $key: $label',
              child: Container(
                width: cell,
                height: cell,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: border),
                ),
                child: Text(
                  dayLabel(key),
                  style: TextStyle(
                    color: isBlank
                        ? AppTheme.textSecondary.withValues(alpha: 0.25)
                        : AppTheme.textPrimary.withValues(alpha: minutes > 0 ? 0.95 : 0.55),
                    fontWeight: FontWeight.w800,
                    fontSize: 10,
                    height: 1,
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }
}
