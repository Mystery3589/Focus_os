import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:focus_flutter/shared/models/skill.dart';
import 'package:focus_flutter/shared/providers/user_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('SkillGoal JSON roundtrip persists weeklyTargetMinutes', () {
    final s = SkillGoal(
      id: 's1',
      title: 'Deep Work',
      description: 'desc',
      missions: const [],
      level: 2,
      exp: 25,
      weeklyTargetMinutes: 180,
    );

    final json = s.toJson();
    expect(json['weeklyTargetMinutes'], 180);

    final restored = SkillGoal.fromJson(Map<String, dynamic>.from(json));
    expect(restored.weeklyTargetMinutes, 180);
  });

  test('SkillGoal.fromJson defaults weeklyTargetMinutes when missing', () {
    final restored = SkillGoal.fromJson({
      'id': 's1',
      'title': 'Skill',
      'description': null,
      'missions': [],
      'level': 1,
      'exp': 0,
    });

    expect(restored.weeklyTargetMinutes, 0);
  });

  test('UserNotifier can update weekly target minutes', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = container.read(userProvider.notifier);
    notifier.addSkillGoal('Skill A');

    final created = container.read(userProvider).skills.single;
    notifier.updateSkillGoal(created.id, weeklyTargetMinutes: 240);

    final after = container.read(userProvider).skills.single;
    expect(after.weeklyTargetMinutes, 240);
  });
}
