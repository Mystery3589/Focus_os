import 'package:flutter/material.dart';

import '../../config/theme.dart';
import 'cyber_card.dart';

/// Premium “coach-style” list card (highlights / recommendations).
class InsightListCard extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<String> items;
  final String emptyText;
  final IconData? icon;
  final Color? accentColor;

  const InsightListCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.items,
    this.emptyText = 'Nothing to show yet.',
    this.icon,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final accent = accentColor ?? AppTheme.primary;

    final titleStyle = (t.titleMedium ?? const TextStyle()).copyWith(
      color: AppTheme.textPrimary,
      fontWeight: FontWeight.w800,
      letterSpacing: 0.2,
    );

    final subtitleStyle = (t.bodySmall ?? const TextStyle()).copyWith(
      color: AppTheme.textSecondary.withValues(alpha: 0.95),
      height: 1.25,
    );

    final itemStyle = (t.bodyMedium ?? const TextStyle()).copyWith(
      color: AppTheme.textPrimary,
      height: 1.25,
    );

    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: accent.withValues(alpha: 0.22)),
                  ),
                  child: Icon(icon, size: 16, color: accent.withValues(alpha: 0.95)),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(child: Text(title, style: titleStyle)),
            ],
          ),
          if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(subtitle!, style: subtitleStyle),
          ],
          const SizedBox(height: 12),
          if (items.isEmpty)
            Text(emptyText, style: subtitleStyle)
          else
            ...items.map(
              (text) => Padding(
                padding: const EdgeInsets.only(bottom: 10.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 7),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.95),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(text, style: itemStyle)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
