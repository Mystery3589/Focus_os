import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// A subtle 1px horizontal divider with a soft gradient.
///
/// Useful for premium "panel" separation without heavy visual weight.
class HairlineGradientDivider extends StatelessWidget {
  final EdgeInsetsGeometry margin;
  final double height;

  const HairlineGradientDivider({
    super.key,
    this.margin = EdgeInsets.zero,
    this.height = 1,
  });

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.borderColor.withValues(alpha: 0.7);

    return Padding(
      padding: margin,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [
                base.withValues(alpha: 0),
                base,
                base.withValues(alpha: 0),
              ],
              stops: const [0, 0.5, 1],
            ),
          ),
        ),
      ),
    );
  }
}
