import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/wellbeing_state.dart';

void main() {
  group('WellbeingState', () {
    test('initial is 50/50', () {
      expect(WellbeingState.initial.bodyPct, 50);
      expect(WellbeingState.initial.mindPct, 50);
    });

    test('fromJson clamps percentages', () {
      final s = WellbeingState.fromJson({
        'bodyPct': 999,
        'mindPct': -10,
      });
      expect(s.bodyPct, 100);
      expect(s.mindPct, 0);
    });

    test('fromJson supports legacy keys body/mind', () {
      final s = WellbeingState.fromJson({
        'body': 60,
        'mind': 40,
      });
      expect(s.bodyPct, 60);
      expect(s.mindPct, 40);
    });

    test('copyWith clamps and can clear optional fields', () {
      final s = WellbeingState.initial.copyWith(
        bodyPct: 101,
        lastAiError: 'oops',
      );
      expect(s.bodyPct, 100);
      expect(s.lastAiError, 'oops');

      final cleared = s.copyWith(lastAiError: null);
      expect(cleared.lastAiError, isNull);
    });
  });
}
