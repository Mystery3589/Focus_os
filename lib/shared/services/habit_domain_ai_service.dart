import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/app_env.dart';

/// Best-effort habit domain classifier.
///
/// Used to tag habits as Body vs Mind so they can influence the main analytics
/// overview without listing every habit.
///
/// Never throws; always returns one of: 'body', 'mind', or 'other'.
class HabitDomainAiService {
  const HabitDomainAiService._();

  static const String domainBody = 'body';
  static const String domainMind = 'mind';
  static const String domainOther = 'other';

  static Future<String> classify({
    required String habitTitle,
    String? habitNotes,
  }) async {
    final title = habitTitle.trim();
    final notes = (habitNotes ?? '').trim();
    if (title.isEmpty) return domainOther;

    final local = _classifyLocal(title: title, notes: notes);

    final provider = AppEnv.habitDomainAiProvider;
    if (provider != 'hf') return local;

    final token = AppEnv.hfApiToken;
    if (token.isEmpty) return local;

    final model = AppEnv.hfTextModel;
    final timeoutMs = AppEnv.hfTextTimeoutMs;

    final prompt = _buildPrompt(title: title, notes: notes);

    try {
      final uri = Uri.parse('https://api-inference.huggingface.co/models/$model');
      final resp = await http
          .post(
            uri,
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: jsonEncode({
              'inputs': prompt,
              'parameters': {
                'max_new_tokens': 6,
                'temperature': 0.0,
                'return_full_text': false,
              },
              'options': {
                'wait_for_model': true,
                'use_cache': true,
              },
            }),
          )
          .timeout(Duration(milliseconds: timeoutMs));

      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        return local;
      }

      final decoded = jsonDecode(resp.body);
      final out = _parseHfText(decoded);
      final cleaned = (out ?? '').trim();
      final parsed = _parseDomain(cleaned);
      return parsed ?? local;
    } catch (_) {
      return local;
    }
  }

  static String _buildPrompt({
    required String title,
    required String notes,
  }) {
    final notesLine = notes.isEmpty ? '' : 'Notes: $notes\n';
    return (
      'You are classifying a habit for a productivity app into a wellness domain.\n'
      'Return EXACTLY one word: BODY, MIND, or OTHER.\n'
      'Rules:\n'
      '- BODY: physical health, fitness, movement, sleep, hydration, nutrition.\n'
      '- MIND: learning, reading, journaling, meditation, planning, focus, creativity.\n'
      '- OTHER: chores/errands/admin or unclear.\n'
      '\n'
      'Habit: $title\n'
      '$notesLine'
    );
  }

  static String? _parseHfText(Object? decoded) {
    // Common HF outputs:
    // - [{"generated_text": "..."}]
    // - {"generated_text": "..."}
    if (decoded is List && decoded.isNotEmpty) {
      final first = decoded.first;
      if (first is Map) {
        final gen = first['generated_text'];
        if (gen is String) return gen;
        final sum = first['summary_text'];
        if (sum is String) return sum;
      }
    }
    if (decoded is Map) {
      final gen = decoded['generated_text'];
      if (gen is String) return gen;
      final sum = decoded['summary_text'];
      if (sum is String) return sum;
    }
    if (decoded is String) return decoded;
    return null;
  }

  static String? _parseDomain(String raw) {
    final s = raw.trim().toLowerCase();
    if (s.isEmpty) return null;
    // Allow extra punctuation/newlines.
    final first = s.split(RegExp(r'[^a-z]+')).firstWhere((p) => p.isNotEmpty, orElse: () => '');
    return switch (first) {
      'body' => domainBody,
      'mind' => domainMind,
      'other' => domainOther,
      _ => null,
    };
  }

  static String _classifyLocal({
    required String title,
    required String notes,
  }) {
    final t = '$title $notes'.toLowerCase();

    // Body-ish keywords.
    const body = [
      'workout',
      'gym',
      'run',
      'jog',
      'walk',
      'steps',
      'yoga',
      'stretch',
      'mobility',
      'push',
      'pull',
      'squat',
      'lift',
      'protein',
      'water',
      'hydrate',
      'sleep',
      'meds',
      'vitamin',
      'meal',
      'diet',
      'cardio',
      'strength',
    ];

    // Mind-ish keywords.
    const mind = [
      'read',
      'reading',
      'study',
      'learn',
      'journal',
      'write',
      'writing',
      'meditate',
      'meditation',
      'plan',
      'planning',
      'focus',
      'deep work',
      'practice',
      'language',
      'code',
      'program',
      'think',
    ];

    final bodyHits = body.where((k) => t.contains(k)).length;
    final mindHits = mind.where((k) => t.contains(k)).length;
    if (bodyHits == 0 && mindHits == 0) return domainOther;
    if (bodyHits >= mindHits) return domainBody;
    return domainMind;
  }
}
