import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class HapticsService {
  static bool get _supported {
    if (kIsWeb) return false;
    // Desktop support is inconsistent; calling into HapticFeedback is safe but
    // may no-op. We keep it enabled to allow devices with support.
    return true;
  }

  static Future<void> _safe(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (_) {
      // Best-effort: haptics should never crash the app.
    }
  }

  static Future<void> playStart({required bool enabled}) async {
    if (!enabled || !_supported) return;
    await _safe(() => HapticFeedback.mediumImpact());
  }

  static Future<void> playPause({required bool enabled}) async {
    if (!enabled || !_supported) return;
    await _safe(() => HapticFeedback.selectionClick());
  }

  static Future<void> playComplete({required bool enabled}) async {
    if (!enabled || !_supported) return;

    // A slightly “punchier” pattern that still stays subtle.
    await _safe(() => HapticFeedback.heavyImpact());
    await _safe(() async {
      await Future<void>.delayed(const Duration(milliseconds: 55));
      await HapticFeedback.selectionClick();
    });
  }
}
