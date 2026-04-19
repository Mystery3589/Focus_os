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
  /// Event recurrence.
  ///
  /// When not [UserEventFrequency.none], the event is treated as repeating
  /// indefinitely starting from [startAtMs].
  final UserEventFrequency frequency;

  const UserEvent({
    required this.id,
    required this.title,
    this.notes,
    required this.startAtMs,
    required this.allDay,
    required this.remind,
    required this.remindMinutesBefore,
    this.frequency = UserEventFrequency.none,
  });

  factory UserEvent.fromJson(Map<String, dynamic> json) {
    return UserEvent(
      id: (json['id'] ?? '') as String,
      title: (json['title'] ?? '') as String,
      notes: json['notes'] as String?,
      startAtMs: (json['startAtMs'] ?? 0) as int,
      allDay: (json['allDay'] ?? true) as bool,
      remind: (json['remind'] ?? false) as bool,
      remindMinutesBefore: (json['remindMinutesBefore'] ?? 0) as int,
      frequency: _userEventFrequencyFromJson(json['frequency'] ?? json['repeat'] ?? json['recurrence']),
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
      'frequency': _userEventFrequencyToJson(frequency),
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
    UserEventFrequency? frequency,
  }) {
    return UserEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      notes: notes ?? this.notes,
      startAtMs: startAtMs ?? this.startAtMs,
      allDay: allDay ?? this.allDay,
      remind: remind ?? this.remind,
      remindMinutesBefore: remindMinutesBefore ?? this.remindMinutesBefore,
      frequency: frequency ?? this.frequency,
    );
  }

  /// Whether this event occurs on the given local day.
  bool occursOnDay(DateTime day) {
    final base = DateTime.fromMillisecondsSinceEpoch(startAtMs);
    final baseDay = _dayStart(base);
    final d = _dayStart(day);

    if (d.isBefore(baseDay)) return false;

    return switch (frequency) {
      UserEventFrequency.none => d.year == baseDay.year && d.month == baseDay.month && d.day == baseDay.day,
      UserEventFrequency.daily => true,
      UserEventFrequency.weekly => d.weekday == baseDay.weekday,
      UserEventFrequency.monthly => d.day == baseDay.day,
      UserEventFrequency.yearly => d.month == baseDay.month && d.day == baseDay.day,
    };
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

  /// Returns the next occurrence start at/after [after] (local time).
  ///
  /// For non-repeating events, returns null if the event is already in the past.
  DateTime? nextOccurrenceStartAt(DateTime after) {
    final base = DateTime.fromMillisecondsSinceEpoch(startAtMs);
    final baseDay = _dayStart(base);

    DateTime occForDay(DateTime d) => occurrenceStartAtForDay(d);

    if (frequency == UserEventFrequency.none) {
      final occ = allDay ? baseDay : base;
      if (!occ.isBefore(after)) return occ;
      return null;
    }

    // Clamp the starting search day.
    var startDay = _dayStart(after);
    if (startDay.isBefore(baseDay)) startDay = baseDay;

    switch (frequency) {
      case UserEventFrequency.daily:
        {
          var d = startDay;
          var occ = occForDay(d);
          if (occ.isBefore(after)) {
            d = d.add(const Duration(days: 1));
            occ = occForDay(d);
          }
          return occ;
        }
      case UserEventFrequency.weekly:
        {
          final targetWeekday = baseDay.weekday;
          var d = startDay;
          final delta = (targetWeekday - d.weekday) % 7;
          d = d.add(Duration(days: delta));
          var occ = occForDay(d);
          if (occ.isBefore(after)) {
            d = d.add(const Duration(days: 7));
            occ = occForDay(d);
          }
          return occ;
        }
      case UserEventFrequency.monthly:
        {
          final targetDay = baseDay.day;
          var y = startDay.year;
          var m = startDay.month;

          for (var i = 0; i < 240; i++) {
            if (_isValidDate(y, m, targetDay)) {
              final d = DateTime(y, m, targetDay);
              if (!d.isBefore(baseDay)) {
                final occ = occForDay(d);
                if (!occ.isBefore(after)) return occ;
              }
            }

            // Next month.
            m += 1;
            if (m > 12) {
              m = 1;
              y += 1;
            }
          }
          return null;
        }
      case UserEventFrequency.yearly:
        {
          final targetMonth = baseDay.month;
          final targetDay = baseDay.day;
          var y = startDay.year;
          if (y < baseDay.year) y = baseDay.year;

          for (var i = 0; i < 200; i++) {
            if (_isValidDate(y, targetMonth, targetDay)) {
              final d = DateTime(y, targetMonth, targetDay);
              if (!d.isBefore(baseDay)) {
                final occ = occForDay(d);
                if (!occ.isBefore(after)) return occ;
              }
            }
            y += 1;
          }
          return null;
        }
      case UserEventFrequency.none:
        return null;
    }
  }
}
