import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../models/focus_session.dart';
import '../models/quest.dart';
import '../services/mission_details_service.dart';
import '../services/mission_summary_service.dart';
import 'cyber_card.dart';
import 'kpi_tile.dart';

Future<void> showMissionDetailsPanel(
  BuildContext context, {
  required Quest quest,
  required List<FocusSessionLogEntry> history,
  required Map<String, Quest> questsById,
  required bool rollupSubMissions,
  String? skillName,
}) async {
  final media = MediaQuery.of(context);
  final wide = media.size.width >= 720;

  if (wide) {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
        final maxH = (availableH * 0.90).clamp(420.0, 820.0).toDouble();

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 640, maxHeight: maxH),
            child: _MissionDetailsSurface(
              quest: quest,
              history: history,
              questsById: questsById,
              rollupSubMissions: rollupSubMissions,
              skillName: skillName,
              onClose: () => Navigator.of(dialogContext).pop(),
              showHandle: false,
            ),
          ),
        );
      },
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: _MissionDetailsSurface(
          quest: quest,
          history: history,
          questsById: questsById,
          rollupSubMissions: rollupSubMissions,
          skillName: skillName,
          onClose: () => Navigator.of(sheetContext).pop(),
          showHandle: true,
        ),
      );
    },
  );
}

class _MissionDetailsSurface extends StatelessWidget {
  final Quest quest;
  final List<FocusSessionLogEntry> history;
  final Map<String, Quest> questsById;
  final bool rollupSubMissions;
  final String? skillName;

  final VoidCallback onClose;
  final bool showHandle;

  const _MissionDetailsSurface({
    required this.quest,
    required this.history,
    required this.questsById,
    required this.rollupSubMissions,
    required this.skillName,
    required this.onClose,
    required this.showHandle,
  });

  @override
  Widget build(BuildContext context) {
    final stats = MissionDetailsService.compute(
      quest: quest,
      history: history,
      questsById: questsById,
      rollupSubMissions: rollupSubMissions,
      bestLookbackDays: 30,
    );

    Future<void> copySummary() async {
      final text = MissionSummaryService.build(
        quest: quest,
        stats: stats,
        rollupSubMissions: rollupSubMissions,
        skillName: skillName,
      );

      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      messenger?.hideCurrentSnackBar();
      messenger?.showSnackBar(
        const SnackBar(
          content: Text('Mission summary copied to clipboard.'),
          duration: Duration(seconds: 2),
        ),
      );
    }

    final media = MediaQuery.of(context);
    final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
    final maxBodyH = (availableH * 0.74).clamp(300.0, 740.0).toDouble();

    Widget headerChip(String label, {Color? bg, Color? fg}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: (bg ?? AppTheme.textSecondary.withValues(alpha: 0.12)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
        ),
        child: Text(
          label,
          style: TextStyle(color: fg ?? AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      );
    }

    final surface = Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: showHandle ? const BorderRadius.vertical(top: Radius.circular(18)) : BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHandle) ...[
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppTheme.borderColor,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              const Icon(LucideIcons.scrollText, color: AppTheme.primary, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  quest.title,
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 10),
              if (rollupSubMissions) headerChip('Includes sub-missions'),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Copy summary',
                onPressed: copySummary,
                icon: const Icon(LucideIcons.copy, color: AppTheme.textSecondary, size: 18),
                visualDensity: VisualDensity.compact,
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxBodyH),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: KpiTile(
                          label: 'Last 7 days focus',
                          value: '${stats.last7DaysMinutes} min',
                          subtitle: 'Total focus minutes logged for this mission',
                          icon: LucideIcons.timer,
                          help: 'Counts completed focus sessions that started in the last 7 days.',
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: KpiTile(
                          label: 'Last 7 days sessions',
                          value: stats.last7DaysSessions.toString(),
                          subtitle: 'Completed sessions started in the last 7 days',
                          icon: LucideIcons.listChecks,
                          help: 'A “session” is an entry in your focus history. Sub-missions are included when this is a parent mission.',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.sparkles, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Best patterns (30d)',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            headerChip('${stats.lookbackMinutes} min'),
                            const SizedBox(width: 8),
                            headerChip('${stats.lookbackSessions} sessions'),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _MiniStatRow(
                                icon: LucideIcons.clock,
                                label: 'Best hour',
                                value: stats.bestHourLabel,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _MiniStatRow(
                                icon: LucideIcons.calendar,
                                label: 'Best day',
                                value: stats.bestWeekdayLabel,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Tip: “best” is the hour/day with the most total focus minutes in the last 30 days.',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    if (!showHandle) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.14),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: surface,
      );
    }

    return surface;
  }
}

class _MiniStatRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _MiniStatRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Icon(icon, size: 16, color: AppTheme.textSecondary),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontWeight: FontWeight.w700),
          ),
        ),
        Text(
          value,
          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}
