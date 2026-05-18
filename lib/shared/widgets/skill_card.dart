import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../models/skill.dart';
import 'stat_chip.dart';
import 'cyber_card.dart';
import 'cyber_icon_button.dart';

class SkillCard extends StatelessWidget {
  final SkillGoal skill;
  final int completedMissions;
  final int totalMissions;
  final double missionProgress;
  final double xpProgress;
  final int xpToNext;

  final String? bestDayLabel;
  final String? bestTimeLabel;
  final int? insightsWindowDays;

  final List<Widget> missionTiles;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onAddMission;

  const SkillCard({
    super.key,
    required this.skill,
    required this.completedMissions,
    required this.totalMissions,
    required this.missionProgress,
    required this.xpProgress,
    required this.xpToNext,
    this.bestDayLabel,
    this.bestTimeLabel,
    this.insightsWindowDays,
    required this.missionTiles,
    required this.onEdit,
    required this.onDelete,
    required this.onAddMission,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final cardPadding = compact ? AppTheme.cardPaddingDense : AppTheme.cardPaddingStandard;

    final progressPct = totalMissions == 0 ? 0 : (missionProgress * 100).floor().clamp(0, 100);

    return CyberCard(
      padding: cardPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2.0),
                child: Icon(LucideIcons.target, size: 18, color: AppTheme.primary),
              ),
              SizedBox(width: compact ? 8 : 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      skill.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w900,
                        fontSize: compact ? 15.0 : 16.0,
                      ),
                    ),
                    if ((skill.description ?? '').trim().isNotEmpty) ...[
                      SizedBox(height: compact ? 3 : 4),
                      Text(
                        skill.description!.trim(),
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: compact ? 11.5 : 12,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: compact ? 8 : 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      _Pill(
                        text: 'LV ${skill.level}',
                        color: AppTheme.primary,
                        compact: compact,
                      ),
                      _Pill(
                        text: '$progressPct%',
                        color: AppTheme.primary,
                        compact: compact,
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 6 : 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CyberIconButton.icon(
                        iconData: LucideIcons.edit,
                        tooltip: 'Edit skill',
                        iconSize: 16,
                        size: 34,
                        padding: const EdgeInsets.all(7),
                        onPressed: onEdit,
                      ),
                      const SizedBox(width: 8),
                      CyberIconButton.icon(
                        iconData: LucideIcons.trash2,
                        tooltip: 'Delete skill',
                        iconSize: 16,
                        size: 34,
                        padding: const EdgeInsets.all(7),
                        onPressed: onDelete,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: compact ? 10 : 12),

          _ProgressBarRow(
            label: 'Missions',
            valueLabel: '$completedMissions/$totalMissions',
            value: missionProgress,
            strong: true,
          ),
          SizedBox(height: compact ? 8 : 10),
          _ProgressBarRow(
            label: 'XP to level',
            valueLabel: xpToNext <= 0 ? '--' : '${skill.exp}/$xpToNext pts',
            value: xpProgress,
            strong: false,
          ),

          if (bestDayLabel != null || bestTimeLabel != null) ...[
            SizedBox(height: compact ? 10 : 12),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                StatChip(
                  label: 'Best day',
                  value: (bestDayLabel ?? '--').trim().isEmpty ? '--' : bestDayLabel!,
                  delta: insightsWindowDays == null ? null : '${insightsWindowDays}d',
                  icon: LucideIcons.calendar,
                ),
                StatChip(
                  label: 'Best time',
                  value: (bestTimeLabel ?? '--').trim().isEmpty ? '--' : bestTimeLabel!,
                  delta: insightsWindowDays == null ? null : '${insightsWindowDays}d',
                  icon: LucideIcons.clock,
                ),
              ],
            ),
          ],

          SizedBox(height: compact ? 10 : 12),

          if (missionTiles.isEmpty)
            Text(
              'No missions yet. Add milestones to track progress.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: compact ? 11.5 : 12),
            )
          else
            ...missionTiles,

          SizedBox(height: compact ? 10 : 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton.icon(
              onPressed: onAddMission,
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Add mission'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textSecondary,
                side: const BorderSide(color: AppTheme.borderColor),
                padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14, vertical: compact ? 10 : 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  final bool compact;

  const _Pill({required this.text, required this.color, required this.compact});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 10 : 10, vertical: compact ? 5 : 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: compact ? 11.5 : 12,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class _ProgressBarRow extends StatelessWidget {
  final String label;
  final String valueLabel;
  final double value;
  final bool strong;

  const _ProgressBarRow({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.strong,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: compact ? 11.0 : 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.2,
                ),
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: compact ? 11.0 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        SizedBox(height: compact ? 6 : 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: value.clamp(0.0, 1.0),
            minHeight: 8,
            backgroundColor: AppTheme.background,
            valueColor: AlwaysStoppedAnimation<Color>(
              strong ? AppTheme.primary : AppTheme.primary.withValues(alpha: 0.55),
            ),
          ),
        ),
      ],
    );
  }
}
