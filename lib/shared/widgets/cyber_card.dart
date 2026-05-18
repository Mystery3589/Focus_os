
import 'package:flutter/material.dart';
import '../../config/theme.dart';

enum CyberCardVariant {
  /// Default surface card: one subtle border, soft shadow.
  standard,

  /// Hero/emphasis card: slightly brighter border + a touch more glow.
  hero,
}

class CyberCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final CyberCardVariant variant;
  final bool showCornerAccents;
  final Color? borderColor;
  final Color? backgroundColor;

  const CyberCard({
    super.key,
    required this.child,
    this.padding = AppTheme.cardPaddingStandard,
    this.onTap,
    this.onLongPress,
    this.variant = CyberCardVariant.standard,
    this.showCornerAccents = false,
    this.borderColor,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(AppTheme.radiusCard);
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;
    final borderWidth = highContrast ? 2.0 : 1.0;

    // Titan-style restraint: one border, soft surface, minimal glow.
    final computedBorder = borderColor ?? switch (variant) {
      CyberCardVariant.standard => AppTheme.borderColor.withValues(alpha: highContrast ? 0.85 : 0.55),
      CyberCardVariant.hero => AppTheme.primary.withValues(alpha: highContrast ? 0.42 : 0.26),
    };
    final shadow = switch (variant) {
      CyberCardVariant.standard => AppTheme.primary.withValues(alpha: highContrast ? 0.10 : 0.07),
      CyberCardVariant.hero => AppTheme.primary.withValues(alpha: highContrast ? 0.16 : 0.12),
    };

    final decoration = BoxDecoration(
      borderRadius: radius,
      border: Border.all(color: computedBorder, width: borderWidth),
      color: backgroundColor ?? (variant == CyberCardVariant.standard ? AppTheme.surface.withValues(alpha: 0.86) : null),
      gradient: backgroundColor != null
          ? null
          : (variant == CyberCardVariant.hero
              ? LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    AppTheme.surface2.withValues(alpha: 0.90),
                    AppTheme.surface.withValues(alpha: 0.78),
                  ],
                )
              : null),
      boxShadow: [
        BoxShadow(
          color: shadow,
          blurRadius: variant == CyberCardVariant.hero ? 18 : 14,
          offset: const Offset(0, 6),
        ),
      ],
    );

    Widget contents = Stack(
      children: [
        Padding(padding: padding, child: child),
        if (showCornerAccents) ...[
          _buildCorner(top: 0, left: 0, isTop: true, isLeft: true),
          _buildCorner(top: 0, right: 0, isTop: true, isLeft: false),
          _buildCorner(bottom: 0, left: 0, isTop: false, isLeft: true),
          _buildCorner(bottom: 0, right: 0, isTop: false, isLeft: false),
        ],
      ],
    );

    // Use InkWell when interactive to get hover/focus polish on desktop/web.
    if (onTap != null || onLongPress != null) {
      return _InteractiveCyberCard(
        radius: radius,
        baseDecoration: decoration,
        variant: variant,
        borderWidth: borderWidth,
        onTap: onTap,
        onLongPress: onLongPress,
        child: contents,
      );
    }

    return Container(decoration: decoration, child: contents);
  }

  Widget _buildCorner({double? top, double? bottom, double? left, double? right, required bool isTop, required bool isLeft}) {
    const size = 20.0;
    const thickness = 2.0;
    
    return Positioned(
      top: top,
      bottom: bottom,
      left: left,
      right: right,
      child: SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CornerPainter(
            color: AppTheme.primary,
            thickness: thickness,
            isTop: isTop,
            isLeft: isLeft,
          ),
        ),
      ),
    );
  }
}

class _InteractiveCyberCard extends StatefulWidget {
  final BorderRadius radius;
  final BoxDecoration baseDecoration;
  final CyberCardVariant variant;
  final double borderWidth;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;

  const _InteractiveCyberCard({
    required this.radius,
    required this.baseDecoration,
    required this.variant,
    required this.borderWidth,
    this.onTap,
    this.onLongPress,
    required this.child,
  });

  @override
  State<_InteractiveCyberCard> createState() => _InteractiveCyberCardState();
}

class _InteractiveCyberCardState extends State<_InteractiveCyberCard> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = _hovered || _focused;
    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;

    final baseBorder = widget.baseDecoration.border as Border?;
    final baseBorderColor = baseBorder?.top.color ?? AppTheme.borderColor;
    final borderColor = active
      ? AppTheme.primary.withValues(alpha: widget.variant == CyberCardVariant.hero ? (highContrast ? 0.52 : 0.34) : (highContrast ? 0.44 : 0.28))
        : baseBorderColor;

    final baseShadow = (widget.baseDecoration.boxShadow?.isNotEmpty ?? false)
        ? widget.baseDecoration.boxShadow!.first
        : BoxShadow(color: Colors.black.withValues(alpha: 0.0));

    final glowAlpha = widget.variant == CyberCardVariant.hero
        ? (highContrast ? 0.24 : 0.18)
        : (highContrast ? 0.19 : 0.14);
    final shadow = active
        ? [
            baseShadow,
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: glowAlpha),
              blurRadius: widget.variant == CyberCardVariant.hero ? (highContrast ? 26 : 22) : (highContrast ? 22 : 18),
              offset: const Offset(0, 10),
            ),
          ]
        : widget.baseDecoration.boxShadow;

    final decoration = widget.baseDecoration.copyWith(
      border: Border.all(color: borderColor, width: widget.borderWidth),
      boxShadow: shadow,
    );

    return FocusableActionDetector(
      onShowHoverHighlight: (v) => setState(() => _hovered = v),
      onShowFocusHighlight: (v) => setState(() => _focused = v),
      mouseCursor: SystemMouseCursors.click,
      child: AnimatedScale(
        duration: disableAnimations ? Duration.zero : const Duration(milliseconds: 120),
        scale: disableAnimations ? 1.0 : (_pressed ? 0.992 : 1.0),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: decoration,
            child: InkWell(
              borderRadius: widget.radius,
              overlayColor: WidgetStateProperty.all(
                AppTheme.primary.withValues(alpha: _pressed ? 0.10 : 0.06),
              ),
              onHighlightChanged: (v) => setState(() => _pressed = v),
              onTap: widget.onTap,
              onLongPress: widget.onLongPress,
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

class _CornerPainter extends CustomPainter {
  final Color color;
  final double thickness;
  final bool isTop;
  final bool isLeft;

  _CornerPainter({
    required this.color,
    required this.thickness,
    required this.isTop,
    required this.isLeft,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.square;

    final path = Path();
    
    if (isTop && isLeft) {
      path.moveTo(0, size.height);
      path.lineTo(0, 0);
      path.lineTo(size.width, 0);
    } else if (isTop && !isLeft) {
      path.moveTo(0, 0);
      path.lineTo(size.width, 0);
      path.lineTo(size.width, size.height);
    } else if (!isTop && isLeft) {
      path.moveTo(0, 0);
      path.lineTo(0, size.height);
      path.lineTo(size.width, size.height);
    } else if (!isTop && !isLeft) {
      path.moveTo(size.width, 0);
      path.lineTo(size.width, size.height);
      path.lineTo(0, size.height);
    }

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
