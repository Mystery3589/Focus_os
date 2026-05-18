import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  test('importUserStatsJson preserves existing name when incoming name empty', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    // Set initial name
    notifier.state = notifier.state.copyWith(name: 'Alice');

    final incoming = '{"name":"","focus":{},"hp":10,"mp":5,"fatigue":0,"maxHp":10,"maxMp":5,"maxFatigue":10,"aiInbox":[],"principles":[],"finance":{"accounts":[],"transactions":[]},"quest":{},"workout":{},"userEvents":[],"focusEvents":[] }';

    final ok = await notifier.importUserStatsJson(incoming);
    expect(ok, true);
    expect(notifier.state.name, 'Alice');
  });
}
