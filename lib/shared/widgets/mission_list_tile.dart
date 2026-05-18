import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import 'cyber_card.dart';
import 'cyber_icon_button.dart';

/// A consistent “mission row” used anywhere we list missions outside the full
/// Quest screen cards (dashboard previews, skills-linked missions, etc.).
///
/// It supports:
/// - Title + optional subtitle
/// - Difficulty badge
/// - Status chip (running/paused/etc.)
/// - Optional overdue indicator
/// - Optional completion checkbox
/// - Trailing actions (edit/delete)
class MissionListTile extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool completed;

  /// Difficulty label like "S", "A", "B"...
  final String difficulty;

  final String? statusLabel;
  final Color? statusColor;

  final bool showOverdue;
  final String overdueLabel;

  final bool showCheckbox;
  final bool checkboxEnabled;
  final ValueChanged<bool?>? onChecked;

  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  /// When true, wraps the row in a `CyberCard` (recommended for dashboard lists).
  final bool card;

  const MissionListTile({
    super.key,
    required this.title,
    this.subtitle,
    required this.completed,
    required this.difficulty,
    this.statusLabel,
    this.statusColor,
    this.showOverdue = false,
    this.overdueLabel = 'Past due',
    this.showCheckbox = false,
    this.checkboxEnabled = true,
    this.onChecked,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.card = false,
  });

  Color get _difficultyColor {
    switch (difficulty.trim()) {
      case 'S':
        return Colors.red;
      case 'A':
        return Colors.orange;
      case 'B':
        return Colors.amber;
      case 'C':
        return Colors.green;
      case 'D':
        return Colors.blue;
      default:
        return Colors.grey;
    }
  }

  Widget _statusChip() {
    final label = statusLabel;
    if (label == null || label.trim().isEmpty) return const SizedBox.shrink();
    final c = statusColor ?? AppTheme.primary;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: c,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
        ),
      ),
    );
  }

  Widget _difficultyBadge() {
    final d = difficulty.trim();
    final letter = d.isEmpty ? '?' : d[0].toUpperCase();

    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: _difficultyColor,
        shape: BoxShape.circle,
      ),
      child: Center(
        child: Text(
          letter,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w900,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  Widget _overdueIcon() {
    if (!showOverdue) return const SizedBox.shrink();
    return Tooltip(
      message: overdueLabel,
      child: const Icon(
        LucideIcons.alertTriangle,
        size: 16,
        color: Colors.redAccent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final titleStyle = TextStyle(
      color: completed ? AppTheme.textSecondary : AppTheme.textPrimary,
      decoration: completed ? TextDecoration.lineThrough : null,
      fontWeight: FontWeight.w800,
      fontSize: compact ? 13.5 : 14,
    );

    final subtitleText = (subtitle ?? '').trim();

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showCheckbox) ...[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Checkbox(
              value: completed,
              onChanged: checkboxEnabled ? onChecked : null,
              activeColor: AppTheme.primary,
              checkColor: Colors.black,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              visualDensity: VisualDensity.compact,
            ),
          ),
          const SizedBox(width: 6),
        ],

        Padding(
          padding: EdgeInsets.only(top: showCheckbox ? 6 : 2),
          child: _difficultyBadge(),
        ),
        const SizedBox(width: 10),

        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: titleStyle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  if (statusLabel != null) _statusChip(),
                ],
              ),
              if (subtitleText.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  subtitleText,
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.2),
                  maxLines: compact ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),

        const SizedBox(width: 10),

        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _overdueIcon(),
            if (onEdit != null || onDelete != null) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onEdit != null)
                    CyberIconButton.icon(
                      iconData: LucideIcons.edit,
                      tooltip: 'Edit',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onEdit,
                    ),
                  if (onDelete != null) ...[
                    const SizedBox(width: 8),
                    CyberIconButton.icon(
                      iconData: LucideIcons.trash2,
                      tooltip: 'Delete',
                      iconSize: 16,
                      size: 32,
                      padding: const EdgeInsets.all(6),
                      onPressed: onDelete,
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ],
    );

    final padded = Padding(
      padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 14, vertical: compact ? 10 : 12),
      child: row,
    );

    if (card) {
      return CyberCard(
        padding: EdgeInsets.zero,
        onTap: onTap,
        child: padded,
      );
    }

    if (onTap == null) return padded;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        overlayColor: WidgetStateProperty.all(AppTheme.primary.withValues(alpha: 0.06)),
        child: padded,
      ),
    );
  }
}
