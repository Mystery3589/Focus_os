import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// Canonical header pattern used across main screens.
///
/// Works both as a page-body header (with optional [actions]) and as an AppBar
/// title widget (when [actions] is empty).
class ScreenHeader extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;

  final String title;
  final String? subtitle;

  /// Optional small tag above the title (e.g., "DASHBOARD").
  final String? eyebrow;

  /// Optional widgets displayed at the end of the top row.
  final List<Widget> actions;

  /// Adds tighter vertical spacing for AppBars / dense layouts.
  final bool dense;

  const ScreenHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.iconColor,
    this.eyebrow,
    this.actions = const <Widget>[],
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    final titleStyle = (dense ? (t.titleLarge ?? const TextStyle()) : (t.headlineSmall ?? const TextStyle())).copyWith(
      color: AppTheme.textPrimary,
      fontWeight: FontWeight.w800,
      height: 1.0,
      letterSpacing: dense ? 0.15 : 0.2,
    );

    final subtitleStyle = (t.bodySmall ?? const TextStyle()).copyWith(
      color: AppTheme.textSecondary,
      height: 1.25,
    );

    final eyebrowStyle = (t.labelSmall ?? const TextStyle()).copyWith(
      color: AppTheme.textSecondary.withValues(alpha: 0.9),
      fontWeight: FontWeight.w800,
      letterSpacing: 0.4,
    );

    final iconWidget = icon == null
        ? null
        : Icon(
            icon,
            size: dense ? 18 : 20,
            color: iconColor ?? AppTheme.primary,
          );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (iconWidget != null) ...[
          Padding(
            padding: EdgeInsets.only(top: dense ? 2 : 4),
            child: iconWidget,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null && eyebrow!.trim().isNotEmpty) ...[
                Text(
                  eyebrow!.trim(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: eyebrowStyle,
                ),
                SizedBox(height: dense ? 3 : 4),
              ],
              Text(
                title,
                maxLines: dense ? 1 : 2,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                SizedBox(height: dense ? 2 : 4),
                Text(
                  subtitle!.trim(),
                  maxLines: dense ? 1 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: subtitleStyle,
                ),
              ],
            ],
          ),
        ),
        if (actions.isNotEmpty) ...[
          const SizedBox(width: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: actions,
          ),
        ],
      ],
    );
  }
}

/// AppBar wrapper that applies Disciplo's canonical header pattern.
class PremiumAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? leading;
  final List<Widget>? actions;

  final IconData? icon;
  final String title;
  final String? subtitle;

  final Color? backgroundColor;

  const PremiumAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.leading,
    this.actions,
    this.backgroundColor,
  });

  @override
  Size get preferredSize {
    // Give a little more vertical room when a subtitle is provided.
    final h = (subtitle == null || subtitle!.trim().isEmpty) ? kToolbarHeight : 76.0;
    return Size.fromHeight(h);
  }

  @override
  Widget build(BuildContext context) {
    final hasSubtitle = subtitle != null && subtitle!.trim().isNotEmpty;

    return AppBar(
      backgroundColor: backgroundColor ?? Colors.transparent,
      elevation: 0,
      leading: leading,
      toolbarHeight: preferredSize.height,
      titleSpacing: 12,
      title: ScreenHeader(
        dense: true,
        icon: icon,
        title: title,
        subtitle: hasSubtitle ? subtitle : null,
      ),
      actions: actions,
    );
  }
}
