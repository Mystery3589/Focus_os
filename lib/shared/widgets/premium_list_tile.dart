import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';

/// A consistent, premium list row used across Settings and other lists.
///
/// Design goals:
/// - Compact/comfortable density via [AppUiDensity] theme extension
/// - Clear leading icon surface
/// - Consistent trailing (chevron by default)
/// - Supports destructive styling
class PremiumListTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  /// If provided, replaces the default chevron.
  final Widget? trailing;

  /// If true, uses a red accent for the title/icon.
  final bool destructive;

  /// Whether to show the chevron when [trailing] is null.
  final bool showChevron;

  const PremiumListTile({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.onTap,
    this.trailing,
    this.destructive = false,
    this.showChevron = true,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;

    final titleColor = destructive ? Colors.redAccent : AppTheme.textPrimary;
    final iconColor = destructive ? Colors.redAccent : AppTheme.primary;

    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;

    final Widget trailingWidget;
    if (trailing != null) {
      trailingWidget = trailing!;
    } else if (showChevron && onTap != null) {
      trailingWidget = const Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textSecondary);
    } else {
      trailingWidget = const SizedBox.shrink();
    }

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 10, vertical: compact ? 8 : 10),
        child: Row(
          children: [
            Container(
              width: compact ? 34 : 36,
              height: compact ? 34 : 36,
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.borderColor),
              ),
              child: Icon(icon, size: compact ? 17 : 18, color: iconColor),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: titleColor, fontWeight: FontWeight.w700),
                  ),
                  if (hasSubtitle) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: compact ? 11.5 : 12,
                        height: 1.25,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            trailingWidget,
          ],
        ),
      ),
    );
  }
}
