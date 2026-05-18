import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/providers/user_provider.dart';
import 'package:focus_flutter/shared/services/fatigue_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('FatigueService', () {
    test('xpMultiplier endpoints', () {
      expect(FatigueService.xpMultiplier(0), closeTo(1.0, 1e-9));
      expect(FatigueService.xpMultiplier(100), closeTo(0.70, 1e-9));
      expect(FatigueService.xpMultiplier(999), closeTo(0.70, 1e-9));
      expect(FatigueService.xpMultiplier(-5), closeTo(1.0, 1e-9));
    });

    test('mpRecoveryMultiplier endpoints', () {
      expect(FatigueService.mpRecoveryMultiplier(0), closeTo(1.0, 1e-9));
      expect(FatigueService.mpRecoveryMultiplier(100), closeTo(0.55, 1e-9));
    });

    test('applyFatigueToFocusXp is monotonic decreasing with fatigue', () {
      const raw = 100;
      final low = FatigueService.applyFatigueToFocusXp(raw, fatigue: 10);
      final high = FatigueService.applyFatigueToFocusXp(raw, fatigue: 90);
      expect(low, greaterThan(high));
      expect(high, greaterThan(0));
    });

    test('offline idle recovery matches repeated tick application (small cases)', () {
      for (final startFatigue in <int>[0, 1, 19, 20, 21, 39, 40, 41, 59, 60, 61, 79, 80, 81, 100]) {
        for (final periods in <int>[0, 1, 2, 3, 5, 10, 25]) {
          var expected = FatigueService.clamp(startFatigue);
          for (var i = 0; i < periods; i++) {
            final step = FatigueService.fatigueRecoveryPerIdleTick(expected);
            expected = FatigueService.clamp(expected - step);
          }

          final actual = FatigueService.applyOfflineIdleRecovery(
            fatigue: startFatigue,
            periods: periods,
          );
          expect(actual, expected, reason: 'fatigue=$startFatigue periods=$periods');
        }
      }
    });
  });

  group('UserNotifier fatigue wiring', () {
    test('completeMission increases fatigue and reduces focus XP (custom session)', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(userProvider.notifier);

      // Create a deterministic custom session with known raw XP: 1 XP per minute.
      const questId = 'custom-fatigue';
      expect(notifier.startFocus(questId), isTrue);

      // Set a high fatigue baseline to ensure XP reduction is visible.
      notifier.state = notifier.state.copyWith(fatigue: 90);

      final before = container.read(userProvider);
      final beforeMp = before.mp;
      final beforeExp = before.exp;

      const minutes = 25;
      final log = notifier.completeMission(questId, minutes * 60 * 1000);

      final after = container.read(userProvider);

      final fatigueGain = FatigueService.fatigueGainForFocusMinutes(minutes);
      final expectedFatigue = FatigueService.clamp(90 + fatigueGain);
      expect(after.fatigue, expectedFatigue);

      final expectedEarnedXp = FatigueService.applyFatigueToFocusXp(
        minutes,
        fatigue: expectedFatigue,
      );

      expect(log, isNotNull);
      expect(log!.questId, questId);
      expect(log.earnedExp, expectedEarnedXp);
      expect(log.expectedMinutes, isNull);
      expect(log.deltaMinutes, isNull);
      expect(after.focus.history, isNotEmpty);
      expect(after.focus.history.last.questId, questId);
      expect(after.focus.history.last.earnedExp, expectedEarnedXp);

      final expectedMpDrain = FatigueService.mpDrainForFocusCompletion(
        minutes: minutes,
        fatigue: expectedFatigue,
      );
      expect(after.mp, (beforeMp - expectedMpDrain).clamp(0, after.maxMp));

      // Custom missions grant XP immediately via addExp (should not level up at such small numbers).
      expect(after.exp, beforeExp + expectedEarnedXp);
    });

    test('pause and break-taking recover fatigue instantly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(userProvider.notifier);

      const questId = 'custom-recover';
      expect(notifier.startFocus(questId), isTrue);

      notifier.state = notifier.state.copyWith(fatigue: 20);

      notifier.pauseFocus();
      var stats = container.read(userProvider);
      expect(stats.fatigue, 20 - FatigueService.fatigueRecoveryForPause());

      // Break taken recovers additional fatigue (session remains open).
      final sessionId = stats.focus.openSessions.firstWhere((s) => s.questId == questId).id;
      notifier.recordBreakTaken(sessionId);
      stats = container.read(userProvider);

      final expected = FatigueService.clamp(
        20 - FatigueService.fatigueRecoveryForPause() - FatigueService.fatigueRecoveryForBreakTaken(),
      );
      expect(stats.fatigue, expected);
    });
  });
}
