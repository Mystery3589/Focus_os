import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Dev-only overlay that shows a lightweight rebuild counter HUD.
///
/// This is intended to complement Flutter's built-in [PerformanceOverlay]
/// (enabled via MaterialApp.showPerformanceOverlay).
///
/// Safe no-op in release/profile builds.
class DevRebuildCounterOverlay extends StatefulWidget {
  final bool enabled;
  final Widget child;

  const DevRebuildCounterOverlay({
    super.key,
    required this.enabled,
    required this.child,
  });

  @override
  State<DevRebuildCounterOverlay> createState() => _DevRebuildCounterOverlayState();
}

class _DevRebuildCounterOverlayState extends State<DevRebuildCounterOverlay> {
  void Function(Element element, bool isBuild)? _previousOnRebuild;
  Timer? _ticker;

  int _rebuildsThisSecond = 0;
  final ValueNotifier<int> _rebuildsPerSecond = ValueNotifier<int>(0);

  @override
  void initState() {
    super.initState();
    _syncEnabled();
  }

  @override
  void didUpdateWidget(covariant DevRebuildCounterOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled != widget.enabled) {
      _syncEnabled();
    }
  }

  void _syncEnabled() {
    if (!kDebugMode) return;

    if (widget.enabled) {
      // Preserve any existing callback (e.g. DevTools) and chain ours.
      _previousOnRebuild = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, isBuild) {
        _previousOnRebuild?.call(element, isBuild);
        _rebuildsThisSecond++;
      };

      _ticker?.cancel();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        _rebuildsPerSecond.value = _rebuildsThisSecond;
        _rebuildsThisSecond = 0;
      });
      return;
    }

    // Disable.
    _ticker?.cancel();
    _ticker = null;

    if (debugOnRebuildDirtyWidget == null) {
      // Nothing to restore.
      _previousOnRebuild = null;
      return;
    }

    // Restore the previous callback if we had one.
    debugOnRebuildDirtyWidget = _previousOnRebuild;
    _previousOnRebuild = null;
  }

  @override
  void dispose() {
    if (kDebugMode) {
      // Ensure we don't leak the callback / timer.
      if (widget.enabled) {
        debugOnRebuildDirtyWidget = _previousOnRebuild;
      }
      _ticker?.cancel();
    }

    _ticker = null;
    _previousOnRebuild = null;
    _rebuildsPerSecond.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode || !widget.enabled) return widget.child;

    final theme = Theme.of(context);

    return Stack(
      children: [
        widget.child,
        Positioned(
          right: 10,
          bottom: 10,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.outline.withValues(alpha: 0.55)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: ValueListenableBuilder<int>(
                  valueListenable: _rebuildsPerSecond,
                  builder: (context, rps, _) {
                    return Text(
                      'Rebuilds/s: $rps',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w800,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
