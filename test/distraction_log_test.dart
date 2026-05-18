import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:focus_flutter/shared/models/quest.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('addDistractionNote appends to session and logs event', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);

    notifier.addQuest(
      Quest(
        id: 'q_distraction_1',
        title: 'Distraction Quest',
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

    expect(notifier.startFocus('q_distraction_1'), isTrue);
    final activeId = container.read(userProvider).focus.activeSessionId;
    expect(activeId, isNotNull);

    notifier.addDistractionNote(activeId!, text: 'Phone: reply to Alex', atMs: 123456);

    final stats = container.read(userProvider);
    final session = stats.focus.openSessions.firstWhere((s) => s.id == activeId);
    expect(session.distractions, hasLength(1));
    expect(session.distractions.single.text, 'Phone: reply to Alex');
    expect(session.distractions.single.atMs, 123456);

    expect(
      stats.focusEvents.any((e) => e.type == 'distraction_note' && e.sessionId == activeId),
      isTrue,
    );
  });
}
