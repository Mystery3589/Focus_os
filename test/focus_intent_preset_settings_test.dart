import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';

void main() {
  group('FocusSettings.intentPreset', () {
    test('defaultSettings() uses study', () {
      final s = FocusSettings.defaultSettings();
      expect(s.intentPreset, 'study');
    });

    test('fromJson() defaults to study when missing (backward compatible)', () {
      final json = FocusSettings.defaultSettings().toJson();
      json.remove('intentPreset');

      final s = FocusSettings.fromJson(json);
      expect(s.intentPreset, 'study');
    });

    test('fromJson() normalizes invalid intentPreset to study', () {
      final json = FocusSettings.defaultSettings().toJson();
      json['intentPreset'] = 'invalid_value';

      final s = FocusSettings.fromJson(json);
      expect(s.intentPreset, 'study');
    });

    test('toJson() roundtrips known values', () {
      for (final v in ['deep_work', 'study', 'custom']) {
        final original = FocusSettings.defaultSettings().copyWith(intentPreset: v);
        final roundtripped = FocusSettings.fromJson(original.toJson());
        expect(roundtripped.intentPreset, v);
      }
    });
  });
}
