import '../models/focus_event.dart';
import '../models/habit.dart';
import '../models/principle.dart';
import '../models/principle_event.dart';
import '../models/principle_rule.dart';
import '../models/workout.dart';

class DoctrineInterpretation {
  final PrincipleRule rule;
  final String summary;

  const DoctrineInterpretation({required this.rule, required this.summary});
}

class DoctrineEvaluationResult {
  final List<Principle> updatedPrinciples;
  final List<PrincipleEvent> newEvents;
  final String? aiInboxMessage;

  const DoctrineEvaluationResult({
    required this.updatedPrinciples,
    required this.newEvents,
    required this.aiInboxMessage,
  });
}

class DoctrineService {
  static const String ruleNoBreakTakenDuringFocus = 'no_break_taken_during_focus';
  static const String ruleNoMissionAbandon = 'no_mission_abandon';
  static const String ruleRequireHabitDaily = 'require_habit_daily';
  static const String ruleRequireWorkoutDaily = 'require_workout_daily';

  static DoctrineInterpretation interpretPrinciple({
    required String text,
    required List<Habit> habits,
  }) {
    final t = text.trim();
    final lower = t.toLowerCase();

    // --- hard-coded MVP interpretations (deterministic, offline) ---
    if (lower.contains('no break') || lower.contains('no breaks') || lower.contains('don\'t take breaks')) {
      return const DoctrineInterpretation(
        rule: PrincipleRule(kind: ruleNoBreakTakenDuringFocus, params: {}),
        summary: 'I will watch for: break taken during a focus session.',
      );
    }

    if (lower.contains('don\'t abandon') || lower.contains('no abandon') || lower.contains('never abandon')) {
      return const DoctrineInterpretation(
        rule: PrincipleRule(kind: ruleNoMissionAbandon, params: {}),
        summary: 'I will watch for: abandoning a mission.',
      );
    }

    if (lower.contains('workout') && (lower.contains('daily') || lower.contains('every day') || lower.contains('each day'))) {
      return const DoctrineInterpretation(
        rule: PrincipleRule(kind: ruleRequireWorkoutDaily, params: {}),
        summary: 'I will watch for: a workout completion each day.',
      );
    }

    // Try to match an existing habit title.
    for (final h in habits) {
      final ht = h.title.trim();
      if (ht.isEmpty) continue;
      if (lower.contains(ht.toLowerCase()) && (lower.contains('daily') || lower.contains('every day') || lower.contains('each day'))) {
        return DoctrineInterpretation(
          rule: PrincipleRule(kind: ruleRequireHabitDaily, params: {'habitId': h.id, 'habitTitle': h.title}),
          summary: 'I will watch for: completing "${h.title}" each day.',
        );
      }
    }

    // Fallback: store as a note-like principle.
    return DoctrineInterpretation(
      rule: PrincipleRule(kind: 'note', params: {'text': t}),
      summary: 'Saved as a principle note (no automatic monitoring yet).',
    );
  }

  static DoctrineEvaluationResult evaluateOnFocusEvent({
    required List<Principle> principles,
    required FocusEvent event,
    required int nowMs,
    required String Function() uuid,
  }) {
    final nextPrinciples = <Principle>[];
    final newEvents = <PrincipleEvent>[];

    String? inbox;

    for (final p in principles) {
      if (!p.active) {
        nextPrinciples.add(p);
        continue;
      }

      bool triggered = false;
      String? eventType;
      String? context;

      if (p.rule.kind == ruleNoBreakTakenDuringFocus && event.type == 'break_taken') {
        triggered = true;
        eventType = 'violation';
        context = 'Break taken during focus.';
      } else if (p.rule.kind == ruleNoMissionAbandon && event.type == 'mission_abandon') {
        triggered = true;
        eventType = 'violation';
        context = 'Mission abandoned.';
      }

      if (!triggered) {
        nextPrinciples.add(p);
        continue;
      }

      // inbox throttling: one message per principle per 15 minutes.
      const notifyThrottleMs = 15 * 60 * 1000;
      final lastNotified = p.lastNotifiedAtMs;
      final shouldNotify = inbox == null && (lastNotified == null || (nowMs - lastNotified) >= notifyThrottleMs);

      final updated = p.copyWith(
        lastTriggeredAtMs: nowMs,
        lastNotifiedAtMs: shouldNotify ? nowMs : p.lastNotifiedAtMs,
      );
      nextPrinciples.add(updated);

      newEvents.add(PrincipleEvent(
        id: uuid(),
        principleId: p.id,
        type: eventType ?? 'note',
        atMs: nowMs,
        context: context,
        confidence: 1.0,
      ));

      if (shouldNotify) {
        inbox = 'Doctrine: ${p.title}\n\n${eventType == 'violation' ? 'Violation' : 'Update'}: $context';
      }
    }

    return DoctrineEvaluationResult(
      updatedPrinciples: nextPrinciples,
      newEvents: newEvents,
      aiInboxMessage: inbox,
    );
  }

  static DoctrineEvaluationResult evaluateOnHabitCompletion({
    required List<Principle> principles,
    required Habit habit,
    required int dayKey,
    required int nowMs,
    required String Function() uuid,
  }) {
    final nextPrinciples = <Principle>[];
    final newEvents = <PrincipleEvent>[];
    String? inbox;

    for (final p in principles) {
      if (!p.active) {
        nextPrinciples.add(p);
        continue;
      }

      if (p.rule.kind == ruleRequireHabitDaily) {
        final habitId = p.rule.params['habitId']?.toString();
        final habitTitle = p.rule.params['habitTitle']?.toString();
        final matches = (habitId != null && habitId.isNotEmpty && habitId == habit.id) ||
            (habitTitle != null && habitTitle.isNotEmpty && habitTitle.toLowerCase() == habit.title.toLowerCase());
        if (matches) {
          nextPrinciples.add(p.copyWith(lastTriggeredAtMs: nowMs));
          newEvents.add(PrincipleEvent(
            id: uuid(),
            principleId: p.id,
            type: 'adherence',
            atMs: nowMs,
            context: 'Completed "${habit.title}" for $dayKey.',
            confidence: 1.0,
          ));
          // No inbox by default for adherence.
          continue;
        }
      }

      nextPrinciples.add(p);
    }

    return DoctrineEvaluationResult(
      updatedPrinciples: nextPrinciples,
      newEvents: newEvents,
      aiInboxMessage: inbox,
    );
  }

  static DoctrineEvaluationResult evaluateOnWorkoutCompletion({
    required List<Principle> principles,
    required WorkoutCompletion completion,
    required int nowMs,
    required String Function() uuid,
  }) {
    final nextPrinciples = <Principle>[];
    final newEvents = <PrincipleEvent>[];

    for (final p in principles) {
      if (!p.active) {
        nextPrinciples.add(p);
        continue;
      }

      if (p.rule.kind == ruleRequireWorkoutDaily) {
        nextPrinciples.add(p.copyWith(lastTriggeredAtMs: nowMs));
        newEvents.add(PrincipleEvent(
          id: uuid(),
          principleId: p.id,
          type: 'adherence',
          atMs: nowMs,
          context: 'Workout completed for ${completion.dayKey}.',
          confidence: 1.0,
        ));
        continue;
      }

      nextPrinciples.add(p);
    }

    return DoctrineEvaluationResult(
      updatedPrinciples: nextPrinciples,
      newEvents: newEvents,
      aiInboxMessage: null,
    );
  }
}
