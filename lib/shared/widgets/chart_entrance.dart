import 'package:flutter/material.dart';

/// A subtle chart entrance animation (fade + slight lift).
///
/// Respects [MediaQuery.disableAnimations] (including the app's Reduce Motion).
class ChartEntrance extends StatelessWidget {
  final Widget child;

  /// Changes to [identity] cause the entrance animation to replay.
  final Object? identity;

  final Duration duration;
  final Curve curve;

  const ChartEntrance({
    super.key,
    required this.child,
    this.identity,
    this.duration = const Duration(milliseconds: 320),
    this.curve = Curves.easeOutCubic,
  });

  @override
  Widget build(BuildContext context) {
    final disableAnimations = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (disableAnimations) return child;

    return TweenAnimationBuilder<double>(
      key: ValueKey<Object?>(identity),
      duration: duration,
      curve: curve,
      tween: Tween<double>(begin: 0, end: 1),
      builder: (context, t, child) {
        final dy = (1 - t) * 10;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, dy),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}
