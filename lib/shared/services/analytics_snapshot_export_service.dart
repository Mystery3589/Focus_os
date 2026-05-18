import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'snapshot_png_saver.dart';

class AnalyticsSnapshotExportService {
  static Future<Uint8List?> capturePng(
    GlobalKey repaintBoundaryKey, {
    double pixelRatio = 3.0,
  }) async {
    final ctx = repaintBoundaryKey.currentContext;
    if (ctx == null) return null;

    final render = ctx.findRenderObject();
    if (render is! RenderRepaintBoundary) return null;

    // Ensure the boundary is painted.
    if (render.debugNeedsPaint) {
      await WidgetsBinding.instance.endOfFrame;
    }

    final ui.Image img = await render.toImage(pixelRatio: pixelRatio);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) return null;
    return data.buffer.asUint8List();
  }

  static String defaultFileName({DateTime? now}) {
    final d = now ?? DateTime.now();
    String two(int v) => v < 10 ? '0$v' : '$v';
    return 'disciplo_analytics_${d.year}${two(d.month)}${two(d.day)}_${two(d.hour)}${two(d.minute)}.png';
  }

  static Future<String?> saveSnapshotPng(
    GlobalKey repaintBoundaryKey, {
    String? suggestedFileName,
    double pixelRatio = 3.0,
  }) async {
    final bytes = await capturePng(repaintBoundaryKey, pixelRatio: pixelRatio);
    if (bytes == null) return null;

    final fileName = suggestedFileName ?? defaultFileName();

    // On web, our saver is stubbed (returns null).
    final path = await savePngBytes(bytes: bytes, suggestedFileName: fileName);
    debugPrint('Snapshot saved: $path');
    return path;
  }
}
