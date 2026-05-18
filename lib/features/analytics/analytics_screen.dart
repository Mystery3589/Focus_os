import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'dart:math';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/models/quest.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/services/progress_report_service.dart';
import '../../shared/services/focus_insights_service.dart';
import '../../shared/services/mission_rollup_service.dart';
import '../../shared/services/missions_custom_ratio_service.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/analytics_chart_style.dart';
import '../../shared/widgets/panel_card.dart';
import '../../shared/widgets/cyber_progress.dart';
import '../../shared/widgets/kpi_tile.dart';
import '../../shared/widgets/stat_chip.dart';
import '../../shared/widgets/insight_list_card.dart';
import '../../shared/widgets/screen_header.dart';
import '../../shared/widgets/premium_chip.dart';
import '../../shared/widgets/analytics_snapshot_card.dart';
import '../../shared/services/analytics_snapshot_export_service.dart';
import '../../shared/widgets/streak_timeline_strip.dart';
import '../../shared/models/focus_session.dart';
import '../../shared/models/wellbeing_state.dart';
import '../../shared/models/habit.dart';
import '../../shared/models/principle.dart';
import '../../shared/models/principle_event.dart';
import '../../shared/models/workout.dart';
import '../../shared/services/doctrine_service.dart';

enum AnalyticsRange {
  d7,
  d30,
  d90,
  ytd,
  all,
}

class AnalyticsScreen extends ConsumerStatefulWidget {
  /// When true, renders only the page body (no Scaffold/AppBar).
  /// Used by the Analytics hub switcher.
  final bool embed;

  const AnalyticsScreen({super.key, this.embed = false});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  ReportPeriod _period = ReportPeriod.week;
  AnalyticsRange _range = AnalyticsRange.d30;
  bool _showRollingAverage = false;

  // --- Simple memoization to avoid recomputing chart aggregations on every build.
  List<dynamic>? _cachedHistoryRef;
  List<dynamic>? _cachedEventsRef;
  AnalyticsRange? _cachedRange;
  _RangeReport? _cachedRangeReport;

  String _bucketLabelShort(ReportBucket b, ReportPeriod p) {
    const months = <String>[
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];

    switch (p) {
      case ReportPeriod.day:
        return '${b.start.month}/${b.start.day}';
      case ReportPeriod.week:
        return 'Wk ${b.start.month}/${b.start.day}';
      case ReportPeriod.month:
        return '${months[b.start.month - 1]} ${b.start.year}';
      case ReportPeriod.year:
        return '${b.start.year}';
    }
  }

