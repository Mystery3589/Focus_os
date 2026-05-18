/// Built-in Habit template sets.
///
/// These are lightweight presets intended to help new users get started quickly.
/// They are *not* user-editable (for now) and are safe to evolve over time.
class HabitTemplateSet {
  final String id;
  final String title;
  final String description;

  /// Optional tag applied to created habits (used for grouping in the UI).
  final String? tag;

  /// Habit titles in this set.
  final List<String> habits;

  const HabitTemplateSet({
    required this.id,
    required this.title,
    required this.description,
    required this.tag,
    required this.habits,
  });
}

const habitTemplateSets = <HabitTemplateSet>[
  HabitTemplateSet(
    id: 'basics_health',
    title: 'Health basics',
    description: 'Low-friction habits that compound. Great starting point.',
    tag: 'Health',
    habits: [
      'Drink water (2L)',
      'Walk 8k steps',
      'Stretch 5 minutes',
      'Protein with breakfast',
      'Sleep by 11pm',
    ],
  ),
  HabitTemplateSet(
    id: 'morning_focus',
    title: 'Morning focus',
    description: 'Start the day with intention and fewer distractions.',
    tag: 'Morning',
    habits: [
      'Plan the day (5 min)',
      'No phone for 30 minutes',
      'Deep work sprint (25 min)',
      'Tidy workspace (2 min)',
    ],
  ),
  HabitTemplateSet(
    id: 'mindfulness',
    title: 'Mindfulness',
    description: 'Simple mental hygiene for calmer focus.',
    tag: 'Mind',
    habits: [
      'Meditate (5 min)',
      'Box breathing (2 min)',
      'Gratitude note (1 thing)',
      'Evening reflection (3 lines)',
    ],
  ),
  HabitTemplateSet(
    id: 'digital_hygiene',
    title: 'Digital hygiene',
    description: 'Reduce noise, protect attention, and keep the inbox tame.',
    tag: 'Digital',
    habits: [
      'Inbox sweep (10 min)',
      'Unsubscribe 1 email',
      'No doomscroll after 10pm',
      'Clear notifications (once)',
    ],
  ),
];
