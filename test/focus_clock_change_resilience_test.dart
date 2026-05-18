import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:focus_flutter/shared/models/focus_session.dart';
import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('offerBreakForSession ignores negative segment durations (clock change resilience)', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addQuest(
      Quest(
        id: 'q_clock_1',
        title: 'Clock Quest',
        description: 'Test',
        reward: 'XP',
        progress: 0,
        difficulty: 'B',
        priority: 'B',
        expiry: '',
        expReward: 0,
        statPointsReward: 0,
        active: true,
        completed: false,
        expectedMinutes: 10,
        createdAt: 0,
      ),
    );

    expect(notifier.startFocus('q_clock_1'), isTrue);
    notifier.pauseFocus();

    final before = container.read(userProvider);
    final session = before.focus.openSessions.firstWhere((s) => s.questId == 'q_clock_1');

    final now = DateTime.now().millisecondsSinceEpoch;

    // Simulate a system clock change / bad data where one segment's end appears
    // earlier than its start. We should ignore that negative duration rather
    // than letting it cancel out legitimate focus time.
    final paused = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: 'paused',
      segments: [
        // Negative segment: start in the "future", end at now.
        FocusSegment(startMs: now + 200 * 60000, endMs: now),
        // Positive segment: 120 minutes.
        FocusSegment(startMs: now - 120 * 60000, endMs: now),
      ],
      nextBreakAtTotalMinutes: 60,
      breakOffers: 0,
      breaksTaken: 0,
      breaksSkipped: 0,
    );

    notifier.restoreOpenSession(paused);

    final offer = notifier.offerBreakForSession(session.id);
    expect(offer, isNotNull);

    final after = container.read(userProvider);
    final updated = after.focus.openSessions.firstWhere((s) => s.id == session.id);
    expect(updated.breakOffers, 1);
  });
}
