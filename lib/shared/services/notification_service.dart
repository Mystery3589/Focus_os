import 'dart:math';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications helper.
///
/// Design goals:
/// - Safe to reference anywhere (no side effects until you call initialize)
/// - Best-effort: failures are caught to avoid crashing the app
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  String _normalizeTzId(String raw) {
    final id = raw.trim();
    if (id.isEmpty) return id;

    // Common legacy / alias IDs (Windows & older tz databases).
    switch (id) {
      case 'Asia/Calcutta':
        return 'Asia/Kolkata';
      default:
        return id;
    }
  }

  String _extractTimezoneId(dynamic tzInfo) {
    try {
      if (tzInfo is String) return tzInfo;
      // flutter_timezone historically returned String, but keep this best-effort.
      final dynamic maybeId = (tzInfo as dynamic).identifier;
      if (maybeId is String) return maybeId;
    } catch (_) {
      // ignore
    }
    return tzInfo?.toString() ?? '';
  }

  int _idForKey(String key) {
    // Stable positive int.
    return key.hashCode & 0x7fffffff;
  }

  Future<void> ensureInitialized() async {
    if (_initialized) return;

    try {
      tz.initializeTimeZones();
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      final rawId = _extractTimezoneId(tzInfo);
      final id = _normalizeTzId(rawId);

      try {
        tz.setLocalLocation(tz.getLocation(id));
      } catch (_) {
        // Fallback for unknown/unsupported IDs.
        tz.setLocalLocation(tz.getLocation('UTC'));
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const init = InitializationSettings(android: androidInit);

      await _plugin.initialize(init);
      _initialized = true;
    } catch (_) {
      // Keep best-effort; don't crash. Swallow errors to avoid noisy test output.
    }
  }

  Future<void> requestPermissions() async {
    try {
      await ensureInitialized();
      final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
    } catch (_) {
      // ignore
    }
  }

  Future<void> schedulePausedMissionReminder({
    required String sessionId,
    required String title,
    required Duration after,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final id = _idForKey('paused:$sessionId');
      final when = tz.TZDateTime.now(tz.local).add(after);

      final androidDetails = AndroidNotificationDetails(
        'paused_mission',
        'Paused mission reminders',
        channelDescription: 'Reminders to resume a paused mission',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      await _plugin.zonedSchedule(
        id,
        'Mission paused',
        'Resume: $title',
        when,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: null,
      );
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelPausedMissionReminder(String sessionId) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;
      await _plugin.cancel(_idForKey('paused:$sessionId'));
    } catch (_) {
      // ignore
    }
  }

  Future<void> scheduleDueDateReminder({
    required String questId,
    required String title,
    required DateTime dueDate,
    required int hour,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final safeHour = hour.clamp(0, 23);
      final scheduleAt = tz.TZDateTime(
        tz.local,
        dueDate.year,
        dueDate.month,
        dueDate.day,
        safeHour,
        0,
      );

      // If the scheduled time is already in the past, don't schedule.
      if (scheduleAt.isBefore(tz.TZDateTime.now(tz.local))) return;

      final id = _idForKey('due:$questId');

      final androidDetails = AndroidNotificationDetails(
        'due_date',
        'Due date reminders',
        channelDescription: 'Reminders for mission due dates',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      await _plugin.zonedSchedule(
        id,
        'Mission due',
        title,
        scheduleAt,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: null,
      );
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelDueDateReminder(String questId) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;
      await _plugin.cancel(_idForKey('due:$questId'));
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelAll() async {
    try {
      await ensureInitialized();
      if (!_initialized) return;
      await _plugin.cancelAll();
    } catch (_) {
      // ignore
    }
  }

  Future<void> scheduleEventReminder({
    required String eventId,
    required String title,
    required DateTime startAt,
    required bool allDay,
    required int hourIfAllDay,
    required int minutesBefore,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final id = _idForKey('event:$eventId');

      tz.TZDateTime when;
      if (allDay) {
        when = tz.TZDateTime(
          tz.local,
          startAt.year,
          startAt.month,
          startAt.day,
          hourIfAllDay.clamp(0, 23),
          0,
        );
      } else {
        when = tz.TZDateTime.from(startAt, tz.local);
      }

      final before = Duration(minutes: minutesBefore.clamp(0, 24 * 60));
      when = when.subtract(before);

      if (when.isBefore(tz.TZDateTime.now(tz.local))) return;

      final androidDetails = AndroidNotificationDetails(
        'calendar_events',
        'Calendar event reminders',
        channelDescription: 'Reminders for your calendar events',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      await _plugin.zonedSchedule(
        id,
        'Event reminder',
        title,
        when,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: null,
      );
    } catch (_) {
      // ignore
    }
  }

  static const int _maxEventReminderSlots = 20;

  int _eventSlotId(String eventId, int slot) {
    return _idForKey('event:$eventId:slot:$slot');
  }

  Future<void> scheduleEventReminders({
    required String eventId,
    required String title,
    required List<DateTime> occurrenceStarts,
    required bool allDay,
    required int hourIfAllDay,
    required int? allDayReminderMinutesSinceMidnight,
    required int minutesBefore,
    int maxSlots = _maxEventReminderSlots,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final slots = max(1, min(maxSlots, _maxEventReminderSlots));
      final before = Duration(minutes: minutesBefore.clamp(0, 7 * 24 * 60));

      final androidDetails = AndroidNotificationDetails(
        'calendar_events',
        'Calendar event reminders',
        channelDescription: 'Reminders for your calendar events',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      final now = tz.TZDateTime.now(tz.local);
      final minsSinceMidnight = allDayReminderMinutesSinceMidnight;
      final allDayHour = hourIfAllDay.clamp(0, 23);
      final allDayMinute = (minsSinceMidnight == null)
          ? 0
          : minsSinceMidnight.clamp(0, 24 * 60 - 1) % 60;
      final allDayHourFromMins = (minsSinceMidnight == null)
          ? allDayHour
          : (minsSinceMidnight.clamp(0, 24 * 60 - 1) ~/ 60);

      final normalizedStarts = List<DateTime>.from(occurrenceStarts)
        ..sort((a, b) => a.compareTo(b));

      var slot = 0;
      for (final occStart in normalizedStarts) {
        if (slot >= slots) break;

        tz.TZDateTime baseWhen;
        if (allDay) {
          baseWhen = tz.TZDateTime(
            tz.local,
            occStart.year,
            occStart.month,
            occStart.day,
            allDayHourFromMins,
            allDayMinute,
          );
        } else {
          baseWhen = tz.TZDateTime.from(occStart, tz.local);
        }

        final when = baseWhen.subtract(before);
        if (when.isBefore(now)) continue;

        final id = _eventSlotId(eventId, slot);
        slot += 1;

        await _plugin.zonedSchedule(
          id,
          'Event reminder',
          title,
          when,
          NotificationDetails(android: androidDetails),
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
          uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: null,
        );
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelEventReminders({
    required String eventId,
    int maxSlots = _maxEventReminderSlots,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final slots = max(1, min(maxSlots, _maxEventReminderSlots));
      for (var slot = 0; slot < slots; slot++) {
        await _plugin.cancel(_eventSlotId(eventId, slot));
      }
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelEventReminder(String eventId) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;
      await _plugin.cancel(_idForKey('event:$eventId'));
    } catch (_) {
      // ignore
    }
  }

  Future<void> scheduleHabitReminder({
    required String habitId,
    required String title,
    required DateTime when,
  }) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;

      final scheduleAt = tz.TZDateTime.from(when, tz.local);
      if (scheduleAt.isBefore(tz.TZDateTime.now(tz.local))) return;

      final id = _idForKey('habit:$habitId');

      final androidDetails = AndroidNotificationDetails(
        'habit_reminders',
        'Habit reminders',
        channelDescription: 'Reminders to keep your habits on track',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );

      await _plugin.zonedSchedule(
        id,
        'Habit reminder',
        title,
        scheduleAt,
        NotificationDetails(android: androidDetails),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        uiLocalNotificationDateInterpretation: UILocalNotificationDateInterpretation.absoluteTime,
        matchDateTimeComponents: null,
      );
    } catch (_) {
      // ignore
    }
  }

  Future<void> cancelHabitReminder(String habitId) async {
    try {
      await ensureInitialized();
      if (!_initialized) return;
      await _plugin.cancel(_idForKey('habit:$habitId'));
    } catch (_) {
      // ignore
    }
  }

  /// Helper used by UI to create consistent durations.
  Duration pausedReminderDelayMinutes(int minutes) {
    return Duration(minutes: max(1, minutes));
  }
}
