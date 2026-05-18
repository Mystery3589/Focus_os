import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/models/user_event.dart';

void main() {
  test('UserEvent JSON is backward compatible', () {
    final json = <String, dynamic>{
      'id': 'e1',
      'title': 'Test',
      'notes': 'n',
      'startAtMs': DateTime(2026, 1, 1).millisecondsSinceEpoch,
      'allDay': true,
      'remind': true,
      'remindMinutesBefore': 60,
      // Legacy aliases
      'allDayReminderMins': 9 * 60,
      'recurrence': 'daily',
      'repeatEndOccurrences': 3,
      'repeatEndAt': DateTime(2026, 1, 3).millisecondsSinceEpoch,
    };

    final e = UserEvent.fromJson(json);

    expect(e.id, 'e1');
    expect(e.frequency, UserEventFrequency.daily);
    expect(e.allDayReminderMinutesSinceMidnight, 9 * 60);
    expect(e.repeatEndCount, 3);
    expect(e.repeatEndAtMs, DateTime(2026, 1, 3).millisecondsSinceEpoch);

    final out = e.toJson();
    expect(out['allDayReminderMinutesSinceMidnight'], 9 * 60);
    expect(out['repeatEndCount'], 3);
    expect(out['repeatEndAtMs'], DateTime(2026, 1, 3).millisecondsSinceEpoch);
  });

  test('occurrencesWithin respects repeatEndCount (daily)', () {
    final e = UserEvent(
      id: 'e',
      title: 'Daily',
      startAtMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      allDay: true,
      remind: false,
      remindMinutesBefore: 0,
      frequency: UserEventFrequency.daily,
      repeatEndCount: 3,
    );

    final occs = e.occurrencesWithin(
      rangeStart: DateTime(2026, 1, 1),
      rangeEnd: DateTime(2026, 1, 10),
      limit: 20,
    );

    expect(occs.map((d) => DateTime(d.year, d.month, d.day)).toList(), [
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 2),
      DateTime(2026, 1, 3),
    ]);

    expect(e.occursOnDay(DateTime(2026, 1, 4)), isFalse);
  });

  test('occurrencesWithin respects repeatEndAtMs (weekly)', () {
    final endDay = DateTime(2026, 1, 15);

    final e = UserEvent(
      id: 'e',
      title: 'Weekly',
      startAtMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      allDay: true,
      remind: false,
      remindMinutesBefore: 0,
      frequency: UserEventFrequency.weekly,
      repeatEndAtMs: endDay.millisecondsSinceEpoch,
    );

    final occs = e.occurrencesWithin(
      rangeStart: DateTime(2026, 1, 1),
      rangeEnd: DateTime(2026, 2, 1),
      limit: 20,
    );

    expect(occs.map((d) => DateTime(d.year, d.month, d.day)).toList(), [
      DateTime(2026, 1, 1),
      DateTime(2026, 1, 8),
      DateTime(2026, 1, 15),
    ]);

    expect(e.occursOnDay(DateTime(2026, 1, 22)), isFalse);
  });

  test('nextOccurrenceStartAt returns null after recurrence end', () {
    final e = UserEvent(
      id: 'e',
      title: 'Daily',
      startAtMs: DateTime(2026, 1, 1).millisecondsSinceEpoch,
      allDay: true,
      remind: false,
      remindMinutesBefore: 0,
      frequency: UserEventFrequency.daily,
      repeatEndAtMs: DateTime(2026, 1, 3).millisecondsSinceEpoch,
    );

    expect(e.nextOccurrenceStartAt(DateTime(2026, 1, 4)), isNull);
  });
}
