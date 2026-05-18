import 'package:flutter/material.dart';

import '../../config/theme.dart';

class AnalyticsSnapshotCard extends StatelessWidget {
  final String title;
  final String rangeLabel;
  final DateTime generatedAt;

  final int focusMinutes;
  final int sessions;
  final int points;
  final int consistencyPct;

  final String bestLabel;
  final int bestMinutes;

  const AnalyticsSnapshotCard({
    super.key,
    required this.title,
    required this.rangeLabel,
    required this.generatedAt,
    required this.focusMinutes,
    required this.sessions,
    required this.points,
    required this.consistencyPct,
    required this.bestLabel,
    required this.bestMinutes,
  });

  String _two(int v) => v < 10 ? '0$v' : '$v';

  @override
  Widget build(BuildContext context) {
    final gen = '${generatedAt.year}-${_two(generatedAt.month)}-${_two(generatedAt.day)} ${_two(generatedAt.hour)}:${_two(generatedAt.minute)}';

    Widget metric({required String label, required String value, String? sub}) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppTheme.surface2.withValues(alpha: 0.55),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: AppTheme.textSecondary.withValues(alpha: 0.95),
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                value,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1.0,
                ),
              ),
              if (sub != null) ...[
                const SizedBox(height: 6),
                Text(
                  sub,
                  style: TextStyle(
                    color: AppTheme.textSecondary.withValues(alpha: 0.95),
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppTheme.background,
            AppTheme.surface2.withValues(alpha: 0.65),
          ],
        ),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: AppTheme.primary,
                    borderRadius: BorderRadius.circular(4),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.30),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    rangeLabel,
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 11),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Generated: $gen',
              style: TextStyle(
                color: AppTheme.textSecondary.withValues(alpha: 0.95),
                fontSize: 11,
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                metric(label: 'Focus', value: '${focusMinutes}m', sub: 'Best: ${bestMinutes}m ($bestLabel)'),
                const SizedBox(width: 12),
                metric(label: 'Sessions', value: '$sessions'),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                metric(label: 'Points', value: '$points'),
                const SizedBox(width: 12),
                metric(label: 'Consistency', value: '$consistencyPct%', sub: 'Buckets with focus'),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Disciplo • Focus analytics snapshot',
              style: TextStyle(
                color: AppTheme.textSecondary.withValues(alpha: 0.9),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
