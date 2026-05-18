import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/services/quests_view_prefs.dart';
import 'package:focus_flutter/shared/services/quest_sorting_service.dart';

void main() {
  test('QuestsViewPrefs save/load roundtrip', () async {
    SharedPreferences.setMockInitialValues({});

    final prefs = const QuestsViewPrefs(
      sortRules: [
        QuestSortRule('priority', false),
        QuestSortRule('due', true),
      ],
      domainView: 'mind',
      skillFilterId: 'skill-123',
      statusFilter: 'running',
      difficultyFilter: 'A',
      priorityFilter: 'S',
      typeFilter: 'weekly',
      dueOnly: true,
      highPriorityOnly: true,
    );

    await QuestsViewPrefs.save(prefs);
    final loaded = await QuestsViewPrefs.load();

    expect(loaded.domainView, 'mind');
    expect(loaded.skillFilterId, 'skill-123');
    expect(loaded.statusFilter, 'running');
    expect(loaded.difficultyFilter, 'A');
    expect(loaded.priorityFilter, 'S');
    expect(loaded.typeFilter, 'weekly');
    expect(loaded.dueOnly, true);
    expect(loaded.highPriorityOnly, true);
    expect(loaded.sortRules.map((r) => '${r.field}:${r.ascending}').toList(), ['priority:false', 'due:true']);
  });

  test('QuestsViewPrefs fromJson sanitizes invalid fields', () async {
    SharedPreferences.setMockInitialValues({
      QuestsViewPrefs.prefsKey: '{"domainView":"weird","statusFilter":"???","difficultyFilter":"ZZ","priorityFilter":"Q","typeFilter":"nope","sortRules":[{"field":"nope","asc":true}]}'
    });

    final loaded = await QuestsViewPrefs.load();
    final defaults = QuestsViewPrefs.defaults();

    expect(loaded.domainView, defaults.domainView);
    expect(loaded.statusFilter, defaults.statusFilter);
    expect(loaded.difficultyFilter, defaults.difficultyFilter);
    expect(loaded.priorityFilter, defaults.priorityFilter);
    expect(loaded.typeFilter, defaults.typeFilter);
    expect(loaded.sortRules.map((r) => r.field).toList(), defaults.sortRules.map((r) => r.field).toList());
  });
}
