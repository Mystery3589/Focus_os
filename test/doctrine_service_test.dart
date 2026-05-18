import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/focus_event.dart';
import 'package:focus_flutter/shared/models/habit.dart';
import 'package:focus_flutter/shared/models/principle.dart';
import 'package:focus_flutter/shared/models/principle_rule.dart';
import 'package:focus_flutter/shared/services/doctrine_service.dart';

void main() {
  test('interpretPrinciple maps "no breaks"', () {
    final interp = DoctrineService.interpretPrinciple(text: 'No breaks during focus', habits: const []);
    expect(interp.rule.kind, DoctrineService.ruleNoBreakTakenDuringFocus);
  });

  test('evaluateOnFocusEvent logs violation for break_taken', () {
    var id = 0;
    String uuid() => 'id-${id++}';

    final p = Principle(
      id: 'p1',
      title: 'No breaks during focus',
      notes: null,
      strictness: 3,
      active: true,
      createdAtMs: 1,
      rule: const PrincipleRule(kind: DoctrineService.ruleNoBreakTakenDuringFocus, params: {}),
      lastTriggeredAtMs: null,
      lastNotifiedAtMs: null,
    );

    final e = FocusEvent(id: 'f1', type: 'break_taken', atMs: 100, questId: null, sessionId: 's1');

    final res = DoctrineService.evaluateOnFocusEvent(principles: [p], event: e, nowMs: 100, uuid: uuid);
    expect(res.newEvents.length, 1);
    expect(res.newEvents.first.type, 'violation');
    expect(res.aiInboxMessage, isNotNull);
  });

  test('interpretPrinciple matches existing habit for daily rule', () {
    final h = Habit(id: 'h1', title: 'Meditate', createdAtMs: 1, archived: false, completions: const []);
    final interp = DoctrineService.interpretPrinciple(text: 'Meditate daily', habits: [h]);
    expect(interp.rule.kind, DoctrineService.ruleRequireHabitDaily);
    expect(interp.rule.params['habitId'], 'h1');
  });
}
