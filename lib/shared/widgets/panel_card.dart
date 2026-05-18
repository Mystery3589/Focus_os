import 'package:flutter/material.dart';

import '../../config/theme.dart';
import 'chart_entrance.dart';
import 'cyber_card.dart';

/// A canonical "panel card" used by analytics and other cockpit-like views.
///
/// Provides a consistent header (title/subtitle), optional help tooltip,
/// optional trailing widgets, and optional semantics/summary text for charts.
class PanelCard extends StatelessWidget {
  final String title;
  final String? subtitle;

  /// Shows an inline "What this means" tooltip button.
  final String? help;

  /// Text summary for charts (a11y + quick interpretation).
  ///
  /// If provided, this will also be used as a [Semantics] label.
  final String? summary;

  final Widget? trailing;
  final Widget child;

  /// Whether to animate the child in as it appears (e.g. charts).
  final bool animateChild;

  const PanelCard({
    super.key,
    required this.title,
    required this.child,
    this.subtitle,
    this.help,
    this.summary,
    this.trailing,
    this.animateChild = false,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    final header = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: (t.titleSmall ?? const TextStyle()).copyWith(
                  color: AppTheme.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(
                  subtitle!,
                  style: AppTheme.caption(t.bodySmall ?? const TextStyle()),
                ),
              ],
            ],
          ),
        ),
        if (help != null) ...[
          Tooltip(
            message: help!,
            waitDuration: const Duration(milliseconds: 350),
            child: Semantics(
              button: true,
              label: 'What this means: $help',
              child: IconButton(
                tooltip: 'What this means',
                icon: const Icon(Icons.info_outline, size: 18, color: AppTheme.textSecondary),
                onPressed: () {
                  // Tooltip is usually enough; for touch users show a dialog.
                  showDialog<void>(
                    context: context,
                    builder: (ctx) {
                      return AlertDialog(
                        backgroundColor: AppTheme.surface,
                        title: Text(title, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                        content: Text(help!, style: const TextStyle(color: AppTheme.textSecondary, height: 1.35)),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('OK'),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
        if (trailing != null) trailing!,
      ],
    );

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        const SizedBox(height: 12),
        if (animateChild)
          ChartEntrance(identity: '$title|$subtitle|$summary', child: child)
        else
          child,
        if (summary != null && summary!.trim().isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            summary!,
            style: AppTheme.caption(t.bodySmall ?? const TextStyle()).copyWith(
              height: 1.35,
            ),
          ),
        ],
      ],
    );

    final wrapped = (summary != null && summary!.trim().isNotEmpty)
        ? Semantics(
            label: '$title. ${summary!.trim()}',
            child: content,
          )
        : content;

    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: wrapped,
    );
  }
}