  Widget _buildRangeKpis(_RangeReport rr) {
    final rangeFocusMs = rr.buckets.fold<int>(0, (sum, b) => sum + b.focusMs);
    final rangeSessions = rr.buckets.fold<int>(0, (sum, b) => sum + b.sessions);
    final rangeXp = rr.buckets.fold<int>(0, (sum, b) => sum + b.earnedXp);
    final rangeBonusXp = rr.buckets.fold<int>(0, (sum, b) => sum + b.bonusXp);

    final avgSessionMinutes = rangeSessions <= 0
        ? 0
        : ((rangeFocusMs / 60000) / rangeSessions).round();

    final activeBuckets = rr.buckets.where((b) => b.focusMs > 0).length;
    final consistencyPct = rr.buckets.isEmpty
        ? 0
        : ((activeBuckets / rr.buckets.length) * 100).round().clamp(0, 100);

    ReportBucket? best;
    for (final b in rr.buckets) {
      if (best == null || b.focusMs > best.focusMs) best = b;
    }
    final bestLabel = best == null ? '--' : _bucketLabelShort(best, rr.period);
    final bestMinutes = best == null ? 0 : _minutesFromMs(best.focusMs);

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
        final w = constraints.maxWidth;
        final columns = w >= 1000
            ? 4
            : w >= 700
                ? 3
                : w >= 460
                    ? 2
                    : 1;

        final tiles = <Widget>[
          KpiTile(
            label: 'Focus time',
            value: '${_minutesFromMs(rangeFocusMs)}m',
            subtitle: '${_rangeLabel(rr.range)} • Best: ${bestMinutes}m ($bestLabel)',
            icon: LucideIcons.timer,
            help: 'Total focused minutes in the selected window. The “Best” bucket is your single strongest day/week/month.',
          ),
          KpiTile(
            label: 'Sessions',
            value: '$rangeSessions',
            subtitle: 'Active: $activeBuckets/${rr.buckets.length}',
            icon: LucideIcons.activity,
            help: 'How many sessions you completed. “Active” counts how many buckets had any focus at all (a consistency signal).',
          ),
          KpiTile(
            label: 'Avg session',
            value: '${avgSessionMinutes}m',
            subtitle: 'Within ${_rangeLabel(rr.range)}',
            icon: LucideIcons.gauge,
            help: 'Average minutes per session across the selected window. If this is low but sessions are high, you’re doing lots of short bursts.',
          ),
          KpiTile(
            label: 'Points',
            value: '$rangeXp',
            subtitle: rangeBonusXp > 0 ? 'Bonus: $rangeBonusXp' : 'Within ${_rangeLabel(rr.range)}',
            icon: LucideIcons.sparkles,
            help: 'Total XP earned in the selected window (including any bonus XP). This usually tracks both time and session completion rate.',
          ),
          KpiTile(
            label: 'Consistency',
            value: '$consistencyPct%',
            subtitle: 'Buckets with focus',
            icon: LucideIcons.calendarCheck,
            help: 'Percent of buckets (days/weeks/months) where you did any focus. Higher is more routine-driven than streaky.',
          ),
        ];

        return GridView.count(
          crossAxisCount: columns,
          mainAxisSpacing: compact ? 8 : 12,
          crossAxisSpacing: compact ? 8 : 12,
          childAspectRatio: columns >= 3 ? (compact ? 1.95 : 1.85) : (compact ? 2.35 : 2.2),
          physics: const NeverScrollableScrollPhysics(),
          shrinkWrap: true,
          children: tiles,
        );
      },
    );
  }

  Widget _buildCoachCards(FocusInsights coach) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;

        final highlights = InsightListCard(
          title: 'Highlights',
          subtitle: 'Based on the last 28 days',
          items: coach.highlights,
          emptyText: 'Do a few sessions and we’ll start calling out wins.',
          icon: LucideIcons.sparkles,
          accentColor: AppTheme.primary,
        );

        final recs = InsightListCard(
          title: 'Recommendations',
          subtitle: 'Small adjustments, big compounding',
          items: coach.recommendations,
          emptyText: 'You’re in a good spot — keep the routine stable.',
          icon: LucideIcons.compass,
          accentColor: AppTheme.secondary,
        );

        if (!wide) {
          return Column(
            children: [
              highlights,
              const SizedBox(height: 16),
              recs,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: highlights),
            const SizedBox(width: 16),
            Expanded(child: recs),
          ],
        );
      },
    );
  }

  String _rangeLabel(AnalyticsRange r) {
    switch (r) {
      case AnalyticsRange.d7:
        return '7D';
      case AnalyticsRange.d30:
        return '30D';
      case AnalyticsRange.d90:
        return '90D';
      case AnalyticsRange.ytd:
        return 'YTD';
      case AnalyticsRange.all:
        return 'ALL';
    }
  }

  /// Aggregates history + events into a small number of buckets for charting.
  ///
  /// Bucket count is capped to keep charts readable and fast.
  _RangeReport _buildRangeReport({
    required List<dynamic> history,
    required List<dynamic> events,
    required AnalyticsRange range,
    DateTime? now,
  }) {
    final anchor = now ?? DateTime.now();

    ReportPeriod period;
    int count;

    switch (range) {
      case AnalyticsRange.d7:
        period = ReportPeriod.day;
        count = 7;
        break;
      case AnalyticsRange.d30:
        period = ReportPeriod.day;
        count = 30;
        break;
      case AnalyticsRange.d90:
        period = ReportPeriod.week;
        count = 13;
        break;
      case AnalyticsRange.ytd:
        period = ReportPeriod.month;
        count = anchor.month; // Jan..current
        break;
      case AnalyticsRange.all:
        period = ReportPeriod.month;
        count = 24;
        break;
    }

    DateTime bucketStart(DateTime d) {
      switch (period) {
        case ReportPeriod.day:
          return DateTime(d.year, d.month, d.day);
        case ReportPeriod.week:
          final day = DateTime(d.year, d.month, d.day);
          return day.subtract(Duration(days: day.weekday - DateTime.monday));
        case ReportPeriod.month:
          return DateTime(d.year, d.month, 1);
        case ReportPeriod.year:
          return DateTime(d.year, 1, 1);
      }
    }

    DateTime addStep(DateTime d, int steps) {
      switch (period) {
        case ReportPeriod.day:
          return d.add(Duration(days: steps));
        case ReportPeriod.week:
          return d.add(Duration(days: 7 * steps));
        case ReportPeriod.month:
          final total = (d.year * 12 + (d.month - 1)) + steps;
          final y = total ~/ 12;
          final m = (total % 12) + 1;
          return DateTime(y, m, 1);
        case ReportPeriod.year:
          return DateTime(d.year + steps, 1, 1);
      }
    }

    // Determine the first bucket.
    DateTime base;
    if (range == AnalyticsRange.ytd) {
      base = DateTime(anchor.year, 1, 1);
    } else if (range == AnalyticsRange.all) {
      // Show the last 24 months, or from first log if newer.
      DateTime? earliest;
      for (final log in history) {
        final t = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
        if (earliest == null || t.isBefore(earliest)) earliest = t;
      }
      final last24 = addStep(DateTime(anchor.year, anchor.month, 1), -(count - 1));
      base = bucketStart(earliest ?? anchor);
      if (base.isBefore(last24)) base = last24;
    } else {
      base = bucketStart(anchor);
      base = addStep(base, -(count - 1));
    }

    final buckets = <ReportBucket>[];
    final indexByKey = <int, int>{};

    int keyForBucketStart(DateTime s) {
      return switch (period) {
        ReportPeriod.day => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.week => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.month => s.year * 100 + s.month,
        ReportPeriod.year => s.year,
      };
    }

    int keyForTime(DateTime t) {
      switch (period) {
        case ReportPeriod.day:
          final s = DateTime(t.year, t.month, t.day);
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.week:
          final day = DateTime(t.year, t.month, t.day);
          final s = day.subtract(Duration(days: day.weekday - DateTime.monday));
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.month:
          return t.year * 100 + t.month;
        case ReportPeriod.year:
          return t.year;
      }
    }

    for (int i = 0; i < count; i++) {
      final s = addStep(base, i);
      final e = addStep(base, i + 1);
      final b = ReportBucket(start: s, endExclusive: e);
      buckets.add(b);
      indexByKey[keyForBucketStart(s)] = i;
    }

    final cutoff = buckets.isEmpty ? bucketStart(anchor) : buckets.first.start;

    // Aggregate sessions by endedAt.
    for (final log in history) {
      final t = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      if (t.isBefore(cutoff)) continue;
      final idx = indexByKey[keyForTime(t)];
      if (idx == null) continue;
      final b = buckets[idx];
      b.focusMs += (log.totalMs as num).toInt();
      b.sessions += 1;
      b.earnedXp += (log.earnedExp as num).toInt();
    }

    // Aggregate events by atMs.
    for (final e in events) {
      final t = DateTime.fromMillisecondsSinceEpoch(e.atMs);
      if (t.isBefore(cutoff)) continue;
      final idx = indexByKey[keyForTime(t)];
      if (idx == null) continue;
      final b = buckets[idx];

      switch (e.type) {
        case 'focus_pause':
          b.pauses += 1;
          break;
        case 'mission_abandon':
          b.abandons += 1;
          break;
        case 'break_offer':
          b.breakOffers += 1;
          break;
        case 'break_issued':
          b.breakIssued += 1;
          break;
        case 'break_taken':
          b.breakTaken += 1;
          break;
        case 'break_skipped':
          b.breakSkipped += 1;
          break;
        case 'bonus_xp':
          b.bonusXp += ((e.value ?? 0) as num).toInt();
          break;
      }
    }

    // Session length distribution (minutes) within window.
    final bins = List<int>.filled(_sessionLengthBinLabels.length, 0);
    for (final log in history) {
      final t = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      if (t.isBefore(cutoff)) continue;
      final minutes = max(0, ((log.totalMs as num).toDouble() / 60000).floor());
      final idx = _sessionLengthBinIndex(minutes);
      bins[idx] += 1;
    }

    return _RangeReport(
      range: range,
      period: period,
      buckets: buckets,
      sessionLengthBins: bins,
    );
  }

  Widget _buildRangeChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final r in AnalyticsRange.values)
          PremiumChoiceChip(
            selected: _range == r,
            label: _rangeLabel(r),
            selectedSide: BorderSide(color: AppTheme.primary.withValues(alpha: 0.35)),
            unselectedSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.85)),
            onSelected: (v) {
              if (!v || r == _range) return;
              setState(() => _range = r);
            },
          ),
      ],
    );
  }

  _RangeReport _getRangeReport({
    required List<dynamic> history,
    required List<dynamic> events,
    required AnalyticsRange range,
  }) {
    final canReuse =
        identical(history, _cachedHistoryRef) && identical(events, _cachedEventsRef) && range == _cachedRange;

    if (canReuse && _cachedRangeReport != null) {
      return _cachedRangeReport!;
    }

    final rr = _buildRangeReport(history: history, events: events, range: range);
    _cachedHistoryRef = history;
    _cachedEventsRef = events;
    _cachedRange = range;
    _cachedRangeReport = rr;
    return rr;
  }

  Future<void> _copyToClipboard(BuildContext context, String text, {required String toastLabel}) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    AppToast.show(
      context,
      message: toastLabel,
      icon: LucideIcons.check,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _showSnapshotDialog(BuildContext context, _RangeReport rr) async {
    final repaintKey = GlobalKey();

    final focusMinutes = rr.buckets.fold<int>(0, (s, b) => s + b.focusMinutes);
    final sessions = rr.buckets.fold<int>(0, (s, b) => s + b.sessions);
    final points = rr.buckets.fold<int>(0, (s, b) => s + b.earnedXp);

    final activeBuckets = rr.buckets.where((b) => b.focusMs > 0).length;
    final consistencyPct = rr.buckets.isEmpty
        ? 0
        : ((activeBuckets / rr.buckets.length) * 100).round().clamp(0, 100);

    ReportBucket? best;
    for (final b in rr.buckets) {
      if (best == null || b.focusMs > best.focusMs) best = b;
    }
    final bestLabel = best == null ? '--' : _bucketLabelShort(best, rr.period);
    final bestMinutes = best == null ? 0 : _minutesFromMs(best.focusMs);

    final generatedAt = DateTime.now();
    final suggestedName = AnalyticsSnapshotExportService.defaultFileName(now: generatedAt);

    await showDialog<void>(
      context: context,
      builder: (context) {
        bool saving = false;

        return StatefulBuilder(
          builder: (context, setState) {
            Future<void> save() async {
              if (saving) return;
              setState(() => saving = true);

              // Give the RepaintBoundary a frame to paint at final size.
              await WidgetsBinding.instance.endOfFrame;

              final path = await AnalyticsSnapshotExportService.saveSnapshotPng(
                repaintKey,
                suggestedFileName: suggestedName,
                pixelRatio: 3.0,
              );

              if (!context.mounted) return;

              if (path == null) {
                AppToast.show(
                  context,
                  message: kIsWeb
                      ? 'Snapshot export isn\'t supported on web yet.'
                      : 'Snapshot export cancelled.',
                  icon: LucideIcons.info,
                  duration: const Duration(seconds: 2),
                );
                setState(() => saving = false);
                return;
              }

              Navigator.of(context).pop();
              AppToast.show(
                context,
                message: 'Snapshot saved',
                icon: LucideIcons.check,
                duration: const Duration(seconds: 2),
              );
            }

            final dialogWidth = MediaQuery.of(context).size.width.clamp(320.0, 820.0);

            return AlertDialog(
              backgroundColor: AppTheme.surface2,
              titlePadding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
              contentPadding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
              actionsPadding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
              title: Row(
                children: [
                  const Icon(LucideIcons.image, color: AppTheme.primary, size: 18),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Shareable snapshot',
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
                    ),
                  ),
                  Text(
                    rr.range == AnalyticsRange.all ? 'ALL' : _rangeLabel(rr.range),
                    style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                ],
              ),
              content: SizedBox(
                width: dialogWidth,
                child: SingleChildScrollView(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.35)),
                    ),
                    child: RepaintBoundary(
                      key: repaintKey,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 720),
                        child: AnalyticsSnapshotCard(
                          title: 'Analytics',
                          rangeLabel: _rangeLabel(rr.range),
                          generatedAt: generatedAt,
                          focusMinutes: focusMinutes,
                          sessions: sessions,
                          points: points,
                          consistencyPct: consistencyPct,
                          bestLabel: bestLabel,
                          bestMinutes: bestMinutes,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: saving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Close'),
                ),
                FilledButton.icon(
                  onPressed: saving ? null : save,
                  icon: saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(LucideIcons.download, size: 18),
                  label: Text(saving ? 'Saving…' : 'Save PNG'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _buildSummaryText({
    required _RangeReport rr,
    required ProgressReport progress,
  }) {
    final focusMinutes = rr.buckets.fold<int>(0, (s, b) => s + b.focusMinutes);
    final sessions = rr.buckets.fold<int>(0, (s, b) => s + b.sessions);
    final xp = rr.buckets.fold<int>(0, (s, b) => s + b.earnedXp);

    final best = rr.buckets.isEmpty
        ? null
        : (rr.buckets.toList()..sort((a, b) => b.focusMs.compareTo(a.focusMs))).first;
    final bestLabel = best == null ? '--' : _bucketLabelShort(best, rr.period);
    final bestMinutes = best == null ? 0 : _minutesFromMs(best.focusMs);

    final cur = progress.current;
    final prev = progress.previous;
    final deltaFocus = cur.focusMinutes - prev.focusMinutes;
    final deltaSessions = cur.sessions - prev.sessions;
    final deltaXp = cur.earnedXp - prev.earnedXp;

    String signed(int v) => v == 0 ? '0' : (v > 0 ? '+$v' : '$v');

    return [
      'Analytics summary (${_rangeLabel(rr.range)}):',
      '- Focus: ${focusMinutes}m',
      '- Sessions: $sessions',
      '- XP: $xp',
      '- Best bucket: ${bestMinutes}m ($bestLabel)',
      '',
      'This ${_periodNoun(_period)} vs previous:',
      '- Focus (min): ${cur.focusMinutes} (${signed(deltaFocus)})',
      '- Sessions: ${cur.sessions} (${signed(deltaSessions)})',
      '- Points: ${cur.earnedXp} (${signed(deltaXp)})',
    ].join('\n');
  }

  String _buildRangeReportCsv(_RangeReport rr) {
    final buf = StringBuffer();
    buf.writeln('bucket_start,bucket_end,focus_minutes,sessions,earned_xp,bonus_xp,pauses,abandons,break_offers,break_issued,break_taken,break_skipped');
    for (final b in rr.buckets) {
      final start = b.start.toIso8601String();
      final end = b.endExclusive.toIso8601String();
      buf.writeln([
        start,
        end,
        b.focusMinutes,
        b.sessions,
        b.earnedXp,
        b.bonusXp,
        b.pauses,
        b.abandons,
        b.breakOffers,
        b.breakIssued,
        b.breakTaken,
        b.breakSkipped,
      ].join(','));
    }
    return buf.toString();
  }

  static const List<String> _sessionLengthBinLabels = <String>[
    '0–14m',
    '15–29m',
    '30–44m',
    '45–59m',
    '60m+',
  ];

  static int _sessionLengthBinIndex(int minutes) {
    if (minutes < 15) return 0;
    if (minutes < 30) return 1;
    if (minutes < 45) return 2;
    if (minutes < 60) return 3;
    return 4;
  }

  Widget _buildDisciplineBar(_RangeReport rr) {
    final buckets = rr.buckets;
    if (buckets.isEmpty) return const SizedBox.shrink();

    final values = buckets.map((b) => b.focusMinutes).toList();
    final maxY = values.isEmpty ? 0 : values.reduce(max);

    int interval;
    if (values.length <= 8) {
      interval = 1;
    } else if (values.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(DateTime d) {
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    final title = rr.period == ReportPeriod.month
        ? 'Discipline (minutes / month)'
        : rr.period == ReportPeriod.week
            ? 'Weekly discipline (minutes)'
            : 'Discipline (minutes / day)';

    final total = buckets.fold<int>(0, (s, b) => s + b.focusMinutes);
    final best = buckets.isEmpty
        ? null
        : (buckets.toList()..sort((a, b) => b.focusMinutes.compareTo(a.focusMinutes))).first;
    final summary = best == null
        ? 'No focus minutes in this window.'
        : 'Total $total minutes. Peak ${xLabel(best.start)}: ${best.focusMinutes} minutes.';

    return PanelCard(
      title: title,
      subtitle: 'Focus minutes for ${_rangeLabel(rr.range)}.',
      help: 'This chart buckets your focus time (in minutes) across the selected range. Peaks show when you were most consistent.',
      summary: summary,
      animateChild: true,
      child: SizedBox(
        height: 220,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: max(1, maxY).toDouble(),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            barTouchData: AnalyticsChartStyle.barTouch(
              labelForGroup: (group, rodIndex) {
                final i = group.x;
                final minutes = buckets[i].focusMinutes;
                return '${xLabel(buckets[i].start)}: ${minutes}m';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1, (maxY / 3).floor()).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toInt().toString(),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: interval.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= buckets.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        xLabel(buckets[i].start),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: List.generate(buckets.length, (i) {
              final v = buckets[i].focusMinutes;
              return BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: v.toDouble(),
                    color: AppTheme.primary,
                    width: buckets.length <= 10 ? 16 : buckets.length <= 16 ? 12 : 8,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildSessionsTrend(_RangeReport rr) {
    final buckets = rr.buckets;
    if (buckets.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    int maxY = 0;
    for (int i = 0; i < buckets.length; i++) {
      final y = buckets[i].sessions;
      maxY = max(maxY, y);
      spots.add(FlSpot(i.toDouble(), y.toDouble()));
    }

    final window = rr.period == ReportPeriod.day ? 7 : 3;
    final rollingSpots = <FlSpot>[];
    if (_showRollingAverage) {
      for (int i = 0; i < buckets.length; i++) {
        final start = max(0, i - window + 1);
        var sum = 0;
        for (int j = start; j <= i; j++) {
          sum += buckets[j].sessions;
        }
        final denom = max(1, i - start + 1);
        final avg = sum / denom;
        rollingSpots.add(FlSpot(i.toDouble(), avg));
      }
    }

    int interval;
    if (buckets.length <= 8) {
      interval = 1;
    } else if (buckets.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(int i) {
      final d = buckets[i].start;
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    final total = buckets.fold<int>(0, (s, b) => s + b.sessions);
    final best = buckets.isEmpty
        ? null
        : (buckets.toList()..sort((a, b) => b.sessions.compareTo(a.sessions))).first;
    final summary = best == null
        ? 'No sessions in this window.'
      : 'Total $total sessions. Peak ${xLabel(buckets.indexOf(best))}: ${best.sessions} sessions.';

    return PanelCard(
      title: 'Session count',
      subtitle: 'How often you focused (${_rangeLabel(rr.range)}).',
      help: 'This shows how many focus sessions you completed per bucket. Spikes usually mean a stable routine or a burst week.',
      summary: summary,
      animateChild: true,
      trailing: PremiumFilterChip(
        selected: _showRollingAverage,
        label: 'Rolling avg',
        tooltip: rr.period == ReportPeriod.day ? '7-bucket rolling average' : '3-bucket rolling average',
        onSelected: (v) {
          setState(() => _showRollingAverage = v);
        },
      ),
      child: SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: (buckets.length - 1).toDouble(),
            minY: 0,
            maxY: max(1, maxY).toDouble(),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            lineTouchData: AnalyticsChartStyle.lineTouch(
              labelForSpot: (spot) {
                final idx = spot.x.toInt().clamp(0, buckets.length - 1);
                return '${xLabel(idx)}: ${spot.y.toInt()} sessions';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1, (maxY / 3).floor()).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toInt().toString(),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: interval.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        xLabel(idx),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                color: AppTheme.primary,
                barWidth: 3,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: AppTheme.primary.withValues(alpha: 0.10)),
              ),
              if (_showRollingAverage)
                LineChartBarData(
                  spots: rollingSpots,
                  isCurved: true,
                  color: Colors.white.withValues(alpha: 0.7),
                  barWidth: 2,
                  dashArray: const [6, 4],
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(show: false),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSessionStartTimeDistribution(_RangeReport rr, List<dynamic> history) {
    if (rr.buckets.isEmpty) return const SizedBox.shrink();

    final cutoff = rr.buckets.first.start;
    final bins = List<int>.filled(24, 0);
    for (final log in history) {
      final t = DateTime.fromMillisecondsSinceEpoch(log.startedAt);
      if (t.isBefore(cutoff)) continue;
      bins[t.hour] += 1;
    }

    final total = bins.fold<int>(0, (s, v) => s + v);
    if (total == 0) {
      return PanelCard(
        title: 'Session start times',
        subtitle: 'When you tend to begin sessions (${_rangeLabel(rr.range)}).',
        help: 'This shows which hours you most often start a focus session. A strong peak is a good candidate for your default routine block.',
        summary: 'No session start times recorded in this window.',
        animateChild: true,
        child: const SizedBox(height: 180),
      );
    }

    var maxIdx = 0;
    for (int i = 1; i < bins.length; i++) {
      if (bins[i] > bins[maxIdx]) maxIdx = i;
    }
    final maxY = bins[maxIdx];

    String fmtHour(int h) {
      final suffix = h >= 12 ? 'pm' : 'am';
      final twelve = h % 12 == 0 ? 12 : h % 12;
      return '$twelve$suffix';
    }

    final summary = 'Most starts at ${fmtHour(maxIdx)} ($maxY sessions). Total starts: $total.';

    return PanelCard(
      title: 'Session start times',
      subtitle: 'When you tend to begin sessions (${_rangeLabel(rr.range)}).',
      help: 'This buckets your session start times by hour. Use it to find the time of day you’re most likely to begin (and protect that block).',
      summary: summary,
      animateChild: true,
      child: SizedBox(
        height: 220,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: max(1, maxY).toDouble(),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            barTouchData: AnalyticsChartStyle.barTouch(
              labelForGroup: (group, rodIndex) {
                final h = group.x;
                return '${fmtHour(h)}: ${bins[h]} sessions';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1, (maxY / 3).floor()).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toInt().toString(),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 3,
                  getTitlesWidget: (value, meta) {
                    final h = value.toInt();
                    if (h < 0 || h > 23) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        fmtHour(h),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: List.generate(24, (h) {
              final v = bins[h];
              return BarChartGroupData(
                x: h,
                barRods: [
                  BarChartRodData(
                    toY: v.toDouble(),
                    color: AppTheme.secondary,
                    width: 8,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildAvgSessionLengthTrend(_RangeReport rr) {
    final buckets = rr.buckets;
    if (buckets.isEmpty) return const SizedBox.shrink();

    final spots = <FlSpot>[];
    double maxY = 0;
    for (int i = 0; i < buckets.length; i++) {
      final y = buckets[i].avgSessionMinutes;
      maxY = max(maxY, y);
      spots.add(FlSpot(i.toDouble(), y));
    }

    int interval;
    if (buckets.length <= 8) {
      interval = 1;
    } else if (buckets.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(int i) {
      final d = buckets[i].start;
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    final avg = buckets.isEmpty ? 0.0 : (buckets.fold<double>(0, (s, b) => s + b.avgSessionMinutes) / buckets.length);
    final best = buckets.isEmpty
        ? null
        : (buckets.toList()..sort((a, b) => b.avgSessionMinutes.compareTo(a.avgSessionMinutes))).first;
    final summary = best == null
        ? 'No sessions in this window.'
        : 'Average about ${avg.toStringAsFixed(1)} minutes. Peak ${xLabel(buckets.indexOf(best))}: ${best.avgSessionMinutes.toStringAsFixed(1)} minutes.';

    return PanelCard(
      title: 'Avg session length',
      subtitle: 'Average minutes per session (${_rangeLabel(rr.range)}).',
      help: 'Average session length helps you spot whether you’re doing many short sessions or fewer deep sessions.',
      summary: summary,
      animateChild: true,
      child: SizedBox(
        height: 220,
        child: LineChart(
          LineChartData(
            minX: 0,
            maxX: (buckets.length - 1).toDouble(),
            minY: 0,
            maxY: max(1.0, maxY),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            lineTouchData: AnalyticsChartStyle.lineTouch(
              labelForSpot: (spot) {
                final idx = spot.x.toInt().clamp(0, buckets.length - 1);
                return '${xLabel(idx)}: ${spot.y.toStringAsFixed(1)} min';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1.0, (maxY / 3)).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toStringAsFixed(value >= 10 ? 0 : 1),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: interval.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        xLabel(idx),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            lineBarsData: [
              LineChartBarData(
                spots: spots,
                isCurved: true,
                color: Colors.lightBlueAccent,
                barWidth: 3,
                dotData: const FlDotData(show: false),
                belowBarData: BarAreaData(show: true, color: Colors.lightBlueAccent.withValues(alpha: 0.10)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBreakPauseStacked(_RangeReport rr) {
    final buckets = rr.buckets;
    if (buckets.isEmpty) return const SizedBox.shrink();

    int maxY = 0;
    for (final b in buckets) {
      final total = b.breakTaken + b.breakSkipped + b.pauses;
      maxY = max(maxY, total);
    }

    int interval;
    if (buckets.length <= 8) {
      interval = 1;
    } else if (buckets.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(int i) {
      final d = buckets[i].start;
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    const pauseColor = Colors.purpleAccent;
    const takenColor = Colors.greenAccent;
    const skippedColor = Colors.amberAccent;

    Widget legendDot(Color c, String label) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
        ],
      );
    }

    final total = buckets.fold<int>(0, (s, b) => s + b.breakTaken + b.breakSkipped + b.pauses);
    final summary = total == 0
        ? 'No breaks or pauses in this window.'
        : 'Total $total events. Taken breaks: ${buckets.fold<int>(0, (s, b) => s + b.breakTaken)}, skipped: ${buckets.fold<int>(0, (s, b) => s + b.breakSkipped)}, pauses: ${buckets.fold<int>(0, (s, b) => s + b.pauses)}.';

    return PanelCard(
      title: 'Break / pause activity',
      subtitle: 'Taken vs skipped breaks, plus pauses (${_rangeLabel(rr.range)}).',
      help: 'If pauses rise while taken breaks stay low, you may be pushing past your recovery capacity. Consider shorter sessions with planned breaks.',
      summary: summary,
      animateChild: true,
      trailing: Wrap(
        spacing: 10,
        children: [
          legendDot(takenColor, 'Taken'),
          legendDot(skippedColor, 'Skipped'),
          legendDot(pauseColor, 'Pauses'),
        ],
      ),
      child: SizedBox(
        height: 240,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: max(1, maxY).toDouble(),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            barTouchData: AnalyticsChartStyle.barTouch(
              labelForGroup: (group, rodIndex) {
                final i = group.x;
                final b = buckets[i];
                final total = b.breakTaken + b.breakSkipped + b.pauses;
                return '${xLabel(i)}: $total (T${b.breakTaken}/S${b.breakSkipped}/P${b.pauses})';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1, (maxY / 3).floor()).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toInt().toString(),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: interval.toDouble(),
                  getTitlesWidget: (value, meta) {
                    final idx = value.toInt();
                    if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        xLabel(idx),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: List.generate(buckets.length, (i) {
              final b = buckets[i];
              final taken = b.breakTaken;
              final skipped = b.breakSkipped;
              final pauses = b.pauses;
              final total = taken + skipped + pauses;

              double cursor = 0;
              final stacks = <BarChartRodStackItem>[];
              if (taken > 0) {
                stacks.add(BarChartRodStackItem(cursor, cursor + taken, takenColor));
                cursor += taken;
              }
              if (skipped > 0) {
                stacks.add(BarChartRodStackItem(cursor, cursor + skipped, skippedColor));
                cursor += skipped;
              }
              if (pauses > 0) {
                stacks.add(BarChartRodStackItem(cursor, cursor + pauses, pauseColor));
                cursor += pauses;
              }

              return BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: total.toDouble(),
                    rodStackItems: stacks,
                    width: buckets.length <= 10 ? 16 : buckets.length <= 16 ? 12 : 8,
                    borderRadius: BorderRadius.circular(4),
                    color: AppTheme.primary,
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildSessionLengthHistogram(_RangeReport rr) {
    final bins = rr.sessionLengthBins;
    final maxY = bins.isEmpty ? 0 : bins.reduce(max);

    final total = bins.fold<int>(0, (s, v) => s + v);
    int maxIdx = 0;
    for (int i = 1; i < bins.length; i++) {
      if (bins[i] > bins[maxIdx]) maxIdx = i;
    }
    final summary = total == 0
        ? 'No completed sessions in this window.'
        : 'Most sessions fall in ${_sessionLengthBinLabels[maxIdx]}. Total sessions: $total.';

    return PanelCard(
      title: 'Session length distribution',
      subtitle: 'How long your sessions tend to be (${_rangeLabel(rr.range)}).',
      help: 'This buckets your completed sessions by length. If most sessions are in the shortest bin, consider raising your baseline session length slowly.',
      summary: summary,
      animateChild: true,
      child: SizedBox(
        height: 220,
        child: BarChart(
          BarChartData(
            minY: 0,
            maxY: max(1, maxY).toDouble(),
            gridData: AnalyticsChartStyle.grid(),
            borderData: AnalyticsChartStyle.border(),
            barTouchData: AnalyticsChartStyle.barTouch(
              labelForGroup: (group, rodIndex) {
                final i = group.x;
                return '${_sessionLengthBinLabels[i]}: ${bins[i]} sessions';
              },
            ),
            titlesData: FlTitlesData(
              topTitles: AnalyticsChartStyle.noAxisTitles(),
              rightTitles: AnalyticsChartStyle.noAxisTitles(),
              leftTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 36,
                  interval: max(1, (maxY / 3).floor()).toDouble(),
                  getTitlesWidget: (value, meta) => Text(
                    value.toInt().toString(),
                    style: AnalyticsChartStyle.axisTextStyle(),
                  ),
                ),
              ),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  interval: 1,
                  getTitlesWidget: (value, meta) {
                    final i = value.toInt();
                    if (i < 0 || i >= _sessionLengthBinLabels.length) return const SizedBox.shrink();
                    return Padding(
                      padding: const EdgeInsets.only(top: 6.0),
                      child: Text(
                        _sessionLengthBinLabels[i],
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    );
                  },
                ),
              ),
            ),
            barGroups: List.generate(_sessionLengthBinLabels.length, (i) {
              final v = bins[i];
              return BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: v.toDouble(),
                    color: Colors.lightBlueAccent,
                    width: 18,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildMissionsVsCustomRatioPie(_RangeReport rr, List<dynamic> history) {
    if (rr.buckets.isEmpty) return const SizedBox.shrink();

    final cutoffMs = rr.buckets.first.start.millisecondsSinceEpoch;
    final typedHistory = history.cast<FocusSessionLogEntry>();
    final ratio = MissionsCustomRatioService.compute(history: typedHistory, cutoffMs: cutoffMs);

    final total = ratio.total;
    if (total <= 0) {
      return PanelCard(
        title: 'Missions vs custom sessions',
        subtitle: 'What you focused on (${_rangeLabel(rr.range)}).',
        help: 'Custom sessions are detected when questId starts with “custom-” or the log difficulty is “CUSTOM”.',
        summary: 'No sessions in this window.',
        animateChild: true,
        child: const SizedBox(
          height: 220,
          child: Center(
            child: Text('No sessions yet.', style: TextStyle(color: AppTheme.textSecondary)),
          ),
        ),
      );
    }

    const missionColor = AppTheme.primary;
    const customColor = Colors.pinkAccent;

    double pct(int v) => (v / total) * 100.0;
    final missionPct = pct(ratio.missionSessions);
    final customPct = pct(ratio.customSessions);

    final sections = <PieChartSectionData>[
      PieChartSectionData(
        value: ratio.missionSessions.toDouble(),
        color: missionColor,
        radius: 68,
        title: missionPct >= 10 ? 'M\n${missionPct.toStringAsFixed(0)}%' : '',
        titleStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12),
      ),
      PieChartSectionData(
        value: ratio.customSessions.toDouble(),
        color: customColor,
        radius: 68,
        title: customPct >= 10 ? 'C\n${customPct.toStringAsFixed(0)}%' : '',
        titleStyle: const TextStyle(color: Colors.black, fontWeight: FontWeight.w900, fontSize: 12),
      ),
    ];

    Widget legendRow(Color c, String label, int value, double p) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8.0),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            ),
            Text(
              '$value (${p.toStringAsFixed(0)}%)',
              style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
            ),
          ],
        ),
      );
    }

    final summary = 'Missions: ${ratio.missionSessions} (${missionPct.toStringAsFixed(0)}%) • '
        'Custom: ${ratio.customSessions} (${customPct.toStringAsFixed(0)}%) • '
        'Total: $total.';

    return PanelCard(
      title: 'Missions vs custom sessions',
      subtitle: 'What you focused on (${_rangeLabel(rr.range)}).',
      help: 'Shows the ratio of mission sessions vs custom sessions in the selected window. Custom sessions are detected when questId starts with “custom-” or the log difficulty is “CUSTOM”.',
      summary: summary,
      animateChild: true,
      child: SizedBox(
        height: 240,
        child: Row(
          children: [
            Expanded(
              child: PieChart(
                PieChartData(
                  sections: sections,
                  sectionsSpace: 2,
                  centerSpaceRadius: 34,
                ),
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 180,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  legendRow(missionColor, 'Missions', ratio.missionSessions, missionPct),
                  legendRow(customColor, 'Custom', ratio.customSessions, customPct),
                  const SizedBox(height: 8),
                  Text(
                    'M = mission, C = custom',
                    style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.9), fontSize: 10),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: CyberCard(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppTheme.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.25)),
                      ),
                      child: const Icon(LucideIcons.lineChart, color: AppTheme.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'No focus sessions yet',
                            style: TextStyle(
                              color: AppTheme.textPrimary,
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Start a session to generate analytics, streaks, and coaching insights.',
                            style: TextStyle(color: AppTheme.textSecondary, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Subtle placeholder “sparkline” so the page doesn’t feel empty.
                Container(
                  height: 42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.45)),
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        AppTheme.background.withValues(alpha: 0.55),
                        AppTheme.background.withValues(alpha: 0.25),
                      ],
                    ),
                  ),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.primary.withValues(alpha: 0.55),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'Your progress graph will appear here',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: CyberButton(
                        text: 'Start Focus',
                        variant: CyberButtonVariant.primary,
                        icon: LucideIcons.play,
                        onPressed: () => context.go('/focus'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CyberButton(
                        text: 'Create mission',
                        variant: CyberButtonVariant.outline,
                        icon: LucideIcons.target,
                        onPressed: () => context.go('/quests'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatDuration(int totalMs) {
    final totalSeconds = (totalMs / 1000).floor();
    final hours = (totalSeconds / 3600).floor();
    final minutes = ((totalSeconds % 3600) / 60).floor();
    final seconds = totalSeconds % 60;
    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return "$hh:$mm:$ss";
  }

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _minutesFromMs(int ms) => max(0, (ms / 60000).floor());

  String _timeAgo(int atMs) {
    final t = DateTime.fromMillisecondsSinceEpoch(atMs);
    final diff = DateTime.now().difference(t);
    if (diff.inDays >= 14) return '${diff.inDays}d ago';
    if (diff.inDays >= 2) return '${diff.inDays}d ago';
    if (diff.inDays == 1) return '1d ago';
    if (diff.inHours >= 2) return '${diff.inHours}h ago';
    if (diff.inHours == 1) return '1h ago';
    if (diff.inMinutes >= 2) return '${diff.inMinutes}m ago';
    if (diff.inMinutes == 1) return '1m ago';
    return 'just now';
  }

  Widget _buildPctBar(String label, int pct, Color color, {required IconData icon}) {
    final safePct = pct.clamp(0, 100);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6.0),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.9,
                ),
              ),
              const Spacer(),
              Text(
                '$safePct%',
                style: AppTheme.tabularFigures(
                  const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        CyberProgress(
          value: safePct.toDouble(),
          height: 9,
          progressColor: color,
        ),
      ],
    );
  }

  Widget _buildFatigueBar({required int fatigue, required int maxFatigue}) {
    final safeMax = max(1, maxFatigue);
    final safeFatigue = fatigue.clamp(0, safeMax);
    final pct = ((safeFatigue / safeMax) * 100).round().clamp(0, 100);
    const color = Color(0xFFff4c4c);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6.0),
          child: Row(
            children: [
              const Icon(LucideIcons.zap, size: 16, color: color),
              const SizedBox(width: 8),
              const Text(
                'FATIGUE',
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.9,
                ),
              ),
              const Spacer(),
              Text(
                '$pct%',
                style: AppTheme.tabularFigures(
                  const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
        CyberProgress(
          value: pct.toDouble(),
          height: 9,
          progressColor: color,
        ),
      ],
    );
  }

  Widget _buildWellbeingCard(
    BuildContext context, {
    required WellbeingState wellbeing,
    required int fatigue,
    required int maxFatigue,
  }) {
    final w = wellbeing;
    final lastError = (w.lastAiError ?? '').trim();
    final hasError = lastError.isNotEmpty;
    final lastAt = w.lastScoredAtMs;
    final updatedLabel = (lastAt == null || lastAt <= 0) ? 'Not scored yet' : 'Updated ${_timeAgo(lastAt)}';

    final statusColor = hasError ? Colors.orangeAccent : Colors.greenAccent;
    final statusLabel = hasError ? 'AI: Needs setup' : 'AI: Ready';

    Widget statusPill() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.10),
          border: Border.all(color: statusColor.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          statusLabel,
          style: TextStyle(
            color: statusColor,
            fontWeight: FontWeight.w800,
            fontSize: 11,
          ),
        ),
      );
    }

    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.heartPulse, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Wellbeing',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              statusPill(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            updatedLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          _buildPctBar('BODY', w.bodyPct, AppTheme.secondary, icon: LucideIcons.dumbbell),
          const SizedBox(height: 10),
          _buildPctBar('MIND', w.mindPct, AppTheme.primary, icon: LucideIcons.brain),
          const SizedBox(height: 10),
          _buildFatigueBar(fatigue: fatigue, maxFatigue: maxFatigue),
          if (hasError) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orangeAccent.withValues(alpha: 0.08),
                border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.alertTriangle, size: 18, color: Colors.orangeAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AI scoring paused',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lastError,
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CyberButton(
                            text: 'Configure AI',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => context.go('/settings/env'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if ((w.lastAiExplanation ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Notes',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTheme.textSecondary,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              (w.lastAiExplanation ?? '').trim(),
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }

  _BodyMindDomainReport _computeBodyMindDomainReport({
    required _RangeReport rr,
    required List<dynamic> history,
    required Map<String, Quest> questsById,
    required List<Habit> habits,
    required List<Principle> principles,
    required List<PrincipleEvent> principleEvents,
  }) {
    if (rr.buckets.isEmpty) {
      return _BodyMindDomainReport(
        buckets: const [],
        totals: _BodyMindTotals.zero,
      );
    }

    final bucketAgg = List<_BodyMindBucketAgg>.generate(
      rr.buckets.length,
      (_) => _BodyMindBucketAgg(),
      growable: false,
    );

    int keyForBucketStart(DateTime s) {
      return switch (rr.period) {
        ReportPeriod.day => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.week => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.month => s.year * 100 + s.month,
        ReportPeriod.year => s.year,
      };
    }

    int keyForTime(DateTime t) {
      switch (rr.period) {
        case ReportPeriod.day:
          final s = DateTime(t.year, t.month, t.day);
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.week:
          final day = DateTime(t.year, t.month, t.day);
          final s = day.subtract(Duration(days: day.weekday - DateTime.monday));
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.month:
          return t.year * 100 + t.month;
        case ReportPeriod.year:
          return t.year;
      }
    }

    final indexByKey = <int, int>{};
    for (int i = 0; i < rr.buckets.length; i++) {
      indexByKey[keyForBucketStart(rr.buckets[i].start)] = i;
    }

    final cutoff = rr.buckets.first.start;
    final endExclusive = rr.buckets.last.endExclusive;

    String habitDomain(Habit h) {
      for (final t in h.tags) {
        final k = t.trim().toLowerCase();
        if (k == 'body') return 'body';
        if (k == 'mind') return 'mind';
      }
      return 'other';
    }

    int habitMinutesEstimate(Habit h) {
      // Look for time hints like "10 min" / "1 hour" in title/notes.
      final text = '${h.title} ${h.notes ?? ''}'.toLowerCase();
      final m = RegExp(r'(\d{1,3})\s*(min|mins|minute|minutes|m)\b').firstMatch(text);
      if (m != null) {
        final n = int.tryParse(m.group(1) ?? '');
        if (n != null && n > 0) return n.clamp(1, 240);
      }
      final hMatch = RegExp(r'(\d{1,2})\s*(h|hr|hrs|hour|hours)\b').firstMatch(text);
      if (hMatch != null) {
        final n = int.tryParse(hMatch.group(1) ?? '');
        if (n != null && n > 0) return (n * 60).clamp(5, 240);
      }
      return 5;
    }

    double habitDifficultyFactor(Habit h) {
      // Optional: users can add tags like easy/medium/hard or difficulty:1..5.
      final tags = h.tags.map((t) => t.trim().toLowerCase()).toList(growable: false);
      for (final t in tags) {
        final m = RegExp(r'^difficulty\s*:\s*([1-5])$').firstMatch(t);
        if (m != null) {
          final v = int.tryParse(m.group(1) ?? '') ?? 3;
          // 1..5 -> 0.85..1.25
          return 0.75 + (v * 0.1);
        }
      }
      if (tags.contains('very hard')) return 1.4;
      if (tags.contains('hard')) return 1.2;
      if (tags.contains('easy')) return 0.85;
      return 1.0;
    }

    String principleDomain(Principle p, Map<String, Habit> habitsById) {
      final k = p.rule.kind;
      if (k == DoctrineService.ruleRequireWorkoutDaily) return 'body';
      if (k == DoctrineService.ruleNoBreakTakenDuringFocus) return 'mind';
      if (k == DoctrineService.ruleNoMissionAbandon) return 'mind';
      if (k == DoctrineService.ruleRequireHabitDaily) {
        final habitId = p.rule.params['habitId']?.toString();
        final h = habitId == null ? null : habitsById[habitId];
        if (h != null) return habitDomain(h);
      }
      return 'other';
    }

    void addToAgg(
      _BodyMindBucketAgg a,
      String domain, {
      int minutes = 0,
      int xp = 0,
      int sessions = 0,
      int score = 0,
    }) {
      switch (domain) {
        case 'body':
          a.bodyMinutes += minutes;
          a.bodySessions += sessions;
          a.bodyXp += xp;
          a.bodyScore += score;
          if (a.bodyScore < 0) a.bodyScore = 0;
          break;
        case 'mind':
          a.mindMinutes += minutes;
          a.mindSessions += sessions;
          a.mindXp += xp;
          a.mindScore += score;
          if (a.mindScore < 0) a.mindScore = 0;
          break;
        default:
          a.otherMinutes += minutes;
          a.otherSessions += sessions;
          a.otherXp += xp;
          a.otherScore += score;
          if (a.otherScore < 0) a.otherScore = 0;
          break;
      }
    }

    for (final log in history) {
      final endedAtMs = (log.endedAt as num).toInt();
      final t = DateTime.fromMillisecondsSinceEpoch(endedAtMs);
      if (t.isBefore(cutoff) || !t.isBefore(endExclusive)) continue;
      final idx = indexByKey[keyForTime(t)];
      if (idx == null) continue;

      final isCustom = MissionRollupService.isCustomLog(log);
      final rolledUpId = isCustom
          ? log.questId
          : MissionRollupService.rolledUpMissionIdFor(
              questId: log.questId,
              questsById: questsById,
            );
      final q = questsById[rolledUpId] ?? questsById[log.questId];
      final domain = (q?.domain ?? '').trim().toLowerCase();

      final totalMs = (log.totalMs as num).toInt();
      final minutes = _minutesFromMs(totalMs);
      final xp = (log.earnedExp as num).toInt();
      addToAgg(bucketAgg[idx], domain, minutes: minutes, xp: xp, sessions: 1, score: minutes);
    }

    // Habits: contribute to score only (not focus minutes).
    for (final h in habits) {
      if (h.archived) continue;
      final domain = habitDomain(h);
      final baseMinutes = habitMinutesEstimate(h);
      final factor = habitDifficultyFactor(h);
      final scorePer = (baseMinutes * factor).round().clamp(1, 240);

      for (final c in h.completions) {
        final t = DateTime.fromMillisecondsSinceEpoch(c.completedAtMs);
        if (t.isBefore(cutoff) || !t.isBefore(endExclusive)) continue;
        final idx = indexByKey[keyForTime(t)];
        if (idx == null) continue;
        addToAgg(bucketAgg[idx], domain, score: scorePer);
      }
    }

    // Doctrine events: violations penalize the corresponding domain.
    final principlesById = <String, Principle>{
      for (final p in principles) p.id: p,
    };
    final habitsById = <String, Habit>{
      for (final h in habits) h.id: h,
    };

    for (final e in principleEvents) {
      final t = DateTime.fromMillisecondsSinceEpoch(e.atMs);
      if (t.isBefore(cutoff) || !t.isBefore(endExclusive)) continue;
      final idx = indexByKey[keyForTime(t)];
      if (idx == null) continue;

      final p = principlesById[e.principleId];
      final domain = p == null ? 'other' : principleDomain(p, habitsById);

      final strict = (p?.strictness ?? 3).clamp(1, 5);
      final conf = (e.confidence ?? 1.0).clamp(0.0, 1.0);
      final type = e.type.trim().toLowerCase();

      // Tuned for “Medium” influence:
      // - adherence gives a noticeable lift
      // - violations hit harder than adherence helps
      // Scores are in “minutes-equivalent” units (focus sessions add +1 per focused minute).
      final adherence = (3 * strict * conf).round();
      final violation = (7 * strict * conf).round();
      final delta = type == 'violation' ? -violation : (type == 'adherence' ? adherence : 0);
      if (delta != 0) {
        addToAgg(bucketAgg[idx], domain, score: delta);
      }
    }

    final totals = _BodyMindTotals.fromBuckets(bucketAgg);

    return _BodyMindDomainReport(
      buckets: bucketAgg,
      totals: totals,
    );
  }

  Widget _buildBodyMindDomainPanel(
    _RangeReport rr,
    List<dynamic> history,
    Map<String, Quest> questsById,
    List<Habit> habits,
    List<Principle> principles,
    List<PrincipleEvent> principleEvents,
  ) {
    final report = _computeBodyMindDomainReport(
      rr: rr,
      history: history,
      questsById: questsById,
      habits: habits,
      principles: principles,
      principleEvents: principleEvents,
    );
    if (report.buckets.isEmpty) {
      return PanelCard(
        title: 'Body vs Mind',
        subtitle: 'Mission domains (${_rangeLabel(rr.range)}).',
        help: 'Splits your focused time by mission domain. Assign missions to Body or Mind to make this meaningful.',
        summary: 'No focus data in this window.',
        child: const SizedBox(
          height: 120,
          child: Center(
            child: Text('No data yet.', style: TextStyle(color: AppTheme.textSecondary)),
          ),
        ),
      );
    }

    final buckets = report.buckets;

    int interval;
    if (buckets.length <= 8) {
      interval = 1;
    } else if (buckets.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(int i) {
      final d = rr.buckets[i].start;
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    final bodySpots = <FlSpot>[];
    final mindSpots = <FlSpot>[];
    final otherSpots = <FlSpot>[];
    var maxY = 0;
    for (int i = 0; i < buckets.length; i++) {
      final b = buckets[i];
      bodySpots.add(FlSpot(i.toDouble(), b.bodyMinutes.toDouble()));
      mindSpots.add(FlSpot(i.toDouble(), b.mindMinutes.toDouble()));
      otherSpots.add(FlSpot(i.toDouble(), b.otherMinutes.toDouble()));
      maxY = max(maxY, max(b.bodyMinutes, max(b.mindMinutes, b.otherMinutes)));
    }

    final totals = report.totals;
    final totalScore = max(1, totals.totalScore);
    final bodyPct = ((totals.bodyScore / totalScore) * 100).round().clamp(0, 100);
    final mindPct = ((totals.mindScore / totalScore) * 100).round().clamp(0, 100);
    final otherPct = (100 - bodyPct - mindPct).clamp(0, 100);

    final summary = 'Body ${totals.bodyMinutes}m ($bodyPct%) • Mind ${totals.mindMinutes}m ($mindPct%)'
        '${totals.otherMinutes > 0 ? ' • Other ${totals.otherMinutes}m ($otherPct%)' : ''}';

    return PanelCard(
      title: 'Body vs Mind',
      subtitle: 'Mission domains (${_rangeLabel(rr.range)}).',
      help: 'Minutes come from your focus sessions by mission domain. The Body/Mind % is a weighted score that also includes habit completions and principle adherence/violations.',
      summary: summary,
      animateChild: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('Body', '${totals.bodyMinutes}m'),
              _statChip('Mind', '${totals.mindMinutes}m'),
              if (totals.otherMinutes > 0) _statChip('Other', '${totals.otherMinutes}m'),
              _statChip('Body sessions', '${totals.bodySessions}'),
              _statChip('Mind sessions', '${totals.mindSessions}'),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 220,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (buckets.length - 1).toDouble(),
                minY: 0,
                maxY: max(1, maxY).toDouble(),
                gridData: AnalyticsChartStyle.grid(),
                borderData: AnalyticsChartStyle.border(),
                lineTouchData: AnalyticsChartStyle.lineTouch(
                  labelForSpot: (spot) {
                    final idx = spot.x.toInt().clamp(0, buckets.length - 1);
                    return '${xLabel(idx)}: ${spot.y.toInt()}m';
                  },
                ),
                titlesData: FlTitlesData(
                  topTitles: AnalyticsChartStyle.noAxisTitles(),
                  rightTitles: AnalyticsChartStyle.noAxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 40,
                      interval: max(1, (maxY / 3).floor()).toDouble(),
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: interval.toDouble(),
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= rr.buckets.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            xLabel(idx),
                            style: AnalyticsChartStyle.axisTextStyle(),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: bodySpots,
                    isCurved: true,
                    color: AppTheme.secondary,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: AppTheme.secondary.withValues(alpha: 0.08)),
                  ),
                  LineChartBarData(
                    spots: mindSpots,
                    isCurved: true,
                    color: AppTheme.primary,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: AppTheme.primary.withValues(alpha: 0.08)),
                  ),
                  if (totals.otherMinutes > 0)
                    LineChartBarData(
                      spots: otherSpots,
                      isCurved: true,
                      color: Colors.white.withValues(alpha: 0.55),
                      barWidth: 2,
                      dashArray: const [6, 4],
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(show: false),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _legendDot(AppTheme.secondary),
              const SizedBox(width: 6),
              const Text('Body', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              const SizedBox(width: 12),
              _legendDot(AppTheme.primary),
              const SizedBox(width: 6),
              const Text('Mind', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              if (totals.otherMinutes > 0) ...[
                const SizedBox(width: 12),
                _legendDot(Colors.white.withValues(alpha: 0.55)),
                const SizedBox(width: 6),
                const Text('Other', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkoutSummaryPanel(_RangeReport rr, WorkoutState workout) {
    if (rr.buckets.isEmpty) return const SizedBox.shrink();

    final history = workout.history;
    if (history.isEmpty) {
      return PanelCard(
        title: 'Workout',
        subtitle: 'Training snapshot (${_rangeLabel(rr.range)}).',
        help: 'Tracks your workout completions over time. Log a few workouts to start seeing trends.',
        summary: 'No workouts logged yet.',
        child: const SizedBox(
          height: 110,
          child: Center(child: Text('No workouts yet.', style: TextStyle(color: AppTheme.textSecondary))),
        ),
      );
    }

    int keyForBucketStart(DateTime s) {
      return switch (rr.period) {
        ReportPeriod.day => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.week => s.year * 10000 + s.month * 100 + s.day,
        ReportPeriod.month => s.year * 100 + s.month,
        ReportPeriod.year => s.year,
      };
    }

    int keyForTime(DateTime t) {
      switch (rr.period) {
        case ReportPeriod.day:
          final s = DateTime(t.year, t.month, t.day);
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.week:
          final day = DateTime(t.year, t.month, t.day);
          final s = day.subtract(Duration(days: day.weekday - DateTime.monday));
          return s.year * 10000 + s.month * 100 + s.day;
        case ReportPeriod.month:
          return t.year * 100 + t.month;
        case ReportPeriod.year:
          return t.year;
      }
    }

    final indexByKey = <int, int>{};
    for (int i = 0; i < rr.buckets.length; i++) {
      indexByKey[keyForBucketStart(rr.buckets[i].start)] = i;
    }

    final cutoff = rr.buckets.first.start;
    final endExclusive = rr.buckets.last.endExclusive;

    final byBucket = List<int>.filled(rr.buckets.length, 0);
    var totalCalories = 0.0;
    var totalDifficulty = 0;
    var inWindowCount = 0;

    for (final w in history) {
      final t = DateTime.fromMillisecondsSinceEpoch(w.completedAtMs);
      if (t.isBefore(cutoff) || !t.isBefore(endExclusive)) continue;
      final idx = indexByKey[keyForTime(t)];
      if (idx == null) continue;
      byBucket[idx] += 1;
      totalCalories += w.caloriesBurned;
      totalDifficulty += w.difficultyRating;
      inWindowCount += 1;
    }

    final avgDifficulty = inWindowCount <= 0 ? 0.0 : (totalDifficulty / inWindowCount);
    final maxY = byBucket.isEmpty ? 0 : byBucket.reduce(max);
    final spots = <FlSpot>[];
    for (int i = 0; i < rr.buckets.length; i++) {
      spots.add(FlSpot(i.toDouble(), byBucket[i].toDouble()));
    }

    int interval;
    if (rr.buckets.length <= 8) {
      interval = 1;
    } else if (rr.buckets.length <= 14) {
      interval = 2;
    } else {
      interval = 4;
    }

    String xLabel(int i) {
      final d = rr.buckets[i].start;
      switch (rr.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    final activeBuckets = byBucket.where((v) => v > 0).length;
    final consistencyPct = rr.buckets.isEmpty
        ? 0
        : ((activeBuckets / rr.buckets.length) * 100).round().clamp(0, 100);

    final summary = 'Workouts $inWindowCount • Consistency $consistencyPct% • Avg diff ${avgDifficulty.toStringAsFixed(1)}';

    return PanelCard(
      title: 'Workout',
      subtitle: 'Completions over time (${_rangeLabel(rr.range)}).',
      help: 'Counts workout completions per bucket. Consistency is how many buckets had at least one workout.',
      summary: summary,
      animateChild: true,
      trailing: IconButton(
        tooltip: 'Open Workout analytics',
        onPressed: () => context.go('/workout/analytics'),
        icon: const Icon(LucideIcons.externalLink, size: 18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('Workouts', '$inWindowCount'),
              _statChip('Consistency', '$consistencyPct%'),
              _statChip('Avg difficulty', avgDifficulty.toStringAsFixed(1)),
              if (totalCalories > 0) _statChip('Calories', totalCalories.toStringAsFixed(0)),
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (rr.buckets.length - 1).toDouble(),
                minY: 0,
                maxY: max(1, maxY).toDouble(),
                gridData: AnalyticsChartStyle.grid(),
                borderData: AnalyticsChartStyle.border(),
                lineTouchData: AnalyticsChartStyle.lineTouch(
                  labelForSpot: (spot) {
                    final idx = spot.x.toInt().clamp(0, rr.buckets.length - 1);
                    return '${xLabel(idx)}: ${spot.y.toInt()} workouts';
                  },
                ),
                titlesData: FlTitlesData(
                  topTitles: AnalyticsChartStyle.noAxisTitles(),
                  rightTitles: AnalyticsChartStyle.noAxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      interval: max(1, (maxY / 3).floor()).toDouble(),
                      getTitlesWidget: (value, meta) => Text(
                        value.toInt().toString(),
                        style: AnalyticsChartStyle.axisTextStyle(),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: interval.toDouble(),
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= rr.buckets.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            xLabel(idx),
                            style: AnalyticsChartStyle.axisTextStyle(),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: Colors.lightBlueAccent,
                    barWidth: 3,
                    dotData: const FlDotData(show: false),
                    belowBarData: BarAreaData(show: true, color: Colors.lightBlueAccent.withValues(alpha: 0.08)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Map<String, int> _minutesBySkillForWindow({
    required DateTime start,
    required DateTime endExclusive,
    required List<dynamic> history,
    required Map<String, Quest> questsById,
    required Map<String, dynamic> skillsById,
  }) {
    final out = <String, int>{};

    for (final log in history) {
      final t = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      if (t.isBefore(start) || !t.isBefore(endExclusive)) continue;

      final isCustom = MissionRollupService.isCustomLog(log);
      final rolledUpId = isCustom
          ? log.questId
          : MissionRollupService.rolledUpMissionIdFor(questId: log.questId, questsById: questsById);

      final q = questsById[rolledUpId] ?? questsById[log.questId];
      String bucket;
      if (isCustom) {
        bucket = 'Custom';
      } else if (q?.skillId != null && skillsById.containsKey(q!.skillId)) {
        bucket = skillsById[q.skillId]!.title as String;
      } else {
        bucket = 'Unassigned';
      }
      out[bucket] = (out[bucket] ?? 0) + _minutesFromMs(log.totalMs);
    }

    return out;
  }

  Widget _buildStrengthRadarPanel({
    required _RangeReport rr,
    required List<dynamic> history,
    required Map<String, Quest> questsById,
    required Map<String, dynamic> skillsById,
  }) {
    if (rr.buckets.isEmpty) return const SizedBox.shrink();

    final start = rr.buckets.first.start;
    final endExclusive = rr.buckets.last.endExclusive;

    final minutesBySkill = _minutesBySkillForWindow(
      start: start,
      endExclusive: endExclusive,
      history: history,
      questsById: questsById,
      skillsById: skillsById,
    );

    final entries = minutesBySkill.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final top = entries.where((e) => e.value > 0).take(6).toList();

    if (top.length < 3) {
      return PanelCard(
        title: 'Strengths',
        subtitle: 'Your time distribution by skill (${_rangeLabel(rr.range)}).',
        help: 'Once you’ve focused across a few skills in this window, this web shows how balanced your time is.',
        summary: 'Not enough skill variety in this window yet.',
        child: const SizedBox(
          height: 120,
          child: Center(child: Text('Do a few different missions to unlock this view.', style: TextStyle(color: AppTheme.textSecondary))),
        ),
      );
    }

    final maxV = top.map((e) => e.value).reduce(max);
    final labels = top.map((e) => e.key).toList();

    final dataEntries = top.map((e) => RadarEntry(value: e.value.toDouble())).toList();

    String compactLabel(String s) {
      final t = s.trim();
      if (t.length <= 10) return t;
      return '${t.substring(0, 9)}…';
    }

    final summary = 'Top: ${top.first.key} • ${top.first.value}m • Max axis $maxV';

    return PanelCard(
      title: 'Strengths',
      subtitle: 'Time by skill (${_rangeLabel(rr.range)}).',
      help: 'A quick “web” view of where your minutes went. Spiky = specialized. Rounder = balanced.',
      summary: summary,
      child: SizedBox(
        height: 280,
        child: RadarChart(
          RadarChartData(
            radarShape: RadarShape.polygon,
            radarBackgroundColor: Colors.transparent,
            titlePositionPercentageOffset: 0.15,
            tickCount: 4,
            ticksTextStyle: AnalyticsChartStyle.axisTextStyle().copyWith(fontSize: 10),
            titleTextStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w800),
            getTitle: (index, angle) {
              return RadarChartTitle(text: compactLabel(labels[index]));
            },
            gridBorderData: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.45), width: 1),
            radarBorderData: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.65), width: 1.2),
            tickBorderData: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.25), width: 1),
            dataSets: [
              RadarDataSet(
                fillColor: AppTheme.primary.withValues(alpha: 0.16),
                borderColor: AppTheme.primary.withValues(alpha: 0.9),
                entryRadius: 2,
                borderWidth: 2.4,
                dataEntries: dataEntries,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFallingBehindPanel({
    required _RangeReport rr,
    required List<dynamic> history,
    required Map<String, Quest> questsById,
    required Map<String, dynamic> skillsById,
  }) {
    if (rr.buckets.isEmpty) return const SizedBox.shrink();

    final start = rr.buckets.first.start;
    final endExclusive = rr.buckets.last.endExclusive;
    final window = endExclusive.difference(start);

    final prevStart = start.subtract(window);
    final prevEndExclusive = start;

    int minutesInWindow(DateTime s, DateTime e) {
      var total = 0;
      for (final log in history) {
        final t = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
        if (t.isBefore(s) || !t.isBefore(e)) continue;
        total += _minutesFromMs(log.totalMs);
      }
      return total;
    }

    final curMinutes = minutesInWindow(start, endExclusive);
    final prevMinutes = minutesInWindow(prevStart, prevEndExclusive);
    final deltaMinutes = curMinutes - prevMinutes;

    final curBySkill = _minutesBySkillForWindow(
      start: start,
      endExclusive: endExclusive,
      history: history,
      questsById: questsById,
      skillsById: skillsById,
    );

    final prevBySkill = _minutesBySkillForWindow(
      start: prevStart,
      endExclusive: prevEndExclusive,
      history: history,
      questsById: questsById,
      skillsById: skillsById,
    );

    final allSkills = <String>{...curBySkill.keys, ...prevBySkill.keys};
    final drops = <({String skill, int delta, int cur, int prev})>[];
    for (final s in allSkills) {
      final cur = curBySkill[s] ?? 0;
      final prev = prevBySkill[s] ?? 0;
      final d = cur - prev;
      if (d < 0) {
        drops.add((skill: s, delta: d, cur: cur, prev: prev));
      }
    }
    drops.sort((a, b) => a.delta.compareTo(b.delta)); // most negative first

    final biggestDrop = drops.isEmpty ? null : drops.first;

    String deltaLabel(int d) {
      if (d == 0) return '0m';
      return d > 0 ? '+${d}m' : '${d}m';
    }

    final summary = prevMinutes <= 0
        ? 'No previous-window baseline yet.'
        : 'Δ ${deltaLabel(deltaMinutes)} vs previous window';

    Color deltaColor(int d) {
      if (d > 0) return Colors.greenAccent;
      if (d < 0) return Colors.redAccent;
      return AppTheme.textSecondary;
    }

    return PanelCard(
      title: 'Falling behind',
      subtitle: 'Compared to the previous ${_rangeLabel(rr.range)} window.',
      help: 'This compares the selected window to the immediately previous window of the same length. It helps spot drop-offs early.',
      summary: summary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('This window', '${curMinutes}m'),
              _statChip('Prev window', '${prevMinutes}m'),
              _statChip('Δ focus', deltaLabel(deltaMinutes)),
            ],
          ),
          const SizedBox(height: 12),
          if (prevMinutes <= 0)
            const Text(
              'Do a few sessions across consecutive windows to unlock drop-off insights.',
              style: TextStyle(color: AppTheme.textSecondary),
            )
          else ...[
            Row(
              children: [
                Icon(LucideIcons.trendingDown, size: 18, color: deltaColor(deltaMinutes)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    deltaMinutes >= 0
                        ? 'You’re not behind overall — nice.'
                        : 'Overall focus is down ${deltaLabel(-deltaMinutes)} vs last window.',
                    style: TextStyle(color: deltaMinutes >= 0 ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (biggestDrop == null)
              const Text('No per-skill drops detected.', style: TextStyle(color: AppTheme.textSecondary))
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Biggest drop: ${biggestDrop.skill}',
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Prev ${biggestDrop.prev}m → Now ${biggestDrop.cur}m (${deltaLabel(biggestDrop.delta)})',
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _legendDot(Color c) {
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(999),
      ),
    );
  }

  ({int current, int best}) _computeStreak(Set<int> activeDayKeys) {
    if (activeDayKeys.isEmpty) return (current: 0, best: 0);

    int key(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

    final now = DateTime.now();
    var cur = 0;
    var cursor = _dayStart(now);
    while (activeDayKeys.contains(key(cursor))) {
      cur += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    final sorted = activeDayKeys.toList()..sort();
    var best = 1;
    var run = 1;
    for (int i = 1; i < sorted.length; i++) {
      final prev = sorted[i - 1];
      final curKey = sorted[i];
      if (curKey == prev + 1) {
        run += 1;
        best = max(best, run);
      } else {
        run = 1;
      }
    }

    return (current: cur, best: best);
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(userProvider.select((s) => s.focus.history));
    final focusEvents = ref.watch(userProvider.select((s) => s.focusEvents));
    final quests = ref.watch(userProvider.select((s) => s.quests));
    final skills = ref.watch(userProvider.select((s) => s.skills));
    final wellbeing = ref.watch(userProvider.select((s) => s.wellbeing));
    final fatigue = ref.watch(userProvider.select((s) => s.fatigue));
    final maxFatigue = ref.watch(userProvider.select((s) => s.maxFatigue));
    final habits = ref.watch(userProvider.select((s) => s.habits));
    final principles = ref.watch(userProvider.select((s) => s.principles));
    final principleEvents = ref.watch(userProvider.select((s) => s.principleEvents));
    final workout = ref.watch(userProvider.select((s) => s.workout));

    final questsById = <String, Quest>{
      for (final q in quests) q.id: q,
    };
    final skillsById = {
      for (final s in skills) s.id: s,
    };

    final totalSessions = history.length;
    final totalTimeMs = history.fold<int>(0, (sum, e) => sum + e.totalMs);
    final totalMinutes = _minutesFromMs(totalTimeMs);

    // Minutes per day (used for streaks and rollups)
    int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;
    final minutesByDay = <int, int>{};
    for (final log in history) {
      final ended = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      final k = dayKey(_dayStart(ended));
      minutesByDay[k] = (minutesByDay[k] ?? 0) + _minutesFromMs(log.totalMs);
    }
    final activeDays = minutesByDay.entries.where((e) => e.value > 0).map((e) => e.key).toSet();
    final streak = _computeStreak(activeDays);

    final nowDay = _dayStart(DateTime.now());
    int minutesLastNDays(int n) {
      var total = 0;
      for (int i = 0; i < n; i++) {
        final d = nowDay.subtract(Duration(days: i));
        total += minutesByDay[dayKey(d)] ?? 0;
      }
      return total;
    }

    final minutes7d = minutesLastNDays(7);
    final minutes30d = minutesLastNDays(30);

    // Breakdown by skill (minutes)
    final minutesBySkill = <String, int>{};
    for (final log in history) {
      final isCustom = MissionRollupService.isCustomLog(log);
      final rolledUpId = isCustom
          ? log.questId
          : MissionRollupService.rolledUpMissionIdFor(questId: log.questId, questsById: questsById);

      final q = questsById[rolledUpId] ?? questsById[log.questId];
      String bucket;
      if (isCustom) {
        bucket = 'Custom';
      } else if (q?.skillId != null && skillsById.containsKey(q!.skillId)) {
        bucket = skillsById[q.skillId]!.title;
      } else {
        bucket = 'Unassigned';
      }
      minutesBySkill[bucket] = (minutesBySkill[bucket] ?? 0) + _minutesFromMs(log.totalMs);
    }
    final topSkills = minutesBySkill.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    final topSkillLabel = topSkills.isEmpty ? '--' : topSkills.first.key;

    // --- Chart data ---
    final Map<String, int> xpByDifficulty = {};

    String difficultyBucket(String? raw) {
      final s = (raw ?? 'Unknown').trim();
      if (s.isEmpty) return 'Unknown';
      final upper = s.toUpperCase();
      switch (upper) {
        case 'S':
        case 'A':
        case 'B':
        case 'C':
        case 'D':
          return upper;
        case 'CUSTOM':
          return 'Custom';
        case 'UNKNOWN':
          return 'Unknown';
        default:
          // Prefer calmer title-case labels for any unexpected values.
          if (s.length <= 3) return upper;
          return s[0].toUpperCase() + s.substring(1).toLowerCase();
      }
    }

    for (final log in history) {
      final d = difficultyBucket(log.difficulty);
      xpByDifficulty[d] = (xpByDifficulty[d] ?? 0) + log.earnedExp;
    }
    final sortedXpByDifficulty = xpByDifficulty.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final totalXp = sortedXpByDifficulty.fold<int>(0, (sum, e) => sum + e.value);

    const days = 14;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day).subtract(const Duration(days: days - 1));
    final dailyXp = List<int>.filled(days, 0);
    for (final log in history) {
      final d = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      final day = DateTime(d.year, d.month, d.day);
      final idx = day.difference(start).inDays;
      if (idx >= 0 && idx < days) {
        dailyXp[idx] += log.earnedExp;
      }
    }
    final maxDailyXp = dailyXp.isEmpty ? 0 : dailyXp.reduce(max);

    final Map<String, _MissionAnalytics> analytics = {};
    for (final log in history) {
      final isCustom = MissionRollupService.isCustomLog(log);
      final id = isCustom
          ? log.questId
          : MissionRollupService.rolledUpMissionIdFor(questId: log.questId, questsById: questsById);
      final existing = analytics[id];
      final entry = existing ?? _MissionAnalytics(
        id: id,
        title: MissionRollupService.rolledUpMissionTitleForLog(log: log, questsById: questsById),
      );
      entry.totalMs += log.totalMs;
      entry.sessions += 1;
      if (log.expectedMinutes != null) {
        entry.sessionsWithExpected += 1;
        entry.expectedMinutesSum += log.expectedMinutes!;
      } else {
        entry.sessionsWithoutExpected += 1;
      }
      if (log.deltaMinutes != null) {
        entry.deltaMinutesSum += log.deltaMinutes!;
      }
      entry.earnedXp += log.earnedExp;
      analytics[id] = entry;
    }

    final list = analytics.values.toList()
      ..sort((a, b) => b.totalMs.compareTo(a.totalMs));

    final report = ProgressReportService.generate(
      history: history,
      events: focusEvents,
      period: _period,
    );

    final rangeReport = _getRangeReport(
      history: history,
      events: focusEvents,
      range: _range,
    );

    final coach = FocusInsightsService.generate(
      history: history,
      events: focusEvents,
    );

    Widget exportAction({bool dense = false}) {
      return PopupMenuButton<String>(
        tooltip: 'Export',
        icon: Icon(LucideIcons.download, size: dense ? 18 : 20),
        color: AppTheme.surface2,
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'copy_summary', child: Text('Copy summary')),
          PopupMenuItem(value: 'copy_csv', child: Text('Copy CSV (range buckets)')),
          PopupMenuDivider(),
          PopupMenuItem(value: 'snapshot_png', child: Text('Save snapshot image (PNG)')),
        ],
        onSelected: (value) {
          switch (value) {
            case 'copy_summary':
              final text = _buildSummaryText(rr: rangeReport, progress: report);
              _copyToClipboard(context, text, toastLabel: 'Summary copied');
              break;
            case 'copy_csv':
              final csv = _buildRangeReportCsv(rangeReport);
              _copyToClipboard(context, csv, toastLabel: 'CSV copied');
              break;
            case 'snapshot_png':
              _showSnapshotDialog(context, rangeReport);
              break;
          }
        },
      );
    }

    final body = PageEntrance(
      child: list.isEmpty
          ? _emptyState(context)
          : ListView.builder(
              padding: widget.embed ? EdgeInsets.zero : const EdgeInsets.all(16),
              itemCount: list.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.embed) ...[
                        Align(
                          alignment: Alignment.centerRight,
                          child: exportAction(dense: true),
                        ),
                        const SizedBox(height: 10),
                      ],
                      _buildProgressReport(report),
                      const SizedBox(height: 16),
                      _buildCoachCards(coach),
                      const SizedBox(height: 16),
                      _buildCoach(coach),
                      const SizedBox(height: 16),
                      _buildRangeKpis(rangeReport),
                      const SizedBox(height: 16),
                      CyberCard(
                        padding: AppTheme.cardPaddingStandard,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Overview',
                              style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                _statChip('Sessions', '$totalSessions'),
                                _statChip('Total time', _formatDuration(totalTimeMs)),
                                _statChip('Minutes', '$totalMinutes'),
                                _statChip('7d minutes', '$minutes7d'),
                                _statChip('30d minutes', '$minutes30d'),
                                _statChip('Current streak', '${streak.current}d'),
                                _statChip('Best streak', '${streak.best}d'),
                                _statChip('Top skill', topSkillLabel),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      _buildWellbeingCard(
                        context,
                        wellbeing: wellbeing,
                        fatigue: fatigue,
                        maxFatigue: maxFatigue,
                      ),
                      const SizedBox(height: 16),

                      _buildBodyMindDomainPanel(rangeReport, history, questsById, habits, principles, principleEvents),
                      const SizedBox(height: 16),

                      _buildWorkoutSummaryPanel(rangeReport, workout),
                      const SizedBox(height: 16),

                      _buildStrengthRadarPanel(
                        rr: rangeReport,
                        history: history,
                        questsById: questsById,
                        skillsById: skillsById,
                      ),
                      const SizedBox(height: 16),

                      _buildFallingBehindPanel(
                        rr: rangeReport,
                        history: history,
                        questsById: questsById,
                        skillsById: skillsById,
                      ),
                      const SizedBox(height: 16),

                      CyberCard(
                        padding: AppTheme.cardPaddingStandard,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'By skill (time)',
                              style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 10),
                            if (topSkills.isEmpty)
                              const Text('No data yet.', style: TextStyle(color: AppTheme.textSecondary))
                            else
                              ...topSkills.take(6).map((e) {
                                final pct = topSkills.first.value <= 0 ? 0.0 : (e.value / topSkills.fold<int>(0, (s, x) => s + x.value));
                                final bar = pct.isNaN ? 0.0 : pct.clamp(0.0, 1.0);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10.0),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              e.key,
                                              style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Text('${e.value}m', style: const TextStyle(color: AppTheme.textSecondary)),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          value: bar,
                                          minHeight: 8,
                                          backgroundColor: AppTheme.background,
                                          valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.primary),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      CyberCard(
                        padding: AppTheme.cardPaddingStandard,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Visuals',
                              style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 12),
                            CyberCard(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      const Expanded(
                                        child: Text(
                                          'Streak timeline (last 28 days)',
                                          style: TextStyle(
                                            color: AppTheme.textPrimary,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        'Now: ${streak.current}d • Best: ${streak.best}d',
                                        style: TextStyle(
                                          color: AppTheme.textSecondary.withValues(alpha: 0.95),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  StreakTimelineStrip(
                                    minutesByDay: minutesByDay,
                                    days: 28,
                                  ),
                                  const SizedBox(height: 10),
                                  Text(
                                    'Shading = focus minutes per day (0, 1–24, 25–59, 60+).',
                                    style: TextStyle(
                                      color: AppTheme.textSecondary.withValues(alpha: 0.95),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final wide = constraints.maxWidth >= 900;

                                final pie = _buildXpPie(totalXp, sortedXpByDifficulty);
                                final line = _buildDailyXpLine(days, start, dailyXp, maxDailyXp);

                                if (!wide) {
                                  return Column(
                                    children: [
                                      pie,
                                      const SizedBox(height: 16),
                                      line,
                                    ],
                                  );
                                }

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: pie),
                                    const SizedBox(width: 16),
                                    Expanded(child: line),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'More graphs',
                              style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                            ),
                          ),
                          _buildRangeChips(),
                        ],
                      ),
                      const SizedBox(height: 12),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 900;

                          final discipline = _buildDisciplineBar(rangeReport);
                          final sessions = _buildSessionsTrend(rangeReport);
                          final avgLen = _buildAvgSessionLengthTrend(rangeReport);
                          final hist = _buildSessionLengthHistogram(rangeReport);
                          final ratio = _buildMissionsVsCustomRatioPie(rangeReport, history);
                          final starts = _buildSessionStartTimeDistribution(rangeReport, history);
                          final breaks = _buildBreakPauseStacked(rangeReport);

                          if (!wide) {
                            return Column(
                              children: [
                                discipline,
                                const SizedBox(height: 16),
                                sessions,
                                const SizedBox(height: 16),
                                avgLen,
                                const SizedBox(height: 16),
                                hist,
                                const SizedBox(height: 16),
                                ratio,
                                const SizedBox(height: 16),
                                starts,
                                const SizedBox(height: 16),
                                breaks,
                              ],
                            );
                          }

                          return Column(
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: discipline),
                                  const SizedBox(width: 16),
                                  Expanded(child: sessions),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: avgLen),
                                  const SizedBox(width: 16),
                                  Expanded(child: hist),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: ratio),
                                  const SizedBox(width: 16),
                                  Expanded(child: starts),
                                ],
                              ),
                              const SizedBox(height: 16),
                              breaks,
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                    ],
                  );
                }

                final entry = list[index - 1];
                final expected = entry.avgExpectedMinutes;
                final delta = entry.avgDeltaMinutes;

                final bool hasExpected = entry.sessionsWithExpected > 0;
                final deltaLabel = !hasExpected
                  ? 'No expected length'
                  : delta == 0
                    ? 'On time'
                    : delta > 0
                      ? '${delta}m faster'
                      : '${delta.abs()}m over';
                final deltaColor = !hasExpected
                  ? AppTheme.textSecondary
                  : delta == 0
                    ? AppTheme.textSecondary
                    : delta > 0
                      ? Colors.greenAccent
                      : Colors.redAccent;

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: CyberCard(
                    padding: AppTheme.cardPaddingStandard,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry.title,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            _statChip('Sessions', '${entry.sessions}'),
                            _statChip('Time', _formatDuration(entry.totalMs)),
                            _statChip('Points', '${entry.earnedXp}'),
                            _statChip('With expected', '${entry.sessionsWithExpected}'),
                            _statChip('No expected', '${entry.sessionsWithoutExpected}'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              expected == 0 ? 'Expected: --' : 'Expected (avg): ${expected}m',
                              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                            ),
                            Text(
                              deltaLabel,
                              style: TextStyle(color: deltaColor, fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );

    if (widget.embed) return body;

    return Scaffold(
      appBar: PremiumAppBar(
        icon: LucideIcons.lineChart,
        title: 'Analytics',
        subtitle: 'Trends, deltas, and highlights',
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          tooltip: 'Back',
          onPressed: () => context.go('/'),
        ),
        actions: [
          exportAction(),
          const AiInboxBellAction(),
        ],
      ),
      body: body,
    );
  }

  Widget _buildProgressReport(ProgressReport report) {
    final current = report.current;
    final previous = report.previous;

    String periodLabel(ReportPeriod p) {
      switch (p) {
        case ReportPeriod.day:
          return 'Daily';
        case ReportPeriod.week:
          return 'Weekly';
        case ReportPeriod.month:
          return 'Monthly';
        case ReportPeriod.year:
          return 'Yearly';
      }
    }

    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Progress report',
                  style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<ReportPeriod>(
                    value: _period,
                    dropdownColor: AppTheme.background,
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                    iconEnabledColor: AppTheme.textSecondary,
                    items: ReportPeriod.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(periodLabel(p)),
                          ),
                        )
                        .toList(),
                    onChanged: (next) {
                      if (next == null || next == _period) return;
                      setState(() => _period = next);
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'This ${_periodNoun(_period)} vs previous ${_periodNoun(_period)} • includes pauses, abandons, and breaks.',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _deltaChip('Focus (min)', current.focusMinutes, previous.focusMinutes),
              _deltaChip('Sessions', current.sessions, previous.sessions),
              _deltaChip('Points', current.earnedXp, previous.earnedXp),
              _deltaChip('Pauses', current.pauses, previous.pauses),
              _deltaChip('Abandons', current.abandons, previous.abandons),
              _deltaChip('Break offers', current.breakOffers + current.breakIssued, previous.breakOffers + previous.breakIssued),
              _deltaChip('Taken', current.breakTaken, previous.breakTaken),
              _deltaChip('Skipped', current.breakSkipped, previous.breakSkipped),
              _deltaChip('Bonus', current.bonusXp, previous.bonusXp),
            ],
          ),
          const SizedBox(height: 16),
          _buildFocusTrend(report),
          const SizedBox(height: 14),
          _buildInsights(report.insights),
        ],
      ),
    );
  }

  Widget _buildCoach(FocusInsights insights) {
    Color burnoutColor(int score) {
      if (score <= 35) return Colors.greenAccent;
      if (score <= 65) return Colors.amberAccent;
      return Colors.redAccent;
    }

    String weekdayLabel(int idx) {
      const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      if (idx < 0 || idx >= labels.length) return '--';
      return labels[idx];
    }

    String bestWindowLabel() {
      if (insights.bestHour == null) return '--';
      final h = insights.bestHour!;
      String fmt(int hour24) {
        final suffix = hour24 >= 12 ? 'pm' : 'am';
        final twelve = hour24 % 12 == 0 ? 12 : hour24 % 12;
        return '$twelve$suffix';
      }

      return '${fmt(h)}–${fmt((h + 1) % 24)}';
    }

    final bestDay = insights.bestWeekday == null ? '--' : weekdayLabel(insights.bestWeekday!);

    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Coach report',
            style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'A blend of motivation + KPI signals (last 28 days).',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('Best day', bestDay),
              _statChip('Best hour', bestWindowLabel()),
              _statChip('Motivation', '${insights.motivationScore}/100'),
              _statChip('Productivity', '${insights.productivityScore}/100'),
              _statChip('Burnout risk', '${insights.burnoutRiskScore}/100'),
            ],
          ),
          const SizedBox(height: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Scores', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              const SizedBox(height: 8),
              _scoreRow('Motivation', insights.motivationScore, AppTheme.primary),
              const SizedBox(height: 10),
              _scoreRow('Productivity', insights.productivityScore, AppTheme.primary),
              const SizedBox(height: 10),
              _scoreRow('Burnout risk', insights.burnoutRiskScore, burnoutColor(insights.burnoutRiskScore)),
            ],
          ),
          const SizedBox(height: 16),
          _buildHeatmap(insights),
          const SizedBox(height: 14),
          if (insights.highlights.isNotEmpty) ...[
            const Text('Highlights', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...insights.highlights.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(color: AppTheme.textSecondary)),
                    Expanded(child: Text(t, style: const TextStyle(color: AppTheme.textPrimary, height: 1.3))),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (insights.recommendations.isNotEmpty) ...[
            const Text('Recommendations', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            ...insights.recommendations.map(
              (t) => Padding(
                padding: const EdgeInsets.only(bottom: 6.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('•  ', style: TextStyle(color: AppTheme.textSecondary)),
                    Expanded(child: Text(t, style: const TextStyle(color: AppTheme.textPrimary, height: 1.3))),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _scoreRow(String label, int score, Color color) {
    return Row(
      children: [
        SizedBox(
          width: 92,
          child: Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        ),
        Expanded(
          child: CyberProgress(
            value: score.toDouble(),
            progressColor: color,
            backgroundColor: AppTheme.background,
            height: 10,
          ),
        ),
        const SizedBox(width: 10),
        Text(
          '$score',
          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 12),
        ),
      ],
    );
  }

  Widget _buildHeatmap(FocusInsights insights) {
    const labels = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final maxCell = max(1, insights.heatmapMaxCellMinutes);

    Color cellColor(int minutes) {
      if (minutes <= 0) return AppTheme.background;
      final t = (minutes / maxCell).clamp(0.0, 1.0);
      final opacity = (0.10 + 0.75 * t).clamp(0.0, 0.85);
      return AppTheme.primary.withValues(alpha: opacity);
    }

    Widget hourTick(String label) {
      return SizedBox(
        width: 18,
        child: Center(
          child: Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 9)),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Focus heatmap (weekday × hour)', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const SizedBox(width: 34),
                  hourTick('0'),
                  const SizedBox(width: 90),
                  hourTick('6'),
                  const SizedBox(width: 90),
                  hourTick('12'),
                  const SizedBox(width: 90),
                  hourTick('18'),
                ],
              ),
              const SizedBox(height: 6),
              ...List.generate(7, (wd) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6.0),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 34,
                        child: Text(labels[wd], style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10)),
                      ),
                      ...List.generate(24, (h) {
                        final m = insights.heatmapMinutes[wd][h];
                        return Container(
                          width: 14,
                          height: 14,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: cellColor(m),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.6), width: 0.6),
                          ),
                        );
                      }),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Darker = more focus minutes. Max cell: ${insights.heatmapMaxCellMinutes}m',
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
        ),
      ],
    );
  }

  String _periodNoun(ReportPeriod p) {
    switch (p) {
      case ReportPeriod.day:
        return 'day';
      case ReportPeriod.week:
        return 'week';
      case ReportPeriod.month:
        return 'month';
      case ReportPeriod.year:
        return 'year';
    }
  }

  Widget _deltaChip(String label, int current, int previous) {
    final diff = current - previous;
    final pct = (diff / max(1, previous)) * 100;

    final up = diff > 0;
    final flat = diff == 0;
    final color = flat
        ? AppTheme.textSecondary
        : up
            ? Colors.greenAccent
            : Colors.redAccent;

    final arrow = flat
        ? '•'
        : up
            ? '▲'
            : '▼';

    final suffix = flat
        ? '0%'
        : '${pct.abs().toStringAsFixed(pct.abs() >= 10 ? 0 : 1)}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10)),
          const SizedBox(height: 2),
          Text(
            '$current',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            '$arrow ${diff.abs()} • $suffix',
            style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Widget _buildFocusTrend(ProgressReport report) {
    if (report.buckets.isEmpty) {
      return const SizedBox.shrink();
    }

    final buckets = report.buckets;
    final spots = <FlSpot>[];
    int maxY = 0;
    for (int i = 0; i < buckets.length; i++) {
      final y = buckets[i].focusMinutes;
      maxY = max(maxY, y);
      spots.add(FlSpot(i.toDouble(), y.toDouble()));
    }

    String xLabel(int i) {
      if (i < 0 || i >= buckets.length) return '';
      final d = buckets[i].start;
      switch (report.period) {
        case ReportPeriod.day:
          return '${d.month}/${d.day}';
        case ReportPeriod.week:
          return '${d.month}/${d.day}';
        case ReportPeriod.month:
          return '${d.month}/${d.year % 100}';
        case ReportPeriod.year:
          return '${d.year}';
      }
    }

    return SizedBox(
      height: 240,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Focus trend', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 10),
          Expanded(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (buckets.length - 1).toDouble(),
                minY: 0,
                maxY: max(1, maxY).toDouble(),
                gridData: FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: true, border: Border.all(color: AppTheme.borderColor)),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      interval: max(1, (maxY / 3).floor()).toDouble(),
                      getTitlesWidget: (value, meta) {
                        return Text(
                          value.toInt().toString(),
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: report.period == ReportPeriod.year
                          ? 1
                          : report.period == ReportPeriod.month
                              ? 2
                              : 3,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= buckets.length) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            xLabel(idx),
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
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
        ],
      ),
    );
  }

  Widget _buildInsights(List<String> insights) {
    if (insights.isEmpty) {
      return const Text('No insights yet — do a few sessions and I\'ll start spotting patterns.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Smart insights', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ...insights.map(
          (t) => Padding(
            padding: const EdgeInsets.only(bottom: 6.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('•  ', style: TextStyle(color: AppTheme.textSecondary)),
                Expanded(
                  child: Text(t, style: const TextStyle(color: AppTheme.textPrimary, height: 1.3)),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildXpPie(int totalXp, List<MapEntry<String, int>> data) {
    if (totalXp <= 0 || data.isEmpty) {
      return const SizedBox(
        height: 240,
        child: Center(
          child: Text('No points data yet.', style: TextStyle(color: AppTheme.textSecondary)),
        ),
      );
    }

    Color colorFor(String d) {
      switch (d) {
        case 'CUSTOM':
          return Colors.pinkAccent;
        case 'S':
          return Colors.redAccent;
        case 'A':
          return Colors.orangeAccent;
        case 'B':
          return Colors.amberAccent;
        case 'C':
          return Colors.greenAccent;
        case 'D':
          return Colors.lightBlueAccent;
        default:
          return Colors.purpleAccent;
      }
    }

    final sections = <PieChartSectionData>[];
    for (final e in data) {
      final pct = (e.value / totalXp) * 100;
      // Hide tiny labels for readability
      final showTitle = pct >= 7;
      sections.add(
        PieChartSectionData(
          value: e.value.toDouble(),
          color: colorFor(e.key),
          title: showTitle ? '${e.key}\n${pct.toStringAsFixed(0)}%' : '',
          radius: 68,
          titleStyle: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.w800,
            fontSize: 11,
          ),
        ),
      );
    }

    return SizedBox(
      height: 260,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Points by difficulty', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 10),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: PieChart(
                    PieChartData(
                      sections: sections,
                      sectionsSpace: 2,
                      centerSpaceRadius: 34,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 170,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ...data.take(6).map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(bottom: 8.0),
                          child: Row(
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: colorFor(e.key),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  e.key,
                                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                ),
                              ),
                              Text(
                                '${e.value}',
                                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDailyXpLine(int days, DateTime start, List<int> dailyXp, int maxDailyXp) {
    final spots = <FlSpot>[];
    for (int i = 0; i < days; i++) {
      spots.add(FlSpot(i.toDouble(), dailyXp[i].toDouble()));
    }

    return SizedBox(
      height: 260,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Daily points (last 14 days)', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 10),
          Expanded(
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: (days - 1).toDouble(),
                minY: 0,
                maxY: max(1, maxDailyXp).toDouble(),
                gridData: FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: true, border: Border.all(color: AppTheme.borderColor)),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 36,
                      interval: max(1, (maxDailyXp / 3).floor()).toDouble(),
                      getTitlesWidget: (value, meta) {
                        return Text(
                          value.toInt().toString(),
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 3,
                      getTitlesWidget: (value, meta) {
                        final idx = value.toInt();
                        if (idx < 0 || idx >= days) return const SizedBox.shrink();
                        final d = start.add(Duration(days: idx));
                        return Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Text(
                            '${d.month}/${d.day}',
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 10),
                          ),
                        );
                      },
                    ),
                  ),
                ),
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
        ],
      ),
    );
  }

  Widget _statChip(String label, String value) {
    return StatChip(label: label, value: value);
  }
}

class _RangeReport {
  final AnalyticsRange range;
  final ReportPeriod period;
  final List<ReportBucket> buckets;

  /// Histogram counts for `_sessionLengthBinLabels`.
  final List<int> sessionLengthBins;

  const _RangeReport({
    required this.range,
    required this.period,
    required this.buckets,
    required this.sessionLengthBins,
  });
}

class _MissionAnalytics {
  final String id;
  final String title;
  int totalMs = 0;
  int sessions = 0;
  int sessionsWithExpected = 0;
  int sessionsWithoutExpected = 0;
  int expectedMinutesSum = 0;
  int deltaMinutesSum = 0;
  int earnedXp = 0;

  int get avgExpectedMinutes {
    if (sessionsWithExpected <= 0) return 0;
    return (expectedMinutesSum / sessionsWithExpected).round();
  }

  int get avgDeltaMinutes {
    if (sessionsWithExpected <= 0) return 0;
    return (deltaMinutesSum / sessionsWithExpected).round();
  }

  _MissionAnalytics({required this.id, required this.title});
}

class _BodyMindBucketAgg {
  int bodyMinutes = 0;
  int mindMinutes = 0;
  int otherMinutes = 0;

  // Weighted score used for Body/Mind percentage (missions + habits + doctrine).
  int bodyScore = 0;
  int mindScore = 0;
  int otherScore = 0;

  int bodySessions = 0;
  int mindSessions = 0;
  int otherSessions = 0;

  int bodyXp = 0;
  int mindXp = 0;
  int otherXp = 0;
}

class _BodyMindTotals {
  final int bodyMinutes;
  final int mindMinutes;
  final int otherMinutes;
  final int bodyScore;
  final int mindScore;
  final int otherScore;
  final int bodySessions;
  final int mindSessions;
  final int otherSessions;
  final int bodyXp;
  final int mindXp;
  final int otherXp;

  int get totalMinutes => bodyMinutes + mindMinutes + otherMinutes;
  int get totalScore => bodyScore + mindScore + otherScore;
  int get totalSessions => bodySessions + mindSessions + otherSessions;
  int get totalXp => bodyXp + mindXp + otherXp;

  const _BodyMindTotals({
    required this.bodyMinutes,
    required this.mindMinutes,
    required this.otherMinutes,
    required this.bodyScore,
    required this.mindScore,
    required this.otherScore,
    required this.bodySessions,
    required this.mindSessions,
    required this.otherSessions,
    required this.bodyXp,
    required this.mindXp,
    required this.otherXp,
  });

  static const zero = _BodyMindTotals(
    bodyMinutes: 0,
    mindMinutes: 0,
    otherMinutes: 0,
    bodyScore: 0,
    mindScore: 0,
    otherScore: 0,
    bodySessions: 0,
    mindSessions: 0,
    otherSessions: 0,
    bodyXp: 0,
    mindXp: 0,
    otherXp: 0,
  );

  factory _BodyMindTotals.fromBuckets(List<_BodyMindBucketAgg> buckets) {
    var bodyMinutes = 0;
    var mindMinutes = 0;
    var otherMinutes = 0;
    var bodyScore = 0;
    var mindScore = 0;
    var otherScore = 0;
    var bodySessions = 0;
    var mindSessions = 0;
    var otherSessions = 0;
    var bodyXp = 0;
    var mindXp = 0;
    var otherXp = 0;
    for (final b in buckets) {
      bodyMinutes += b.bodyMinutes;
      mindMinutes += b.mindMinutes;
      otherMinutes += b.otherMinutes;
      bodyScore += b.bodyScore;
      mindScore += b.mindScore;
      otherScore += b.otherScore;
      bodySessions += b.bodySessions;
      mindSessions += b.mindSessions;
      otherSessions += b.otherSessions;
      bodyXp += b.bodyXp;
      mindXp += b.mindXp;
      otherXp += b.otherXp;
    }
    return _BodyMindTotals(
      bodyMinutes: bodyMinutes,
      mindMinutes: mindMinutes,
      otherMinutes: otherMinutes,
      bodyScore: bodyScore,
      mindScore: mindScore,
      otherScore: otherScore,
      bodySessions: bodySessions,
      mindSessions: mindSessions,
      otherSessions: otherSessions,
      bodyXp: bodyXp,
      mindXp: mindXp,
      otherXp: otherXp,
    );
  }
}

class _BodyMindDomainReport {
  final List<_BodyMindBucketAgg> buckets;
  final _BodyMindTotals totals;

  const _BodyMindDomainReport({
    required this.buckets,
    required this.totals,
  });
}
