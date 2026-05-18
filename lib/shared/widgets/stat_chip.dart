import 'package:flutter/material.dart';
import '../../config/theme.dart';

/// Small dashboard chip: label + value + optional delta.
///
/// Use for compact KPIs (Today row, quick analytics, headers).
class StatChip extends StatelessWidget {
  final String label;
  final String value;
  final String? delta;
  final IconData? icon;
  final Color? accentColor;

  const StatChip({
    super.key,
    required this.label,
    required this.value,
    this.delta,
    this.icon,
    this.accentColor,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final accent = accentColor ?? AppTheme.primary;

    final valueStyle = AppTheme.tabularFigures(
      (t.titleMedium ?? const TextStyle()).copyWith(
        color: AppTheme.textPrimary,
        fontWeight: FontWeight.w800,
      ),
    );

    final labelStyle = (t.labelSmall ?? const TextStyle()).copyWith(
      color: AppTheme.textSecondary.withValues(alpha: 0.95),
    );

    final deltaStyle = (t.labelSmall ?? const TextStyle()).copyWith(
      color: accent.withValues(alpha: 0.95),
      fontWeight: FontWeight.w800,
      letterSpacing: 0.2,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.cardBg.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 18, color: accent.withValues(alpha: 0.95)),
            const SizedBox(width: 8),
          ],
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: labelStyle),
              const SizedBox(height: 2),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value, style: valueStyle),
                  if (delta != null && delta!.trim().isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: accent.withValues(alpha: 0.22)),
                      ),
                      child: Text(delta!, style: deltaStyle),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
