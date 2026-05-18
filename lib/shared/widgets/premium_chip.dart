import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// Consistent styling for ChoiceChip/FilterChip across the app.
///
/// Goal: one place to tweak density, borders, and label typography.
class PremiumChoiceChip extends StatelessWidget {
  final bool selected;
  final String label;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final String? tooltip;

  /// When selected, override the default border.
  final BorderSide? selectedSide;

  /// When unselected, override the default border.
  final BorderSide? unselectedSide;

  final Color? selectedColor;
  final Color? unselectedColor;

  const PremiumChoiceChip({
    super.key,
    required this.selected,
    required this.label,
    required this.onSelected,
    this.icon,
    this.tooltip,
    this.selectedSide,
    this.unselectedSide,
    this.selectedColor,
    this.unselectedColor,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;

    final chip = ChoiceChip(
      selected: selected,
      label: icon == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: selected ? Colors.black : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Text(label),
              ],
            ),
      labelStyle: TextStyle(
        color: selected ? Colors.black : AppTheme.textSecondary,
        fontWeight: FontWeight.w800,
        fontSize: compact ? 11 : 12,
      ),
      selectedColor: selectedColor ?? AppTheme.primary,
      backgroundColor: unselectedColor ?? AppTheme.background,
      side: selected
          ? (selectedSide ?? BorderSide(color: AppTheme.primary.withValues(alpha: 0.35)))
          : (unselectedSide ?? const BorderSide(color: AppTheme.borderColor)),
      onSelected: onSelected,
    );

    final t = tooltip;
    if (t == null || t.trim().isEmpty) return chip;
    return Tooltip(message: t, child: chip);
  }
}

class PremiumFilterChip extends StatelessWidget {
  final bool selected;
  final String label;
  final ValueChanged<bool>? onSelected;
  final IconData? icon;
  final String? tooltip;
  final bool showCheckmark;

  final BorderSide? selectedSide;
  final BorderSide? unselectedSide;

  final Color? selectedColor;
  final Color? unselectedColor;

  const PremiumFilterChip({
    super.key,
    required this.selected,
    required this.label,
    required this.onSelected,
    this.icon,
    this.tooltip,
    this.showCheckmark = false,
    this.selectedSide,
    this.unselectedSide,
    this.selectedColor,
    this.unselectedColor,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;

    final chip = FilterChip(
      selected: selected,
      label: icon == null
          ? Text(label)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: selected ? Colors.black : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Text(label),
              ],
            ),
      labelStyle: TextStyle(
        color: selected ? Colors.black : AppTheme.textSecondary,
        fontWeight: FontWeight.w800,
        fontSize: compact ? 11 : 12,
      ),
      selectedColor: selectedColor ?? AppTheme.primary,
      backgroundColor: unselectedColor ?? AppTheme.background,
      side: selected
          ? (selectedSide ?? BorderSide(color: AppTheme.primary.withValues(alpha: 0.35)))
          : (unselectedSide ?? const BorderSide(color: AppTheme.borderColor)),
      onSelected: onSelected,
      showCheckmark: showCheckmark,
    );

    final t = tooltip;
    if (t == null || t.trim().isEmpty) return chip;
    return Tooltip(message: t, child: chip);
  }
}
