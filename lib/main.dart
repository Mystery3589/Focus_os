import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:quick_actions/quick_actions.dart';

import 'config/theme.dart';
import 'config/routes.dart';
import 'shared/models/focus_session.dart';
import 'shared/providers/level_up_provider.dart';
import 'shared/providers/user_provider.dart';
import 'shared/providers/feature_flags.dart';
import 'shared/services/quick_actions_service.dart';
import 'shared/services/runtime_env_service.dart';
import 'shared/services/white_noise_service.dart';
import 'shared/widgets/level_up_modal.dart';
import 'shared/widgets/noise_overlay.dart';
import 'shared/widgets/dev_perf_overlay.dart';

void main() {
  // IMPORTANT: Keep binding initialization in the same Zone as runApp.
  // Otherwise Flutter prints a "Zone mismatch" warning and subtle bugs can occur.
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();

    // Load runtime `.env` (stored in app data). This enables changing certain
    // configuration values without rebuilding the app.
    await RuntimeEnvService.instance.init();

    // Ensure we always get a stack trace in logs on device.
    var printedFullRenderFlexOverflow = false;
    FlutterError.onError = (FlutterErrorDetails details) {
      FlutterError.presentError(details);
      final short = details.exceptionAsString();

      // Extra prints help when logs are truncated.
      // For RenderFlex overflows, print the *full* details once so we capture
      // the "relevant error-causing widget" file:line.
      if (!printedFullRenderFlexOverflow && short.contains('RenderFlex overflowed')) {
        printedFullRenderFlexOverflow = true;
        // ignore: avoid_print
        print(details.toString());
      } else {
        // ignore: avoid_print
        print('FlutterError: $short');
      }
      if (details.stack != null) {
        // ignore: avoid_print
        print(details.stack);
      }
    };

    PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
      // ignore: avoid_print
      print('Uncaught platform error: $error');
      // ignore: avoid_print
      print(stack);
      // Returning true prevents the error from being considered unhandled.
      return true;
    };

    runApp(const ProviderScope(child: MyApp()));
  }, (Object error, StackTrace stack) {
    // ignore: avoid_print
    print('Uncaught zoned error: $error');
    // ignore: avoid_print
    print(stack);
  });
}

class MyApp extends ConsumerStatefulWidget {
  const MyApp({super.key});

  @override
  ConsumerState<MyApp> createState() => _MyAppState();
}

class _MyAppState extends ConsumerState<MyApp> {
  static const _qaResumeFocus = 'resume_focus';
  static const _qaStartQuickFocus = 'start_quick_focus';
  static const _qaOpenMissions = 'open_missions';

  ProviderSubscription<WhiteNoiseSettings>? _whiteNoiseSub;
  ProviderSubscription<bool>? _fullscreenSub;

  void _applyFullscreen(bool enabled) {
    // Mobile platforms support SystemChrome UI mode changes.
    // On desktop this is mostly a no-op (still safe).
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _initQuickActions();

    // Keep white-noise playback running regardless of which page is currently visible.
    // The Focus screen should only update settings; playback is owned by the app shell.
    _whiteNoiseSub = ref.listenManual<WhiteNoiseSettings>(
      userProvider.select((s) => s.focus.settings.whiteNoise),
      (previous, next) {
        WhiteNoiseService.instance.apply(next);
      },
    );

    // Apply immediately on startup so if the user enabled white noise previously,
    // it starts without requiring navigation to the Focus screen.
    final cur = ref.read(userProvider).focus.settings.whiteNoise;
    WhiteNoiseService.instance.apply(cur);

    _fullscreenSub = ref.listenManual<bool>(
      userProvider.select((s) => s.ui.fullscreen),
      (previous, next) {
        _applyFullscreen(next);
      },
    );
    _applyFullscreen(ref.read(userProvider).ui.fullscreen);
  }

  @override
  void dispose() {
    _whiteNoiseSub?.close();
    _whiteNoiseSub = null;
    _fullscreenSub?.close();
    _fullscreenSub = null;
    super.dispose();
  }

