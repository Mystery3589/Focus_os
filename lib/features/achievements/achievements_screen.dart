import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class AchievementsScreen extends ConsumerStatefulWidget {
  const AchievementsScreen({super.key});

  @override
  ConsumerState<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends ConsumerState<AchievementsScreen> {
  String _rewardLabel(Reward r) {
    final parts = <String>[];
    if (r.xp > 0) parts.add('${r.xp} pts');
    if (r.gold > 0) parts.add('${r.gold} gold');
    return parts.isEmpty ? 'No reward' : parts.join(' • ');
  }

  Future<void> _createCustomAchievement() async {
    final titleController = TextEditingController();
    final descController = TextEditingController();
    final xpController = TextEditingController(text: '0');
    final goldController = TextEditingController(text: '0');

    int parseNonNegInt(String s) {
      final v = int.tryParse(s.trim());
      return v == null ? 0 : v.clamp(0, 1 << 30);
    }

    final res = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('New custom achievement', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: titleController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    labelStyle: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: descController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  minLines: 3,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    labelStyle: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: xpController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AppTheme.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Points reward',
                          labelStyle: TextStyle(color: AppTheme.textSecondary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: goldController,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(color: AppTheme.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Gold reward',
                          labelStyle: TextStyle(color: AppTheme.textSecondary),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );

    if (!mounted || res != true) return;

    final title = titleController.text.trim();
    final desc = descController.text.trim();
    if (title.isEmpty) return;

    final reward = Reward(
      xp: parseNonNegInt(xpController.text),
      gold: parseNonNegInt(goldController.text),
    );

    ref.read(userProvider.notifier).createCustomAchievement(
          title: title,
          description: desc,
          reward: reward,
        );
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(userProvider);
    final jobs = [...user.unlockedJobs]..sort();
    final titles = [...user.unlockedTitles]..sort();
    final customs = user.customAchievements;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Achievements', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'New custom achievement',
            onPressed: _createCustomAchievement,
            icon: const Icon(LucideIcons.plus),
          ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: AppTheme.cardPaddingStandard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: ExpansionTile(
                  collapsedIconColor: AppTheme.textSecondary,
                  iconColor: AppTheme.textSecondary,
                  title: const Text('Unlocked jobs', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: Text('${jobs.length} total', style: const TextStyle(color: AppTheme.textSecondary)),
                  children: [
                    for (final j in jobs)
                      ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.briefcase, size: 18, color: AppTheme.primary),
                        title: Text(j, style: const TextStyle(color: AppTheme.textPrimary)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: ExpansionTile(
                  collapsedIconColor: AppTheme.textSecondary,
                  iconColor: AppTheme.textSecondary,
                  title: const Text('Unlocked titles', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: Text('${titles.length} total', style: const TextStyle(color: AppTheme.textSecondary)),
                  children: [
                    for (final t in titles)
                      ListTile(
                        dense: true,
                        leading: const Icon(LucideIcons.badgeCheck, size: 18, color: AppTheme.primary),
                        title: Text(t, style: const TextStyle(color: AppTheme.textPrimary)),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Custom achievements', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
                        ),
                        TextButton.icon(
                          onPressed: _createCustomAchievement,
                          icon: const Icon(LucideIcons.plus, size: 16),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (customs.isEmpty)
                      const Text(
                        'Create your own achievements and claim rewards when you complete them.',
                        style: TextStyle(color: AppTheme.textSecondary),
                      )
                    else
                      ...customs.map((a) {
                        final status = a.isCompleted
                            ? (a.isRewardClaimed ? 'Completed • Claimed' : 'Completed • Unclaimed')
                            : 'In progress';
                        final descOrStatus = a.description.isEmpty ? status : a.description;
                        final subtitleText = '$descOrStatus\n$status • ${_rewardLabel(a.reward)}';

                        return Column(
                          children: [
                            ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                a.isCompleted ? LucideIcons.checkCircle2 : LucideIcons.circle,
                                color: a.isCompleted ? Colors.greenAccent : AppTheme.textSecondary,
                              ),
                              title: Text(a.title, style: const TextStyle(color: AppTheme.textPrimary)),
                              subtitle: Text(
                                subtitleText,
                                style: const TextStyle(color: AppTheme.textSecondary),
                              ),
                              isThreeLine: true,
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(LucideIcons.moreVertical, color: AppTheme.textSecondary),
                                color: AppTheme.cardBg,
                                onSelected: (v) {
                                  final notifier = ref.read(userProvider.notifier);
                                  switch (v) {
                                    case 'complete':
                                      notifier.completeCustomAchievement(a.id);
                                      break;
                                    case 'claim':
                                      notifier.claimCustomAchievementReward(a.id);
                                      break;
                                    case 'delete':
                                      notifier.deleteCustomAchievement(a.id);
                                      break;
                                  }
                                },
                                itemBuilder: (context) => [
                                  if (!a.isCompleted)
                                    const PopupMenuItem(value: 'complete', child: Text('Mark complete')),
                                  if (a.isCompleted && !a.isRewardClaimed)
                                    const PopupMenuItem(value: 'claim', child: Text('Claim reward')),
                                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                                ],
                              ),
                            ),
                            const Divider(height: 1, color: AppTheme.borderColor),
                          ],
                        );
                      }),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Tip: Job/title unlocks are awarded automatically. Custom achievements are manual (for now).',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
