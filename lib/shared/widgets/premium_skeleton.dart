import 'package:flutter/material.dart';

import '../../config/theme.dart';

/// A lightweight, dependency-free skeleton loader with an optional shimmer.
///
/// Use this for “premium” loading states inside cards/panels so the UI doesn’t
/// feel like it pops from empty → content.
class PremiumSkeleton extends StatefulWidget {
  final double? width;
  final double height;
  final BorderRadius borderRadius;
  final bool shimmer;

  const PremiumSkeleton({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = const BorderRadius.all(Radius.circular(10)),
    this.shimmer = true,
  });

  const PremiumSkeleton.line({
    super.key,
    this.width,
    this.height = 12,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.shimmer = true,
  });

  const PremiumSkeleton.block({
    super.key,
    this.width,
    this.height = 120,
    this.borderRadius = const BorderRadius.all(Radius.circular(12)),
    this.shimmer = true,
  });

  @override
  State<PremiumSkeleton> createState() => _PremiumSkeletonState();
}

class _PremiumSkeletonState extends State<PremiumSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  bool get _disableAnimations => MediaQuery.maybeOf(context)?.disableAnimations ?? false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    final shouldAnimate = widget.shimmer && !_disableAnimations;
    if (shouldAnimate) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      if (_controller.isAnimating) _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.borderColor.withValues(alpha: 0.34);
    final highlight = AppTheme.surface2.withValues(alpha: 0.70);

    Widget boxFor(double t) {
      // Shift the highlight band across the element.
      final dx = (t * 2.0) - 1.0; // -1..1
      final gradient = LinearGradient(
        begin: Alignment(-1.2 + dx, -0.2),
        end: Alignment(1.2 + dx, 0.2),
        colors: [
          base,
          highlight,
          base,
        ],
        stops: const [0.25, 0.5, 0.75],
      );

      return Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          borderRadius: widget.borderRadius,
          gradient: widget.shimmer && !_disableAnimations ? gradient : null,
          color: widget.shimmer && !_disableAnimations ? null : base,
        ),
      );
    }

    if (!widget.shimmer || _disableAnimations) {
      return ClipRRect(
        borderRadius: widget.borderRadius,
        child: boxFor(0.0),
      );
    }

    return ClipRRect(
      borderRadius: widget.borderRadius,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return boxFor(_controller.value);
        },
      ),
    );
  }
}

class PremiumSkeletonColumn extends StatelessWidget {
  final int lines;
  final double lineHeight;
  final double gap;
  final bool shimmer;

  const PremiumSkeletonColumn({
    super.key,
    this.lines = 4,
    this.lineHeight = 12,
    this.gap = 10,
    this.shimmer = true,
  });

  @override
  Widget build(BuildContext context) {
    // Slightly varied line widths feel more natural.
    final widths = <double>[1.0, 0.78, 0.92, 0.64, 0.86, 0.72];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (int i = 0; i < lines; i++) ...[
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: widths[i % widths.length],
              child: PremiumSkeleton.line(height: lineHeight, shimmer: shimmer),
            ),
          ),
          if (i != lines - 1) SizedBox(height: gap),
        ],
      ],
    );
  }
}
