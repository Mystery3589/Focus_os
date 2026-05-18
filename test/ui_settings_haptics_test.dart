import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/user_stats.dart';
import 'package:focus_flutter/shared/services/haptics_service.dart';

void main() {
  test('UiSettings JSON roundtrip preserves hapticsEnabled', () {
    const ui = UiSettings(
      fullscreen: false,
      reduceMotion: true,
      highContrast: true,
      hapticsEnabled: true,
      devPerfOverlay: true,
      density: 'comfortable',
      noiseOverlay: true,
      desktopNav: 'auto',
    );

    final restored = UiSettings.fromJson(ui.toJson());

    expect(restored.reduceMotion, true);
    expect(restored.highContrast, true);
    expect(restored.hapticsEnabled, true);
    expect(restored.devPerfOverlay, true);
    expect(restored.noiseOverlay, true);
    expect(restored.density, 'comfortable');
  });

  test('UiSettings.fromJson defaults hapticsEnabled to false', () {
    final restored = UiSettings.fromJson({'fullscreen': true});
    expect(restored.fullscreen, true);
    expect(restored.hapticsEnabled, false);
  });

  test('UiSettings.fromJson defaults highContrast to false', () {
    final restored = UiSettings.fromJson({'fullscreen': true});
    expect(restored.fullscreen, true);
    expect(restored.highContrast, false);
  });

  test('UiSettings.fromJson defaults devPerfOverlay to false', () {
    final restored = UiSettings.fromJson({'fullscreen': true});
    expect(restored.fullscreen, true);
    expect(restored.devPerfOverlay, false);
  });

  test('HapticsService never throws (best-effort)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();

    await HapticsService.playStart(enabled: false);
    await HapticsService.playPause(enabled: false);
    await HapticsService.playComplete(enabled: false);

    // Enabled calls may no-op (or throw internally on some platforms), but should
    // never surface an exception.
    await HapticsService.playStart(enabled: true);
    await HapticsService.playPause(enabled: true);
    await HapticsService.playComplete(enabled: true);
  });
}
