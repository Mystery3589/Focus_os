import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/quest.dart';
import '../../shared/models/skill.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/mission_dialog.dart';
import '../../shared/widgets/mission_list_tile.dart';
import '../../shared/widgets/skill_card.dart';
import '../../shared/widgets/cyber_icon_button.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/local_backup_service.dart';
import '../../shared/services/mission_rollup_service.dart';
import '../../shared/services/skill_insights_service.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';

class SkillsScreen extends ConsumerWidget {
  const SkillsScreen({super.key});

  static const int _weekWindowDays = 7;
  static const int _insightsWindowDays = 28;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userStats = ref.watch(userProvider);
    final focusState = userStats.focus;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final minutesBySkillId = _minutesBySkillLastNDays(
      nowMs: nowMs,
      days: _weekWindowDays,
      history: userStats.focus.history,
      quests: userStats.quests,
    );

    final bestWindowBySkillId = SkillInsightsService.bestWindowBySkillId(
      history: userStats.focus.history.cast(),
      quests: userStats.quests,
      windowDays: _insightsWindowDays,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        title: const Text('Skills', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          IconButton(
            icon: const Icon(LucideIcons.plus),
            onPressed: () => _showAddSkillDialog(context, ref),
          ),
        ],
      ),
      body: PageEntrance(
        child: userStats.skills.isEmpty
            ? Center(
                child: Padding(
                  padding: AppTheme.cardPaddingStandard,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 520),
                    child: CyberCard(
                      padding: AppTheme.cardPaddingStandard,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                        const Icon(LucideIcons.target, color: AppTheme.primary, size: 40),
                        const SizedBox(height: 12),
                        const Text(
                          'No long-term skills yet',
                          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Add a skill goal, then attach missions to it to track progress over time.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.textSecondary, height: 1.4),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: Colors.black,
                            ),
                            onPressed: () => _showAddSkillDialog(context, ref),
                            icon: const Icon(LucideIcons.plus, size: 18),
                            label: const Text('Add Skill'),
                          ),
                        ),
                        ],
                      ),
                    ),
                  ),
                ),
              )
            : ListView.builder(
              padding: AppTheme.cardPaddingStandard,
                itemCount: userStats.skills.length + 1,
                itemBuilder: (context, index) {
                if (index == 0) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: _WeeklySkillTargetsPanel(
                      skills: userStats.skills,
                      minutesBySkillId: minutesBySkillId,
                      onEdit: (skill) => _showEditWeeklyTargetDialog(context, ref, skill),
                    ),
                  );
                }

                final skill = userStats.skills[index - 1];
                final linkedQuests = userStats.quests
                    .where((q) => q.skillId == skill.id)
                    .toList()
                  ..sort((a, b) {
                    // Uncompleted first, then latest.
                    if (a.completed != b.completed) return a.completed ? 1 : -1;
                    final tA = a.completed ? (a.completedAt ?? 0) : (a.createdAt ?? 0);
                    final tB = b.completed ? (b.completedAt ?? 0) : (b.createdAt ?? 0);
                    return tB.compareTo(tA);
                  });

                final completedCount = linkedQuests.where((m) => m.completed).length;
                final totalCount = linkedQuests.length;
                final progressValue = totalCount == 0 ? 0.0 : (completedCount / totalCount).clamp(0.0, 1.0);

                final skillXpToNext = skill.expToNextLevel;
                final skillXpProgress = skillXpToNext <= 0 ? 0.0 : (skill.exp / skillXpToNext).clamp(0.0, 1.0);

                final missionTiles = linkedQuests.map((quest) {
                  String? status;
                  try {
                    status = focusState.openSessions
                        .firstWhere((s) => s.questId == quest.id && s.status != 'abandoned')
                        .status;
                  } catch (_) {}

                  final isRunning = status == 'running';
                  final isPaused = status == 'paused';

                  String? label;
                  Color? color;
                  if (isRunning) {
                    label = 'RUNNING';
                    color = Colors.greenAccent;
                  } else if (isPaused) {
                    label = 'PAUSED';
                    color = Colors.amberAccent;
                  }

                  final canComplete = !quest.completed && !(isRunning || isPaused);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10.0),
                    child: MissionListTile(
                      title: quest.title,
                      completed: quest.completed,
                      difficulty: quest.difficulty,
                      statusLabel: label,
                      statusColor: color,
                      showCheckbox: true,
                      checkboxEnabled: canComplete,
                      onChecked: canComplete ? (_) => ref.read(userProvider.notifier).completeQuest(quest.id) : null,
                      onEdit: () => showMissionDialog(context, ref, quest: quest),
                      onDelete: () => _showDeleteQuestDialog(context, ref, quest.id),
                      onTap: () => context.go('/quests'),
                    ),
                  );
                }).toList(growable: false);

                return Padding(
                  padding: const EdgeInsets.only(bottom: 16.0),
                  child: SkillCard(
                    skill: skill,
                    completedMissions: completedCount,
                    totalMissions: totalCount,
                    missionProgress: progressValue,
                    xpProgress: skillXpProgress,
                    xpToNext: skillXpToNext,
                    bestDayLabel: (() {
                      final w = bestWindowBySkillId[skill.id] ?? SkillBestWindow.empty;
                      if (w.bestWeekday == null) return '--';
                      return SkillInsightsService.weekdayLabel(w.bestWeekday!);
                    })(),
                    bestTimeLabel: (() {
                      final w = bestWindowBySkillId[skill.id] ?? SkillBestWindow.empty;
                      if (w.bestHour == null) return '--';
                      return SkillInsightsService.formatHourRange(w.bestHour!);
                    })(),
                    insightsWindowDays: _insightsWindowDays,
                    missionTiles: missionTiles,
                    onEdit: () => _showEditSkillDialog(context, ref, skill),
                    onDelete: () => _showDeleteSkillDialog(context, ref, skill.id),
                    onAddMission: () => showMissionDialog(context, ref, presetSkillId: skill.id),
                  ),
                );
                },
              ),
      ),
    );
  }

  static Map<String, int> _minutesBySkillLastNDays({
    required int nowMs,
    required int days,
    required List<dynamic> history,
    required List<Quest> quests,
  }) {
    final startMs = nowMs - Duration(days: days).inMilliseconds;
    final questsById = <String, Quest>{for (final q in quests) q.id: q};

    final out = <String, int>{};
    for (final log in history) {
      // The log is a FocusSessionLogEntry (import-free to keep this file lighter).
      final endedAt = (log as dynamic).endedAt as int;
      final totalMs = (log as dynamic).totalMs as int;
      if (totalMs <= 0) continue;
      if (endedAt < startMs || endedAt > nowMs) continue;

      final questId = (log as dynamic).questId as String;
      final isCustom = MissionRollupService.isCustomLog(log);
      if (isCustom) continue;

      final rolledUpId = MissionRollupService.rolledUpMissionIdFor(
        questId: questId,
        questsById: questsById,
      );
      final q = questsById[rolledUpId] ?? questsById[questId];
      final skillId = q?.skillId;
      if (skillId == null || skillId.trim().isEmpty) continue;

      final minutes = (totalMs / 60000).ceil();
      out[skillId] = (out[skillId] ?? 0) + minutes;
    }
    return out;
  }

  Future<void> _showEditWeeklyTargetDialog(BuildContext context, WidgetRef ref, SkillGoal skill) async {
    final controller = TextEditingController(
      text: skill.weeklyTargetMinutes <= 0 ? '' : skill.weeklyTargetMinutes.toString(),
    );
    String? error;

    int? parseMinutes(String s) {
      final t = s.trim();
      if (t.isEmpty) return 0; // empty = clear
      final v = int.tryParse(t);
      if (v == null) return null;
      return v;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
                side: BorderSide(color: AppTheme.borderColor),
              ),
              title: Text('Weekly target — ${skill.title}', style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Set a target number of focus minutes per week for this skill.\n\n'
                      'Tip: Leave empty to disable the target.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Minutes per week',
                        labelStyle: const TextStyle(color: AppTheme.textSecondary),
                        errorText: error,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final v in const [60, 120, 180, 300])
                          OutlinedButton(
                            onPressed: () => setLocal(() {
                              controller.text = v.toString();
                              error = null;
                            }),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.textSecondary,
                              side: const BorderSide(color: AppTheme.borderColor),
                            ),
                            child: Text('$v min'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                OutlinedButton(
                  onPressed: () {
                    controller.text = '';
                    setLocal(() => error = null);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textSecondary,
                    side: const BorderSide(color: AppTheme.borderColor),
                  ),
                  child: const Text('Clear'),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  onPressed: () {
                    final parsed = parseMinutes(controller.text);
                    if (parsed == null) {
                      setLocal(() => error = 'Enter a whole number (e.g. 120)');
                      return;
                    }
                    if (parsed < 0 || parsed > 7 * 24 * 60) {
                      setLocal(() => error = 'Use a value between 0 and ${7 * 24 * 60}');
                      return;
                    }
                    ref.read(userProvider.notifier).updateSkillGoal(skill.id, weeklyTargetMinutes: parsed);
                    Navigator.pop(ctx);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showAddSkillDialog(BuildContext context, WidgetRef ref) {
    final titleController = TextEditingController();
    final descController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text('Add Skill Goal', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                style: const TextStyle(color: AppTheme.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Skill Title',
                  labelStyle: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                style: const TextStyle(color: AppTheme.textPrimary),
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  labelStyle: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
            onPressed: () {
              if (titleController.text.trim().isEmpty) return;
              ref.read(userProvider.notifier).addSkillGoal(
                    titleController.text.trim(),
                    description: descController.text.trim().isEmpty ? null : descController.text.trim(),
                  );
              Navigator.pop(context);
            },
            child: const Text('Add Skill'),
          ),
        ],
      ),
    );
  }

  void _showEditSkillDialog(BuildContext context, WidgetRef ref, SkillGoal skill) {
    final titleController = TextEditingController(text: skill.title);
    final descController = TextEditingController(text: skill.description ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text('Edit Skill', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        content: SizedBox(
          width: 520,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleController,
                style: const TextStyle(color: AppTheme.textPrimary),
                decoration: const InputDecoration(
                  labelText: 'Skill Title',
                  labelStyle: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                style: const TextStyle(color: AppTheme.textPrimary),
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  labelStyle: TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
            onPressed: () {
              if (titleController.text.trim().isEmpty) return;
              ref.read(userProvider.notifier).updateSkillGoal(
                    skill.id,
                    title: titleController.text.trim(),
                    description: descController.text.trim().isEmpty ? null : descController.text.trim(),
                  );
              Navigator.pop(context);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showDeleteSkillDialog(BuildContext context, WidgetRef ref, String skillId) {
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text('Delete Skill', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        content: const Text(
          'Delete this skill goal? Missions linked to it will be unassigned (not deleted).',
          style: TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () {
              final localBefore = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
              unawaited(LocalBackupService.instance.saveRestorePoint(
                json: localBefore,
                reason: 'delete_skill_goal',
              ));

              ref.read(userProvider.notifier).deleteSkillGoal(skillId);
              Navigator.pop(dialogContext);

              AppToast.show(
                context,
                message: 'Skill deleted.',
                actionLabel: 'Undo',
                onAction: () {
                  unawaited(ref.read(userProvider.notifier).importUserStatsJson(localBefore));
                },
                duration: const Duration(seconds: 8),
              );
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  void _showDeleteQuestDialog(BuildContext context, WidgetRef ref, String questId) {
    final stats = ref.read(userProvider);
    Quest? quest;
    int? questIndex;
    try {
      questIndex = stats.quests.indexWhere((q) => q.id == questId);
      if (questIndex != -1) quest = stats.quests[questIndex];
    } catch (_) {}

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text('Delete Mission', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        content: const Text(
          'Delete this mission? You can Undo right after deletion.',
          style: TextStyle(color: AppTheme.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () {
              ref.read(userProvider.notifier).deleteQuest(questId);
              Navigator.pop(dialogContext);

              if (quest != null) {
                AppToast.show(
                  context,
                  message: 'Deleted “${quest.title}”.',
                  actionLabel: 'Undo',
                  onAction: () {
                    ref.read(userProvider.notifier).restoreQuest(quest!, index: questIndex);
                  },
                );
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}

class _WeeklySkillTargetsPanel extends StatelessWidget {
  final List<SkillGoal> skills;
  final Map<String, int> minutesBySkillId;
  final void Function(SkillGoal skill) onEdit;

  const _WeeklySkillTargetsPanel({
    required this.skills,
    required this.minutesBySkillId,
    required this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final cardPadding = compact ? AppTheme.cardPaddingDense : AppTheme.cardPaddingStandard;

    int totalTarget = 0;
    int totalDone = 0;
    int targetedSkills = 0;
    for (final s in skills) {
      final t = s.weeklyTargetMinutes;
      if (t > 0) {
        targetedSkills += 1;
        totalTarget += t;
        totalDone += minutesBySkillId[s.id] ?? 0;
      }
    }

    final summary = targetedSkills == 0
        ? 'No weekly targets set yet.'
        : 'This week: $totalDone / $totalTarget min across $targetedSkills skill${targetedSkills == 1 ? '' : 's'}';

    return CyberCard(
      padding: cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.timer, size: 18, color: AppTheme.primary),
              SizedBox(width: compact ? 8 : 10),
              const Expanded(
                child: Text(
                  'Weekly targets',
                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 16),
                ),
              ),
              Text(
                '${SkillsScreen._weekWindowDays}d',
                style: const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w700, fontSize: 12),
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          Text(
            summary,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
          ),
          SizedBox(height: compact ? 10 : 12),
          ...skills.map((s) {
            final done = minutesBySkillId[s.id] ?? 0;
            final target = s.weeklyTargetMinutes;
            final value = target <= 0 ? 0.0 : (done / target).clamp(0.0, 1.0);
            final doneLabel = '$done min';
            final targetLabel = target <= 0 ? 'No target' : '$target min';
            final hit = target > 0 && done >= target;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                        ),
                      ),
                      if (hit) ...[
                        const Icon(LucideIcons.checkCircle2, size: 16, color: Colors.greenAccent),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        '$doneLabel • $targetLabel',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 10),
                      CyberIconButton.icon(
                        iconData: LucideIcons.slidersHorizontal,
                        tooltip: 'Edit weekly target',
                        iconSize: 16,
                        size: 34,
                        padding: const EdgeInsets.all(7),
                        onPressed: () => onEdit(s),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: value,
                      minHeight: 8,
                      backgroundColor: AppTheme.background,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        hit ? Colors.greenAccent : AppTheme.primary.withValues(alpha: 0.75),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}
