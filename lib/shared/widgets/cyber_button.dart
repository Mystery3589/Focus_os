
import 'package:flutter/material.dart';
import '../../config/theme.dart';

enum CyberButtonVariant {
  primary,
  outline,
  ghost,
}

class CyberButton extends StatelessWidget {
  final String text;
  final VoidCallback? onPressed;
  final CyberButtonVariant variant;
  final IconData? icon;
  final bool fullWidth;
  final bool isLoading;

  const CyberButton({
    super.key,
    required this.text,
    this.onPressed,
    this.variant = CyberButtonVariant.primary,
    this.icon,
    this.fullWidth = false,
    this.isLoading = false,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !isLoading;
    final highContrast = MediaQuery.maybeOf(context)?.highContrast ?? false;

    // Ensure reasonable touch hit-target size without bloating desktop layouts.
    final platform = Theme.of(context).platform;
    final isTouchPlatform = platform == TargetPlatform.android ||
        platform == TargetPlatform.iOS ||
        platform == TargetPlatform.fuchsia;
    final minHeight = isTouchPlatform ? 44.0 : 0.0;

    // Base style
    final baseStyle = ElevatedButton.styleFrom(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6.0),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      minimumSize: Size(0, minHeight),
      textStyle: const TextStyle(
        fontWeight: FontWeight.w500,
        fontSize: 14,
      ),
    );

    // Variant specific styles
    ButtonStyle style;
    Color iconColor;

    switch (variant) {
      case CyberButtonVariant.primary:
        style = baseStyle.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            final disabled = states.contains(WidgetState.disabled);
            return AppTheme.primary.withValues(alpha: disabled ? 0.45 : 1.0);
          }),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final disabled = states.contains(WidgetState.disabled);
            return Colors.black.withValues(alpha: disabled ? 0.55 : 1.0);
          }), // Text color on primary
        );
        iconColor = Colors.black;
        break;
      case CyberButtonVariant.outline:
        style = baseStyle.copyWith(
          backgroundColor: WidgetStateProperty.all(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final disabled = states.contains(WidgetState.disabled);
            return AppTheme.primary.withValues(alpha: disabled ? 0.55 : 1.0);
          }),
          side: WidgetStateProperty.resolveWith((states) {
            final disabled = states.contains(WidgetState.disabled);
            return BorderSide(
              color: AppTheme.primary.withValues(alpha: disabled ? 0.45 : 1.0),
              width: highContrast ? 2.0 : 1.0,
            );
          }),
          overlayColor: WidgetStateProperty.all(AppTheme.primary.withValues(alpha: 0.1)),
        );
        iconColor = AppTheme.primary;
        break;
      case CyberButtonVariant.ghost:
        style = baseStyle.copyWith(
          backgroundColor: WidgetStateProperty.all(Colors.transparent),
          foregroundColor: WidgetStateProperty.resolveWith((states) {
            final disabled = states.contains(WidgetState.disabled);
            return AppTheme.primary.withValues(alpha: disabled ? 0.55 : 1.0);
          }), // Or textPrimary?
          overlayColor: WidgetStateProperty.all(AppTheme.primary.withValues(alpha: 0.1)),
          elevation: WidgetStateProperty.all(0),
        );
        iconColor = AppTheme.primary; // Or textPrimary? Web app uses text-primary for ghost usually but specific context might differ
        break;
    }

    Widget content = LayoutBuilder(
      builder: (context, constraints) {
        // CyberButton can be placed inside a Row, where children often receive
        // unbounded width constraints. In that case, using Flexible/Expanded
        // would throw:
        //   "RenderFlex children have non-zero flex but incoming width constraints are unbounded."
        final hasBoundedWidth = constraints.hasBoundedWidth && constraints.maxWidth.isFinite;

        final textWidget = Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          softWrap: false,
          textAlign: TextAlign.center,
        );

        final label = hasBoundedWidth
            ? Flexible(child: textWidget)
            : ConstrainedBox(
                // Prevent a single long label from growing without bound when
                // our own width is unconstrained (common inside Row).
                constraints: const BoxConstraints(maxWidth: 260),
                child: textWidget,
              );

        return Row(
          mainAxisSize: hasBoundedWidth ? MainAxisSize.max : MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 16, color: iconColor),
              const SizedBox(width: 8),
            ],
            label,
          ],
        );
      },
    );

    if (fullWidth) {
      content = SizedBox(width: double.infinity, child: Center(child: content));
    }

    if (isLoading) {
      content = Stack(
        alignment: Alignment.center,
        children: [
          Opacity(opacity: 0.0, child: content),
          SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              valueColor: AlwaysStoppedAnimation<Color>(iconColor),
            ),
          ),
        ],
      );
    }

    return ElevatedButton(
      onPressed: enabled ? onPressed : null,
      style: style,
      child: content,
    );
  }
}
