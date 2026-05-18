enum UserEventFrequency {
  none,
  daily,
  weekly,
  monthly,
  yearly,
}

String _userEventFrequencyToJson(UserEventFrequency f) {
  return switch (f) {
    UserEventFrequency.none => 'none',
    UserEventFrequency.daily => 'daily',
    UserEventFrequency.weekly => 'weekly',
    UserEventFrequency.monthly => 'monthly',
    UserEventFrequency.yearly => 'yearly',
  };
}

UserEventFrequency _userEventFrequencyFromJson(dynamic raw) {
  if (raw == null) return UserEventFrequency.none;
  final v = raw.toString().trim().toLowerCase();
  return switch (v) {
    'daily' => UserEventFrequency.daily,
    'weekly' => UserEventFrequency.weekly,
    'monthly' => UserEventFrequency.monthly,
    'yearly' => UserEventFrequency.yearly,
    _ => UserEventFrequency.none,
  };
}

DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

bool _isValidDate(int year, int month, int day) {
  final dt = DateTime(year, month, day);
  return dt.year == year && dt.month == month && dt.day == day;
}

class UserEvent {
  final String id;
  final String title;
  final String? notes;
  /// Local timestamp in milliseconds since epoch.
  ///
  /// If [allDay] is true, this should generally be the local day start.
  final int startAtMs;
  final bool allDay;
  /// If true, an event reminder may be scheduled (when global settings allow it).
  final bool remind;
  /// Minutes before [startAtMs] for reminder. Defaults to 0.
  final int remindMinutesBefore;
  /// Optional per-event reminder time for all-day events.
  ///
  /// Encoded as minutes since midnight in local time (0..1439).
  /// If null, uses the global notification setting (eventReminderHour).
  final int? allDayReminderMinutesSinceMidnight;
  /// Event recurrence.
  ///
  /// When not [UserEventFrequency.none], the event is treated as repeating
  /// indefinitely starting from [startAtMs].
  final UserEventFrequency frequency;

  /// Optional end condition for repeating events.
  ///
  /// If set, the recurrence ends after this many occurrences (including the
  /// first/base occurrence). Null means no count-based end.
  final int? repeatEndCount;

  /// Optional end date for repeating events.
  ///
  /// If set, occurrences after this local day are not included.
  /// Encoded as a local timestamp (ms since epoch); only the day portion is used.
  final int? repeatEndAtMs;

  const UserEvent({
    required this.id,
    required this.title,
    this.notes,
    required this.startAtMs,
    required this.allDay,
    required this.remind,
    required this.remindMinutesBefore,
    this.allDayReminderMinutesSinceMidnight,
    this.frequency = UserEventFrequency.none,
    this.repeatEndCount,
    this.repeatEndAtMs,
  });

  factory UserEvent.fromJson(Map<String, dynamic> json) {
    int? parseInt(dynamic v) {
      if (v == null) return null;
      if (v is int) return v;
      if (v is num) return v.toInt();
      return int.tryParse(v.toString());
    }

    final remindBefore = parseInt(json['remindMinutesBefore']) ?? 0;
    final allDayMins = parseInt(json['allDayReminderMinutesSinceMidnight'] ?? json['allDayReminderMins']);
    final endCount = parseInt(json['repeatEndCount'] ?? json['repeatEndOccurrences']);
    final endAtMs = parseInt(json['repeatEndAtMs'] ?? json['repeatEndAt']);

    return UserEvent(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      notes: json['notes'] as String?,
      startAtMs: (json['startAtMs'] ?? 0) as int,
      allDay: (json['allDay'] ?? true) as bool,
      remind: (json['remind'] ?? false) as bool,
      remindMinutesBefore: remindBefore,
      allDayReminderMinutesSinceMidnight: (allDayMins?.clamp(0, 24 * 60 - 1))?.toInt(),
      frequency: _userEventFrequencyFromJson(json['frequency'] ?? json['repeat'] ?? json['recurrence']),
      repeatEndCount: (endCount?.clamp(1, 1000000))?.toInt(),
      repeatEndAtMs: endAtMs,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'notes': notes,
      'startAtMs': startAtMs,
      'allDay': allDay,
      'remind': remind,
      'remindMinutesBefore': remindMinutesBefore,
      'allDayReminderMinutesSinceMidnight': allDayReminderMinutesSinceMidnight,
      'frequency': _userEventFrequencyToJson(frequency),
      'repeatEndCount': repeatEndCount,
      'repeatEndAtMs': repeatEndAtMs,
    };
  }

