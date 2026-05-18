import 'dart:math';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

/// Subtle static grain/noise overlay.
///
/// This is intentionally deterministic (no animation) to avoid shimmer.
/// Use very low opacity (e.g. 0.02–0.05).
class NoiseOverlay extends StatelessWidget {
  final double opacity;

  const NoiseOverlay({
    super.key,
    this.opacity = 0.03,
  });

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: RepaintBoundary(
        child: Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: const CustomPaint(
            painter: _NoisePainter(seed: 1337),
            child: SizedBox.expand(),
          ),
        ),
      ),
    );
  }
}

class _NoisePainter extends CustomPainter {
  final int seed;

  const _NoisePainter({required this.seed});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    // Adaptive point count: enough to read as texture but remain cheap.
    final area = size.width * size.height;
    final count = area.isFinite
        ? (area / 9000).round().clamp(500, 2600)
        : 1200;

    final rng = Random(seed);

    // Use soft light so it reads as grain rather than "snow".
    final paint = Paint()
      ..blendMode = BlendMode.softLight
      ..strokeCap = StrokeCap.square
      ..strokeWidth = 1.0;

    for (var i = 0; i < count; i++) {
      final x = rng.nextDouble() * size.width;
      final y = rng.nextDouble() * size.height;
      // Vary alpha slightly per point; keep extremely low.
      final a = 10 + rng.nextInt(18); // 10..27 (out of 255)
      final v = 180 + rng.nextInt(55); // 180..234
      paint.color = Color.fromARGB(a, v, v, v);
      canvas.drawPoints(PointMode.points, [Offset(x, y)], paint);
    }
  }

  @override
  bool shouldRepaint(covariant _NoisePainter oldDelegate) {
    return oldDelegate.seed != seed;
  }
}
