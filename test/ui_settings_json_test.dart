import 'package:flutter_test/flutter_test.dart';
import 'package:focus_flutter/shared/models/user_stats.dart';

void main() {
  test('UiSettings JSON round-trip with fontFamily', () {
    final src = UiSettings(
      fullscreen: true,
      reduceMotion: true,
      highContrast: false,
      hapticsEnabled: true,
      devPerfOverlay: false,
      density: 'compact',
      noiseOverlay: true,
      desktopNav: 'sidebar',
      fontFamily: 'CustomFont',
    );

    final json = src.toJson();
    final restored = UiSettings.fromJson(json);

    expect(restored.fullscreen, src.fullscreen);
    expect(restored.reduceMotion, src.reduceMotion);
    expect(restored.hapticsEnabled, src.hapticsEnabled);
    expect(restored.density, src.density);
    expect(restored.desktopNav, src.desktopNav);
    expect(restored.fontFamily, src.fontFamily);
  });
}
