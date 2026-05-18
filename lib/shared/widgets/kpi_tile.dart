import 'package:flutter/material.dart';

import '../../config/theme.dart';
import 'cyber_card.dart';

/// Larger KPI tile (used above analytics charts).
class KpiTile extends StatelessWidget {
  final String label;
  final String value;
  final String? subtitle;
  final IconData? icon;
  final Color? accentColor;
  final String? help;

  const KpiTile({
    super.key,
    required this.label,
    required this.value,
    this.subtitle,
    this.icon,
    this.accentColor,
    this.help,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final accent = accentColor ?? AppTheme.primary;

    final valueStyle = AppTheme.tabularFigures(
      (t.displayMedium ?? const TextStyle()).copyWith(
        fontSize: 32,
        height: 1.0,
        fontWeight: FontWeight.w800,
        color: AppTheme.textPrimary,
      ),
    );

    final labelStyle = (t.labelMedium ?? const TextStyle()).copyWith(
      color: AppTheme.textSecondary.withValues(alpha: 0.95),
      letterSpacing: 0.35,
    );

    return CyberCard(
      padding: AppTheme.cardPaddingDense,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: accent.withValues(alpha: 0.95)),
                const SizedBox(width: 8),
              ],
              Expanded(child: Text(label, style: labelStyle)),
              if (help != null) ...[
                Tooltip(
                  message: help!,
                  waitDuration: const Duration(milliseconds: 350),
                  child: Semantics(
                    button: true,
                    label: 'What this means: $help',
                    child: IconButton(
                      icon: const Icon(Icons.info_outline, size: 18, color: AppTheme.textSecondary),
                      tooltip: 'What this means',
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (ctx) {
                            return AlertDialog(
                              backgroundColor: AppTheme.surface,
                              title: Text(label, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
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
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: valueStyle),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle!,
              style: (t.bodySmall ?? const TextStyle()).copyWith(
                color: AppTheme.textSecondary.withValues(alpha: 0.95),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
