import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/white_noise_service.dart';

void main() {
  test('thunderstorm preset prefers the bundled thunderstorm mp3', () {
    expect(
      WhiteNoiseService.thunderstormAssetCandidates,
      <String>['audio/thunderstorm.mp3'],
    );
  });
}
