class MissionPreset {
  final String title;
  final String description;
  final int? startDateMs;
  final int? dueDateMs;

  const MissionPreset({
    required this.title,
    required this.description,
    required this.startDateMs,
    required this.dueDateMs,
  });
}

class EventMissionPresetService {
  static DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Builds a reasonable mission preset from a calendar event.
  ///
  /// - Uses [eventTitle] as the mission title.
  /// - Includes the event date/time + any subtitle/notes in the mission description.
  /// - Defaults start/due dates to the event day.
  static MissionPreset build({
    required String eventTitle,
    required DateTime eventDay,
    String? eventTimeLabel,
    String? subtitle,
    String? notes,
  }) {
    final day = _dayStart(eventDay);

    final parts = <String>[];
    final when = eventTimeLabel == null || eventTimeLabel.trim().isEmpty
        ? _ymd(day)
        : '${_ymd(day)} • ${eventTimeLabel.trim()}';

    parts.add('Planned for: $when');

    if ((subtitle ?? '').trim().isNotEmpty) {
      parts.add('');
      parts.add((subtitle ?? '').trim());
    }

    if ((notes ?? '').trim().isNotEmpty) {
      parts.add('');
      parts.add('Notes: ${(notes ?? '').trim()}');
    }

    final description = parts.join('\n');

    return MissionPreset(
      title: eventTitle.trim().isEmpty ? 'Focus plan' : eventTitle.trim(),
      description: description,
      startDateMs: day.millisecondsSinceEpoch,
      dueDateMs: day.millisecondsSinceEpoch,
    );
  }
}