  UserEvent copyWith({
    String? id,
    String? title,
    String? notes,
    int? startAtMs,
    bool? allDay,
    bool? remind,
    int? remindMinutesBefore,
    int? allDayReminderMinutesSinceMidnight,
    UserEventFrequency? frequency,
    int? repeatEndCount,
    int? repeatEndAtMs,
  }) {
    return UserEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      startAtMs: startAtMs ?? this.startAtMs,
      allDay: allDay ?? this.allDay,
      remind: remind ?? this.remind,
      remindMinutesBefore: remindMinutesBefore ?? this.remindMinutesBefore,
      allDayReminderMinutesSinceMidnight:
          allDayReminderMinutesSinceMidnight ?? this.allDayReminderMinutesSinceMidnight,
      frequency: frequency ?? this.frequency,
      repeatEndCount: repeatEndCount ?? this.repeatEndCount,
      repeatEndAtMs: repeatEndAtMs ?? this.repeatEndAtMs,
    );
  }

  DateTime get _baseStartLocal => DateTime.fromMillisecondsSinceEpoch(startAtMs);

  DateTime get _baseDayLocal => _dayStart(_baseStartLocal);

  DateTime? get _repeatEndDayLocal {
    final ms = repeatEndAtMs;
    if (ms == null) return null;
    return _dayStart(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  /// Whether this event occurs on the given local day.
  bool occursOnDay(DateTime day) {
    final d = _dayStart(day);
    if (d.isBefore(_baseDayLocal)) return false;

    final endDay = _repeatEndDayLocal;
    if (endDay != null && d.isAfter(endDay)) return false;

    final matchesPattern = switch (frequency) {
      UserEventFrequency.none => d.year == _baseDayLocal.year && d.month == _baseDayLocal.month && d.day == _baseDayLocal.day,
      UserEventFrequency.daily => true,
      UserEventFrequency.weekly => d.weekday == _baseDayLocal.weekday,
      UserEventFrequency.monthly => d.day == _baseDayLocal.day,
      UserEventFrequency.yearly => d.month == _baseDayLocal.month && d.day == _baseDayLocal.day,
    };
    if (!matchesPattern) return false;

    // Best-effort enforcement of count-based ends for the cheap cases.
    final maxCount = repeatEndCount;
    if (maxCount != null && frequency != UserEventFrequency.none) {
      switch (frequency) {
        case UserEventFrequency.daily:
          {
            final idx = d.difference(_baseDayLocal).inDays + 1;
            if (idx > maxCount) return false;
            break;
          }
        case UserEventFrequency.weekly:
          {
            final idx = d.difference(_baseDayLocal).inDays ~/ 7 + 1;
            if (idx > maxCount) return false;
            break;
          }
        case UserEventFrequency.monthly:
        case UserEventFrequency.yearly:
        case UserEventFrequency.none:
          break;
      }
    }

    return true;
  }

  /// Start timestamp for the occurrence on [day].
  ///
  /// Assumes [occursOnDay] is true.
  DateTime occurrenceStartAtForDay(DateTime day) {
    final base = DateTime.fromMillisecondsSinceEpoch(startAtMs);
    final d = _dayStart(day);
    if (allDay) return d;
    return DateTime(d.year, d.month, d.day, base.hour, base.minute);
  }

  bool _passesEndByDate(DateTime occurrenceStart) {
    final endDay = _repeatEndDayLocal;
    if (endDay == null) return true;
    final occDay = _dayStart(occurrenceStart);
    return !occDay.isAfter(endDay);
  }

  /// Occurrence starts within [rangeStart] (inclusive) and [rangeEnd] (exclusive).
  ///
  /// This is used for scheduling reminders and for correctness around recurrence ends.
  List<DateTime> occurrencesWithin({
    required DateTime rangeStart,
    required DateTime rangeEnd,
    int limit = 200,
  }) {
    if (!rangeEnd.isAfter(rangeStart)) return const [];
    if (limit <= 0) return const [];

    final baseOcc = allDay ? _baseDayLocal : _baseStartLocal;
    final out = <DateTime>[];

    if (frequency == UserEventFrequency.none) {
      if (!_passesEndByDate(baseOcc)) return const [];
      if (!baseOcc.isBefore(rangeStart) && baseOcc.isBefore(rangeEnd)) {
        out.add(baseOcc);
      }
      return out;
    }

    // Iterate from the base occurrence forward until we pass the range or hit limits.
    var occ = baseOcc;
    var occIndex = 1;

    DateTime? nextOcc(DateTime current) {
      final base = _baseStartLocal;
      final curDay = _dayStart(current);

      DateTime withTime(DateTime d) {
        if (allDay) return d;
        return DateTime(d.year, d.month, d.day, base.hour, base.minute);
      }

      switch (frequency) {
        case UserEventFrequency.daily:
          return withTime(curDay.add(const Duration(days: 1)));
        case UserEventFrequency.weekly:
          return withTime(curDay.add(const Duration(days: 7)));
        case UserEventFrequency.monthly:
          {
            final targetDay = _baseDayLocal.day;
            var y = curDay.year;
            var m = curDay.month + 1;
            for (var i = 0; i < 36; i++) {
              if (m > 12) {
                m -= 12;
                y += 1;
              }
              if (_isValidDate(y, m, targetDay)) {
                return withTime(DateTime(y, m, targetDay));
              }
              m += 1;
            }
            return null;
          }
        case UserEventFrequency.yearly:
          {
            final targetMonth = _baseDayLocal.month;
            final targetDay = _baseDayLocal.day;
            var y = curDay.year + 1;
            for (var i = 0; i < 200; i++) {
              if (_isValidDate(y, targetMonth, targetDay)) {
                return withTime(DateTime(y, targetMonth, targetDay));
              }
              y += 1;
            }
            return null;
          }
        case UserEventFrequency.none:
          return null;
      }
    }

    final maxCount = repeatEndCount;

    // Fast-forward (skip) until we reach the start of the range.
    // For daily/weekly we can jump closer.
    if (frequency == UserEventFrequency.daily || frequency == UserEventFrequency.weekly) {
      final stepDays = frequency == UserEventFrequency.daily ? 1 : 7;
      final occDay = _dayStart(occ);
      final startDay = _dayStart(rangeStart);
      if (startDay.isAfter(occDay)) {
        final deltaDays = startDay.difference(occDay).inDays;
        final jump = deltaDays ~/ stepDays;
        if (jump > 0) {
          occIndex += jump;
          final jumpedDay = occDay.add(Duration(days: jump * stepDays));
          occ = allDay
              ? jumpedDay
              : DateTime(jumpedDay.year, jumpedDay.month, jumpedDay.day, _baseStartLocal.hour, _baseStartLocal.minute);
        }
      }
    }

    while (out.length < limit) {
      if (maxCount != null && occIndex > maxCount) break;
      if (!_passesEndByDate(occ)) break;

      if (!occ.isBefore(rangeStart) && occ.isBefore(rangeEnd)) {
        out.add(occ);
      }
      if (!occ.isBefore(rangeEnd)) break;

      final n = nextOcc(occ);
      if (n == null) break;
      occ = n;
      occIndex += 1;
    }

    return out;
  }

  /// Returns the next occurrence start at/after [after] (local time).
  ///
  /// For non-repeating events, returns null if the event is already in the past.
  DateTime? nextOccurrenceStartAt(DateTime after) {
    final horizonEnd = after.add(const Duration(days: 365 * 12));
    final occs = occurrencesWithin(rangeStart: after, rangeEnd: horizonEnd, limit: 1);
    if (occs.isEmpty) return null;
    return occs.first;
  }
}