  Future<void> _initQuickActions() async {
    await QuickActionsService.instance.init(onAction: (type) {
      switch (type) {
        case _qaResumeFocus:
          router.go('/focus');
          break;
        case _qaStartQuickFocus:
          router.go(
            Uri(
              path: '/focus',
              queryParameters: {
                'heading': 'Quick Focus',
                'autostart': '1',
              },
            ).toString(),
          );
          break;
        case _qaOpenMissions:
          router.go('/quests');
          break;
      }
    });

    await QuickActionsService.instance.setItems(const [
      ShortcutItem(
        type: _qaResumeFocus,
        localizedTitle: 'Resume Focus',
      ),
      ShortcutItem(
        type: _qaStartQuickFocus,
        localizedTitle: 'Start Quick Focus',
      ),
      ShortcutItem(
        type: _qaOpenMissions,
        localizedTitle: 'Open Missions',
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final levelUpEvent = ref.watch(levelUpProvider);
    final ui = ref.watch(userProvider.select((s) => s.ui));
    final reduceMotion = ui.reduceMotion;
    final highContrast = ui.highContrast;
    final compactDensity = ui.density.trim().toLowerCase() == 'compact';
    final devPerfOverlayEnabled = kDebugMode && ui.devPerfOverlay;

    ThemeData theme = AppTheme.darkTheme.copyWith(
      visualDensity: compactDensity ? VisualDensity.compact : VisualDensity.standard,
      extensions: <ThemeExtension<dynamic>>[
        AppUiDensity(compact: compactDensity),
      ],
    );

    // Apply user-selected font family if present; fall back to bundled Inter.
    final effectiveFont = ui.fontFamily?.isNotEmpty == true ? ui.fontFamily : 'Inter';
    if (effectiveFont != null && effectiveFont.isNotEmpty) {
      theme = theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamily: effectiveFont),
        primaryTextTheme: theme.primaryTextTheme.apply(fontFamily: effectiveFont),
      );
    }

    // High contrast mode: prefer stronger outlines and clearer component
    // boundaries, while keeping the overall cyber aesthetic.
    if (highContrast) {
      final hcOutline = AppTheme.textPrimary.withValues(alpha: 0.75);
      final cs = theme.colorScheme;

      theme = theme.copyWith(
        colorScheme: cs.copyWith(
          outline: hcOutline,
        ),
        dividerTheme: DividerThemeData(
          color: hcOutline.withValues(alpha: 0.55),
          thickness: 1.4,
          space: 1.0,
        ),
        cardTheme: theme.cardTheme.copyWith(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            side: BorderSide(color: hcOutline.withValues(alpha: 0.78), width: 1.4),
          ),
        ),
        tooltipTheme: theme.tooltipTheme.copyWith(
          decoration: BoxDecoration(
            color: AppTheme.surface2,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: hcOutline.withValues(alpha: 0.85), width: 1.4),
          ),
        ),
      );
    }

    return MaterialApp.router(
      title: 'Disciplo',
      debugShowCheckedModeBanner: false,
      theme: theme,
      showPerformanceOverlay: devPerfOverlayEnabled,
      routerConfig: router,
      builder: (context, child) {
        final mq = MediaQuery.maybeOf(context);
        final nextMq = mq?.copyWith(
                // Respect both OS-level disableAnimations AND the app's setting.
                disableAnimations: mq.disableAnimations || reduceMotion,
                // Respect both OS-level high-contrast AND the app's setting.
                highContrast: mq.highContrast || highContrast,
              );

        Widget app = Stack(
          children: [
            child ?? const SizedBox(),

            if (ui.noiseOverlay)
              const Positioned.fill(
                child: NoiseOverlay(opacity: 0.03),
              ),

            // Level-up modal overlay
            if (levelUpEvent != null && ref.watch(enableLevelingProvider))
              LevelUpModal(
                newLevel: levelUpEvent.newLevel,
                aiAllocatedPoints: levelUpEvent.aiAllocatedPoints,
                userBonusPoints: levelUpEvent.userBonusPoints,
                onDismiss: () {
                  ref.read(levelUpProvider.notifier).clearLevelUp();
                },
              ),
          ],
        );

        // Dev-only HUD: rebuild counter (complements showPerformanceOverlay).
        app = DevRebuildCounterOverlay(
          enabled: devPerfOverlayEnabled,
          child: app,
        );

        if (nextMq == null) return app;
        return MediaQuery(data: nextMq, child: app);
      },
    );
  }
}
