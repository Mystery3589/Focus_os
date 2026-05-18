
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import '../../config/theme.dart';
import 'cyber_card.dart';
import 'cyber_icon_button.dart';
import 'cyber_progress.dart';

class QuestCard extends StatelessWidget {
  final String title;
  final String description;
  final String reward;
  final int progress;
  final String difficulty; // "S", "A", "B"...
  final String? statusLabel; // "RUNNING", "PAUSED"...
  final Color? statusColor;
  final VoidCallback? onComplete;
  final VoidCallback? onLongPress;
  final VoidCallback? onDetails;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final VoidCallback? onStart;
  final VoidCallback? onPlanSession;
  final VoidCallback? onAbandon;
  final VoidCallback? onCompleteWithoutStarting;
  final VoidCallback? onAddSubMission;
  final String startLabel;
  final IconData startIcon;
  final String planSessionLabel;
  final IconData planSessionIcon;
  final bool showOverdue;
  final String? overdueLabel;
  final String completeWithoutStartingLabel;
  final bool selectionMode;
  final bool selected;

  const QuestCard({
    super.key,
    required this.title,
    required this.description,
    required this.reward,
    required this.progress,
    required this.difficulty,
    this.statusLabel,
    this.statusColor,
    this.onComplete,
    this.onLongPress,
    this.onDetails,
    this.onEdit,
    this.onDelete,
    this.onStart,
    this.onPlanSession,
    this.onAbandon,
    this.onCompleteWithoutStarting,
    this.onAddSubMission,
    this.startLabel = 'Start',
    this.startIcon = LucideIcons.play,
    this.planSessionLabel = 'Plan session',
    this.planSessionIcon = LucideIcons.scrollText,
    this.showOverdue = false,
    this.overdueLabel,
    this.completeWithoutStartingLabel = 'Complete',
    this.selectionMode = false,
    this.selected = false,
  });

  Color get _difficultyColor {
    switch (difficulty) {
      case "S": return Colors.red;
      case "A": return Colors.orange;
      case "B": return Colors.amber;
      case "C": return Colors.green;
      case "D": return Colors.blue;
      case "E": return Colors.purple;
      case "Easy": return Colors.green;
      case "Medium": return Colors.amber;
      case "Hard": return Colors.red;
      default: return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final cardPadding = compact ? AppTheme.cardPaddingDense : AppTheme.cardPaddingStandard;

    final variant = (selectionMode && selected) ? CyberCardVariant.hero : CyberCardVariant.standard;
    final showAccents = selectionMode && selected;

    return CyberCard(
      padding: cardPadding,
      onTap: onComplete,
      onLongPress: onLongPress,
      variant: variant,
      showCornerAccents: showAccents,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header with actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(fontSize: compact ? 15.5 : 16, fontWeight: FontWeight.bold),
                    ),
                    if (statusLabel != null) ...[
                      SizedBox(height: compact ? 4 : 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: (statusColor ?? AppTheme.primary).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: (statusColor ?? AppTheme.primary).withValues(alpha: 0.6)),
                        ),
                        child: Text(
                          statusLabel!,
                          style: TextStyle(
                            color: statusColor ?? AppTheme.primary,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.6,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Actions
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selectionMode)
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: Icon(
                        selected ? LucideIcons.checkCircle2 : LucideIcons.circle,
                        size: 16,
                        color: selected ? AppTheme.primary : AppTheme.textSecondary,
                      ),
                    ),
                  if (showOverdue)
                    Padding(
                      padding: const EdgeInsets.only(right: 8.0),
                      child: Tooltip(
                        message: overdueLabel ?? 'Past due',
                        child: const Icon(
                          LucideIcons.alertTriangle,
                          size: 16,
                          color: Colors.redAccent,
                        ),
                      ),
                    ),
                  if (onDetails != null) ...[
                    CyberIconButton.icon(
                      iconData: LucideIcons.info,
                      tooltip: 'Details',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onDetails,
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (onEdit != null)
                    CyberIconButton.icon(
                      iconData: LucideIcons.edit,
                      tooltip: 'Edit',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onEdit,
                    ),
                  if (onAddSubMission != null) ...[
                    const SizedBox(width: 8),
                    CyberIconButton.icon(
                      iconData: LucideIcons.plusCircle,
                      tooltip: 'Add sub-mission',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onAddSubMission,
                    ),
                  ],
                  const SizedBox(width: 8),
                  if (onDelete != null)
                    CyberIconButton.icon(
                      iconData: LucideIcons.trash2,
                      tooltip: 'Delete',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onDelete,
                    ),
                  const SizedBox(width: 8),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: _difficultyColor,
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text(
                        difficulty[0].toUpperCase(),
                        style: const TextStyle(
                          color: Colors.white, 
                          fontWeight: FontWeight.bold, 
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          SizedBox(height: compact ? 6 : 8),
          Text(
            description,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          SizedBox(height: compact ? 12 : 16),
          
          // Progress
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text("Progress", style: TextStyle(fontSize: 12)),
              Text("$progress%", style: const TextStyle(fontSize: 12)),
            ],
          ),
          const SizedBox(height: 4),
          CyberProgress(
            value: progress.toDouble(), 
            height: 8,
          ),
          
          SizedBox(height: compact ? 6 : 8),
          Row(
            children: [
               const Text("Reward: ", style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
               Text(reward, style: const TextStyle(color: AppTheme.primary, fontSize: 12)),
            ],
          ),
          if (onStart != null || onPlanSession != null || onAbandon != null) ...[
            SizedBox(height: compact ? 10 : 12),
            Row(
              children: [
                if (onStart != null)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onStart,
                      icon: Icon(startIcon, size: 14),
                      label: Text(startLabel),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.black,
                        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
                      ),
                    ),
                  ),
                if (onStart != null && onPlanSession != null) const SizedBox(width: 12),
                if (onPlanSession != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onPlanSession,
                      icon: Icon(planSessionIcon, size: 14),
                      label: Text(planSessionLabel),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
                      ),
                    ),
                  ),
                if ((onStart != null || onPlanSession != null) && onAbandon != null) const SizedBox(width: 12),
                if (onAbandon != null)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onAbandon,
                      icon: const Icon(LucideIcons.xCircle, size: 14),
                      label: const Text('Abandon'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textSecondary,
                        side: const BorderSide(color: AppTheme.borderColor),
                        padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
                      ),
                    ),
                  ),
              ],
            ),
          ],

          if (onCompleteWithoutStarting != null) ...[
            SizedBox(height: compact ? 8 : 10),
            OutlinedButton.icon(
              onPressed: onCompleteWithoutStarting,
              icon: const Icon(LucideIcons.check, size: 14),
              label: Text(completeWithoutStartingLabel),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textSecondary,
                side: const BorderSide(color: AppTheme.borderColor),
                padding: EdgeInsets.symmetric(vertical: compact ? 8 : 10),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
