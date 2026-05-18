import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/event_mission_preset_service.dart';

void main() {
  test('build includes planned date and optional fields', () {
    final preset = EventMissionPresetService.build(
      eventTitle: 'Dentist appointment',
      eventDay: DateTime(2026, 4, 15, 9, 30),
      eventTimeLabel: '09:30',
      subtitle: 'Teeth: do not disappoint me.',
      notes: 'Bring insurance card',
    );

    expect(preset.title, 'Dentist appointment');
    expect(preset.startDateMs, DateTime(2026, 4, 15).millisecondsSinceEpoch);
    expect(preset.dueDateMs, DateTime(2026, 4, 15).millisecondsSinceEpoch);
    expect(preset.description, contains('Planned for: 2026-04-15 • 09:30'));
    expect(preset.description, contains('Teeth: do not disappoint me.'));
    expect(preset.description, contains('Notes: Bring insurance card'));
  });

  test('build tolerates empty title and omits empty subtitle/notes', () {
    final preset = EventMissionPresetService.build(
      eventTitle: '   ',
      eventDay: DateTime(2026, 4, 15),
    );

    expect(preset.title, 'Focus plan');
    expect(preset.description, contains('Planned for: 2026-04-15'));
    expect(preset.description, isNot(contains('Notes:')));
  });
}
