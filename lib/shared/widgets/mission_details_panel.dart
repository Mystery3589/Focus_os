import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../models/focus_session.dart';
import '../models/quest.dart';
import '../providers/device_identity_provider.dart';
import '../providers/user_provider.dart';
import '../services/haptics_service.dart';
import '../services/mission_action_resolver.dart';
import '../services/mission_details_service.dart';
import '../services/mission_summary_service.dart';
import 'app_toast.dart';
import 'cyber_card.dart';
import 'mission_dialog.dart';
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

class _MissionDetailsSurface extends ConsumerWidget {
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

  static int _roundedMinutesFromMs(int ms) {
    if (ms <= 0) return 0;
    return (ms + 30000) ~/ 60000;
  }

  static String _dateYmd(int? ms) {
    if (ms == null) return '—';
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    String two(int n) => n.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)}';
  }

  static String _frequencyLabel(String? frequency) {
    final f = (frequency ?? '').trim().toLowerCase();
    return switch (f) {
      'daily' => 'Daily',
      'weekly' => 'Weekly',
      'monthly' => 'Monthly',
      'yearly' => 'Yearly',
      'none' => 'One-time',
      '' => 'One-time',
      _ => frequency!,
    };
  }

  static int _baseXpPerMinute(String difficulty) {
    switch (difficulty.toUpperCase()) {
      case 'S':
        return 12;
      case 'A':
        return 10;
      case 'B':
        return 8;
      case 'C':
        return 6;
      case 'D':
        return 4;
      default:
        return 5;
    }
  }

  static int _estimateXp(String difficulty, int expectedMinutes) {
    final safeMinutes = expectedMinutes <= 0 ? 1 : expectedMinutes;
    return _baseXpPerMinute(difficulty) * safeMinutes;
  }

  static List<int> _lastNDaysMinutes({
    required Quest quest,
    required List<FocusSessionLogEntry> history,
    required Map<String, Quest> questsById,
    required bool rollupSubMissions,
    required int days,
    DateTime? now,
  }) {
    final n = now ?? DateTime.now();
    final endDay = DateTime(n.year, n.month, n.day);
    final startDay = endDay.subtract(Duration(days: days - 1));
    final out = List<int>.filled(days, 0);

    bool isRelevant(FocusSessionLogEntry log) {
      // Match MissionDetailsService filtering for custom logs.
      if (log.questId.startsWith('custom-') || (log.difficulty ?? '').toUpperCase() == 'CUSTOM') return false;
      final id = rollupSubMissions
          ? (questsById[log.questId]?.parentQuestId != null && questsById.containsKey(questsById[log.questId]!.parentQuestId)
              ? questsById[log.questId]!.parentQuestId!
              : log.questId)
          : log.questId;
      return id == quest.id;
    }

    for (final log in history) {
      if (!isRelevant(log)) continue;
      final started = DateTime.fromMillisecondsSinceEpoch(log.startedAt);
      final d = DateTime(started.year, started.month, started.day);
      if (d.isBefore(startDay) || d.isAfter(endDay)) continue;
      final idx = d.difference(startDay).inDays;
      if (idx < 0 || idx >= out.length) continue;
      out[idx] += _roundedMinutesFromMs(log.totalMs);
    }

    return out;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = MissionDetailsService.compute(
      quest: quest,
      history: history,
      questsById: questsById,
      rollupSubMissions: rollupSubMissions,
      bestLookbackDays: 30,
    );

    final focus = ref.watch(userProvider.select((s) => s.focus));
    final openSessions = focus.openSessions;

    final deviceId = ref.watch(deviceIdentityProvider).valueOrNull?.id;
    final sessionForQuest = openSessions.cast<FocusOpenSession?>().firstWhere(
      (s) => s != null && s.questId == quest.id,
      orElse: () => null,
    );
    final blockingSession = openSessions.cast<FocusOpenSession?>().firstWhere(
      (s) => s != null && s.status != 'abandoned' && s.questId != quest.id,
      orElse: () => null,
    );

    final hasChildrenAnywhere = questsById.values.any((q) => q.parentQuestId == quest.id);
    final allowStart = !hasChildrenAnywhere;

    final primaryCta = MissionActionResolver.primaryCta(
      quest: quest,
      allowStart: allowStart,
      myDeviceId: deviceId,
      sessionForQuest: sessionForQuest,
      blockingSession: blockingSession,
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
      AppToast.show(
        context,
        message: 'Mission summary copied to clipboard.',
        duration: const Duration(seconds: 2),
      );
    }

    Future<void> confirmCompleteWithoutStarting() async {
      final res = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text(
            'Complete Mission',
            style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'Mark “${quest.title}” as completed without starting a focus session?',
            style: const TextStyle(color: AppTheme.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
              ),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Complete'),
            ),
          ],
        ),
      );

      if (res != true) return;
      if (!context.mounted) return;

      final ok = ref.read(userProvider.notifier).completeQuestWithoutStarting(quest.id);
      if (!ok) {
        AppToast.show(
          context,
          message: 'Can\'t complete while this mission is running/paused.',
          duration: const Duration(seconds: 3),
        );
        return;
      }

      if (!context.mounted) return;
      AppToast.show(
        context,
        message: 'Completed “${quest.title}”.',
        duration: const Duration(seconds: 3),
      );
      onClose();
    }

    final media = MediaQuery.of(context);
    final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
    final maxBodyH = (availableH * 0.74).clamp(300.0, 740.0).toDouble();

    final expectedMinutes = quest.expectedMinutes;
    final expectedXp = expectedMinutes == null ? null : _estimateXp(quest.difficulty, expectedMinutes);

    final children = questsById.values
        .where((q) => q.parentQuestId == quest.id)
        .toList(growable: false);
    children.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));

    final timeline = _lastNDaysMinutes(
      quest: quest,
      history: history,
      questsById: questsById,
      rollupSubMissions: rollupSubMissions,
      days: 14,
    );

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

          // Primary action hub controls.
          Row(
            children: [
              Expanded(
                child: Tooltip(
                  message: primaryCta.enabled ? '' : (primaryCta.disabledReason ?? 'Unavailable'),
                  child: ElevatedButton.icon(
                    onPressed: !primaryCta.enabled
                        ? null
                        : () {
                            switch (primaryCta.kind) {
                              case MissionPrimaryCtaKind.disabled:
                                return;
                              case MissionPrimaryCtaKind.openBlockingMission:
                                final id = primaryCta.blockingQuestId;
                                if (id != null) {
                                  context.go('/focus?missionId=$id');
                                  onClose();
                                }
                                return;
                              case MissionPrimaryCtaKind.takeoverAndOpenFocus:
                                final sid = primaryCta.sessionId;
                                if (sid != null) {
                                  unawaited(ref.read(userProvider.notifier).continueOpenSessionOnThisDevice(sid));
                                }
                                context.go('/focus?missionId=${quest.id}');
                                onClose();
                                return;
                              case MissionPrimaryCtaKind.openFocus:
                                context.go('/focus?missionId=${quest.id}');
                                onClose();
                                return;
                              case MissionPrimaryCtaKind.startOrResumeAndOpenFocus:
                                final focusSettings = ref.read(userProvider).focus.settings;
                                ref.read(userProvider.notifier).updateFocusSettings(
                                      focusSettings.copyWith(mode: 'stopwatch'),
                                    );
                                unawaited(HapticsService.playStart(enabled: ref.read(userProvider).ui.hapticsEnabled));
                                final ok = ref.read(userProvider.notifier).startFocus(quest.id);
                                if (!ok) {
                                  AppToast.show(
                                    context,
                                    message: 'You already have a paused/running mission.',
                                    duration: const Duration(seconds: 3),
                                  );
                                  if (blockingSession != null) {
                                    context.go('/focus?missionId=${blockingSession.questId}');
                                    onClose();
                                  }
                                  return;
                                }
                                context.go('/focus?missionId=${quest.id}');
                                onClose();
                                return;
                            }
                          },
                    icon: Icon(primaryCta.icon, size: 18),
                    label: Text(primaryCta.label, style: const TextStyle(fontWeight: FontWeight.w900)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton.icon(
                onPressed: () => showMissionDialog(context, ref, quest: quest),
                icon: const Icon(LucideIcons.edit, size: 16),
                label: const Text('Edit'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              OutlinedButton.icon(
                onPressed: children.isEmpty ? () => showMissionDialog(context, ref, parentQuestId: quest.id) : null,
                icon: const Icon(LucideIcons.plusCircle, size: 16),
                label: const Text('Add sub-mission'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
              ),
              OutlinedButton.icon(
                onPressed: confirmCompleteWithoutStarting,
                icon: const Icon(LucideIcons.checkCircle2, size: 16),
                label: const Text('Complete (no focus)'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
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
                            const Icon(LucideIcons.calendar, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Schedule',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            headerChip(_frequencyLabel(quest.frequency)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _MiniStatRow(
                          icon: LucideIcons.playCircle,
                          label: 'Start date',
                          value: _dateYmd(quest.startDateMs),
                        ),
                        const SizedBox(height: 8),
                        _MiniStatRow(
                          icon: LucideIcons.calendarClock,
                          label: 'Due date',
                          value: _dateYmd(quest.dueDateMs),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.gift, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Rewards & effort',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (expectedMinutes != null) headerChip('$expectedMinutes min'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _MiniStatRow(
                          icon: LucideIcons.flame,
                          label: 'Priority',
                          value: quest.priority,
                        ),
                        const SizedBox(height: 8),
                        _MiniStatRow(
                          icon: LucideIcons.swords,
                          label: 'Difficulty',
                          value: quest.difficulty,
                        ),
                        if (expectedXp != null) ...[
                          const SizedBox(height: 8),
                          _MiniStatRow(
                            icon: LucideIcons.sparkles,
                            label: 'Estimated XP',
                            value: expectedXp.toString(),
                          ),
                        ],
                      ],
                    ),
                  ),

                  if (quest.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 12),
                    CyberCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(LucideIcons.stickyNote, color: AppTheme.primary, size: 18),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Notes',
                                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                                ),
                              ),
                              TextButton(
                                onPressed: () => showMissionDialog(context, ref, quest: quest),
                                child: const Text('Edit', style: TextStyle(color: AppTheme.textSecondary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Text(
                            quest.description.trim(),
                            style: const TextStyle(color: AppTheme.textPrimary, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (quest.workoutPlan != null && quest.workoutPlan!.exercises.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    CyberCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(LucideIcons.dumbbell, color: AppTheme.primary, size: 18),
                              const SizedBox(width: 10),
                              const Expanded(
                                child: Text(
                                  'Workout plan',
                                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                                ),
                              ),
                              TextButton(
                                onPressed: () => showMissionDialog(context, ref, quest: quest),
                                child: const Text('Edit', style: TextStyle(color: AppTheme.textSecondary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final e in quest.workoutPlan!.exercises) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: AppTheme.background,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.65)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          e.name,
                                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '${e.sets}×${e.reps} • ${e.secondsPerSet}s',
                                        style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800, fontSize: 12),
                                      ),
                                    ],
                                  ),
                                  if ((e.notes ?? '').trim().isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      e.notes!.trim(),
                                      style: const TextStyle(color: AppTheme.textSecondary, height: 1.25),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            'Tip: “Sec/set” is tempo-only time. Rests aren\'t included.',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85), fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (children.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    CyberCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(LucideIcons.listTree, color: AppTheme.primary, size: 18),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Sub-missions (${children.length})',
                                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: () => showMissionDialog(context, ref, parentQuestId: quest.id),
                                icon: const Icon(LucideIcons.plus, size: 16, color: AppTheme.textSecondary),
                                label: const Text('Add', style: TextStyle(color: AppTheme.textSecondary)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (final child in children) ...[
                            _SubMissionRow(
                              quest: child,
                              onOpen: () {
                                unawaited(
                                  showMissionDetailsPanel(
                                    context,
                                    quest: child,
                                    history: history,
                                    questsById: questsById,
                                    rollupSubMissions: false,
                                    skillName: skillName,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 8),
                          ],
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.barChart3, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Last 14 days',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            headerChip('${timeline.reduce((a, b) => a + b)} min'),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _MiniBarsSparkline(minutes: timeline),
                        const SizedBox(height: 8),
                        Text(
                          'Bars show total focus minutes per day (including sub-missions when enabled).',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85), fontSize: 11.5),
                        ),
                      ],
                    ),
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

class _SubMissionRow extends StatelessWidget {
  final Quest quest;
  final VoidCallback onOpen;

  const _SubMissionRow({
    required this.quest,
    required this.onOpen,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onOpen,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.65)),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.cornerDownRight, size: 16, color: AppTheme.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                quest.title,
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              '${quest.progress}%',
              style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800, fontSize: 12),
            ),
            const SizedBox(width: 8),
            const Icon(LucideIcons.chevronRight, size: 16, color: AppTheme.textSecondary),
          ],
        ),
      ),
    );
  }
}

class _MiniBarsSparkline extends StatelessWidget {
  final List<int> minutes;

  const _MiniBarsSparkline({required this.minutes});

  @override
  Widget build(BuildContext context) {
    final maxV = minutes.isEmpty ? 0 : minutes.reduce((a, b) => a > b ? a : b);
    return SizedBox(
      height: 44,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final v in minutes)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 1.5),
                child: Container(
                  height: maxV <= 0 ? 2 : (2 + (40 * (v / maxV))).clamp(2.0, 44.0),
                  decoration: BoxDecoration(
                    color: v <= 0 ? AppTheme.borderColor.withValues(alpha: 0.6) : AppTheme.primary.withValues(alpha: 0.85),
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
