import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// Shared styling helpers for analytics charts.
///
/// Keep charts consistent across screens (grid, axis text, borders, tooltips).
class AnalyticsChartStyle {
  static FlGridData grid() => FlGridData(show: true, drawVerticalLine: false);

  static FlBorderData border() => FlBorderData(
        show: true,
        border: Border.all(color: AppTheme.borderColor),
      );

  static TextStyle axisTextStyle() => AppTheme.captionStyle(fontSize: 10, height: 1.2);

  static AxisTitles noAxisTitles() => const AxisTitles(sideTitles: SideTitles(showTitles: false));

  static BarTouchData barTouch({required String Function(BarChartGroupData group, int rodIndex) labelForGroup}) {
    return BarTouchData(
      enabled: true,
      touchTooltipData: BarTouchTooltipData(
        tooltipRoundedRadius: 10,
        tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        getTooltipColor: (_) => AppTheme.surface2,
        getTooltipItem: (group, groupIndex, rod, rodIndex) {
          return BarTooltipItem(
            labelForGroup(group, rodIndex),
            AppTheme.captionStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, height: 1.2),
          );
        },
      ),
    );
  }

  static LineTouchData lineTouch({required String Function(LineBarSpot spot) labelForSpot}) {
    return LineTouchData(
      enabled: true,
      touchTooltipData: LineTouchTooltipData(
        tooltipRoundedRadius: 10,
        tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        getTooltipColor: (_) => AppTheme.surface2,
        getTooltipItems: (spots) {
          return spots
              .map(
                (s) => LineTooltipItem(
                  labelForSpot(s),
                  AppTheme.captionStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, height: 1.2),
                ),
              )
              .toList(growable: false);
        },
      ),
    );
  }
}
