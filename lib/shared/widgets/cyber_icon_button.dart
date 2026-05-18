import 'package:flutter/material.dart';
import 'dart:math' as math;

import '../../config/theme.dart';

/// A compact, cyber-styled icon button for AppBars and tight UI.
///
/// This is intentionally *not* an [IconButton] so we can control visuals
/// consistently across platforms (Windows/Android/iOS/Web).
class CyberIconButton extends StatelessWidget {
  final String? tooltip;
  final VoidCallback? onPressed;
  final Widget icon;
  final double size;
  final EdgeInsets padding;
  final bool emphasized;

  const CyberIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 36,
    this.padding = const EdgeInsets.all(8),
    this.emphasized = false,
  });

  CyberIconButton.icon({
    super.key,
    required IconData iconData,
    required this.onPressed,
    this.tooltip,
    double iconSize = 18,
    Color? iconColor,
    this.size = 36,
    this.padding = const EdgeInsets.all(8),
    this.emphasized = false,
  }) : icon = Icon(iconData, size: iconSize, color: iconColor ?? AppTheme.textPrimary);

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;

    // Ensure minimum touch hit-target size per platform guidance.
    // Keep the compact default for desktop, but clamp to 44×44 on touch platforms.
    final platform = Theme.of(context).platform;
    final isTouchPlatform = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    final double effectiveSize = isTouchPlatform ? math.max(size, 44.0).toDouble() : size;

    final button = _InteractiveIconSurface(
      enabled: enabled,
      size: effectiveSize,
      padding: padding,
      emphasized: emphasized,
      onPressed: onPressed,
      child: Center(child: icon),
    );

    final t = tooltip?.trim();
    if (t == null || t.isEmpty) return button;

    // Tooltip provides hover help, but we also want an explicit semantics label
    // (and a tap action) so icon-only buttons are accessible on screen readers.
    return Tooltip(
      message: t,
      excludeFromSemantics: true,
      child: MergeSemantics(
        child: Semantics(
          button: true,
          enabled: enabled,
          label: t,
          onTap: enabled ? onPressed : null,
          child: button,
        ),
      ),
    );
  }
}

class _InteractiveIconSurface extends StatefulWidget {
  final bool enabled;
  final double size;
  final EdgeInsets padding;
  final bool emphasized;
  final VoidCallback? onPressed;
  final Widget child;

  const _InteractiveIconSurface({
    required this.enabled,
    required this.size,
    required this.padding,
    required this.emphasized,
    required this.onPressed,
    required this.child,
  });

  @override
  State<_InteractiveIconSurface> createState() => _InteractiveIconSurfaceState();
}

class _InteractiveIconSurfaceState extends State<_InteractiveIconSurface> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;
    final active = widget.enabled && (_hovered || _focused);

    final borderWidth = highContrast ? 2.0 : 1.0;

    final bgAlpha = widget.emphasized ? 0.55 : 0.35;
    final bg = AppTheme.background.withValues(alpha: active ? math.min(0.68, bgAlpha + 0.18) : bgAlpha);

    final baseBorder = (widget.emphasized ? AppTheme.primary : AppTheme.borderColor)
      .withValues(alpha: widget.enabled ? (highContrast ? 0.95 : 0.85) : 0.35);
    final border = active
      ? AppTheme.primary.withValues(alpha: widget.emphasized ? (highContrast ? 0.98 : 0.92) : (highContrast ? 0.88 : 0.75))
        : baseBorder;

    final shadow = widget.enabled && (widget.emphasized || active)
        ? [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: active ? (highContrast ? 0.28 : 0.22) : (highContrast ? 0.20 : 0.16)),
              blurRadius: active ? (highContrast ? 22 : 18) : (highContrast ? 16 : 14),
              spreadRadius: 1,
              offset: const Offset(0, 6),
            ),
          ]
        : null;

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: widget.enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: AnimatedScale(
        duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 110),
        scale: disableAnimations ? 1.0 : (_pressed ? 0.97 : 1.0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onPressed,
            onHighlightChanged: (v) => setState(() => _pressed = v),
            borderRadius: BorderRadius.circular(12),
            overlayColor: WidgetStateProperty.all(
              AppTheme.primary.withValues(alpha: widget.enabled ? (_pressed ? 0.14 : 0.08) : 0.0),
            ),
            child: AnimatedContainer(
              duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 140),
              curve: Curves.easeOutCubic,
              width: widget.size,
              height: widget.size,
              padding: widget.padding,
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border, width: borderWidth),
                boxShadow: shadow,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}
