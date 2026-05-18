import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('level-up increases maxFatigue cap', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    final before = container.read(userProvider);
    expect(before.level, 1);
    expect(before.maxFatigue, 100);

    notifier.addExp(before.expToNextLevel);

    final after = container.read(userProvider);
    expect(after.level, 2);
    expect(after.maxFatigue, 102);
  });

  test('break offers can be suggested during running sessions when enabled', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    const sessionId = 'custom-break-running';
    final ok = notifier.startFocus(sessionId, heading: 'Deep work');
    expect(ok, true);

    final s0 = container.read(userProvider);
    final session = s0.focus.openSessions.firstWhere((s) => s.id == sessionId);
    expect(session.status, 'running');

    // Make break due immediately and keep break settings enabled.
    final updated = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: session.status,
      segments: session.segments,
      deviceId: session.deviceId,
      deviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: session.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: 0,
      breakOffers: session.breakOffers,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    notifier.state = notifier.state.copyWith(
      focus: FocusState(
        activeSessionId: sessionId,
        openSessions: [updated],
        history: notifier.state.focus.history,
        settings: notifier.state.focus.settings.copyWith(
          breaks: notifier.state.focus.settings.breaks.copyWith(
            enabled: true,
            minIntervalMinutes: 10,
            maxIntervalMinutes: 10,
          ),
        ),
      ),
    );

    // Not allowed by default for running sessions.
    final blocked = notifier.offerBreakForSession(sessionId);
    expect(blocked, isNull);

    // Allowed when explicitly enabled.
    final offer = notifier.offerBreakForSession(sessionId, allowDuringRunning: true);
    expect(offer, isNotNull);

    // But if the user disables running-session offers in settings, they should
    // be blocked even when allowDuringRunning is requested.
    notifier.state = notifier.state.copyWith(
      focus: notifier.state.focus.copyWith(
        settings: notifier.state.focus.settings.copyWith(
          aiDirector: notifier.state.focus.settings.aiDirector.copyWith(
            allowBreakOffersDuringRunning: false,
          ),
        ),
      ),
    );

    final blockedBySetting = notifier.offerBreakForSession(sessionId, allowDuringRunning: true);
    expect(blockedBySetting, isNull);
  });
}
