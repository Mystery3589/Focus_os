import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import 'cyber_card.dart';

class HabitListTile extends StatelessWidget {
  final String title;
  final bool archived;
  final bool completed;
  final String subtitle;

  /// Optional extra content rendered below [subtitle].
  final Widget? bottom;

  final VoidCallback? onTap;

  final VoidCallback? onToggleComplete;
  final VoidCallback? onArchive;
  final VoidCallback? onUnarchive;
  final VoidCallback? onDelete;

  const HabitListTile({
    super.key,
    required this.title,
    required this.archived,
    required this.completed,
    required this.subtitle,
    this.bottom,
    this.onTap,
    required this.onToggleComplete,
    required this.onArchive,
    required this.onUnarchive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final cardPadding = compact ? AppTheme.cardPaddingDense : AppTheme.cardPaddingStandard;

    final disabled = archived || completed || onToggleComplete == null;
    final checkSize = compact ? 36.0 : 40.0;

    return CyberCard(
      padding: cardPadding,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 66 : 72),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _CompletionButton(
              size: checkSize,
              completed: completed,
              enabled: !disabled,
              onPressed: onToggleComplete,
            ),
            SizedBox(width: compact ? 12 : 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: archived ? AppTheme.textSecondary : AppTheme.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: compact ? 14.0 : 15.0,
                          ),
                        ),
                      ),
                      if (archived) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.textSecondary.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
                          ),
                          child: const Text(
                            'Archived',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ],
                    ],
                  ),
                  SizedBox(height: compact ? 6 : 7),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: compact ? 11.5 : 12),
                  ),
                  if (bottom != null) ...[
                    SizedBox(height: compact ? 8 : 10),
                    DefaultTextStyle.merge(
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: compact ? 11.0 : 12.0),
                      child: bottom!,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            PopupMenuButton<String>(
              color: AppTheme.cardBg,
              icon: const Icon(LucideIcons.moreVertical, color: AppTheme.textSecondary, size: 18),
              tooltip: 'Habit actions',
              onSelected: (v) {
                switch (v) {
                  case 'archive':
                    onArchive?.call();
                    break;
                  case 'unarchive':
                    onUnarchive?.call();
                    break;
                  case 'delete':
                    onDelete?.call();
                    break;
                }
              },
              itemBuilder: (context) {
                return [
                  if (!archived) const PopupMenuItem(value: 'archive', child: Text('Archive')),
                  if (archived) const PopupMenuItem(value: 'unarchive', child: Text('Unarchive')),
                  const PopupMenuDivider(),
                  const PopupMenuItem(value: 'delete', child: Text('Delete')),
                ];
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CompletionButton extends StatefulWidget {
  final double size;
  final bool completed;
  final bool enabled;
  final VoidCallback? onPressed;

  const _CompletionButton({
    required this.size,
    required this.completed,
    required this.enabled,
    required this.onPressed,
  });

  @override
  State<_CompletionButton> createState() => _CompletionButtonState();
}

class _CompletionButtonState extends State<_CompletionButton> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final enabled = widget.enabled && widget.onPressed != null;
    final active = enabled && (_hovered || _focused);

    final bg = widget.completed
        ? AppTheme.primary
        : (active ? AppTheme.background.withValues(alpha: 0.55) : Colors.transparent);

    final border = widget.completed
        ? AppTheme.primary
        : (active ? AppTheme.primary.withValues(alpha: 0.65) : AppTheme.borderColor.withValues(alpha: 0.45));

    final icon = widget.completed ? LucideIcons.check : LucideIcons.circle;
    final iconColor = widget.completed ? Colors.black : AppTheme.textSecondary;

    final button = FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: AnimatedScale(
        duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 110),
        scale: disableAnimations ? 1.0 : (_pressed ? 0.97 : 1.0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: enabled ? widget.onPressed : null,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            borderRadius: BorderRadius.circular(999),
            overlayColor: WidgetStateProperty.all(
              AppTheme.primary.withValues(alpha: enabled ? (_pressed ? 0.16 : 0.10) : 0.0),
            ),
            child: AnimatedContainer(
              duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: widget.size,
              height: widget.size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: bg,
                border: Border.all(color: border, width: 1.2),
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppTheme.primary.withValues(alpha: 0.16),
                          blurRadius: 14,
                          spreadRadius: 1,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: Center(
                child: Icon(icon, size: 18, color: iconColor),
              ),
            ),
          ),
        ),
      ),
    );

    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.completed ? 'Habit completed' : (enabled ? 'Mark habit complete' : 'Cannot mark habit complete'),
        onTap: enabled ? widget.onPressed : null,
        child: button,
      ),
    );
  }
}
