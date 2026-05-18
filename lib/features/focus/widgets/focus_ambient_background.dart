import 'package:flutter/material.dart';

import '../../../config/theme.dart';

enum FocusAmbientMode {
  idle,
  running,
  paused,
  runningRemote,
}

class FocusAmbientBackground extends StatelessWidget {
  final FocusAmbientMode mode;

  const FocusAmbientBackground({
    super.key,
    required this.mode,
  });

  bool _reduceMotion(BuildContext context) {
    final mq = MediaQuery.maybeOf(context);
    return (mq?.disableAnimations ?? false) || (mq?.accessibleNavigation ?? false);
  }

  List<Color> _colorsFor(FocusAmbientMode m) {
    return switch (m) {
      FocusAmbientMode.running => [
          Colors.greenAccent.withValues(alpha: 0.18),
          AppTheme.primary.withValues(alpha: 0.06),
          Colors.transparent,
        ],
      FocusAmbientMode.paused => [
          AppTheme.secondary.withValues(alpha: 0.18),
          AppTheme.secondary.withValues(alpha: 0.06),
          Colors.transparent,
        ],
      FocusAmbientMode.runningRemote => [
          AppTheme.primary.withValues(alpha: 0.14),
          AppTheme.primary.withValues(alpha: 0.05),
          Colors.transparent,
        ],
      FocusAmbientMode.idle => const [Colors.transparent, Colors.transparent, Colors.transparent],
    };
  }

  @override
  Widget build(BuildContext context) {
    if (mode == FocusAmbientMode.idle || _reduceMotion(context)) {
      return const SizedBox.shrink(key: ValueKey('focusAmbientBackground-disabled'));
    }

    final colors = _colorsFor(mode);

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 900),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          child: Container(
            key: ValueKey('focusAmbientBackground-${mode.name}'),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: colors,
                stops: const [0.0, 0.55, 1.0],
              ),
            ),
            child: Container(
              // Extra soft “glow” centered behind the timer.
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: const Alignment(0.0, -0.35),
                  radius: 1.05,
                  colors: [
                    colors.first.withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.9],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
