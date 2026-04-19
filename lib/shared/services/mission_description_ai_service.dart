import 'dart:convert';

import 'package:http/http.dart' as http;

import 'runtime_env_service.dart';

class MissionDescriptionAiService {
  /// Enhances a mission description.
  ///
  /// Behavior:
  /// - Default: uses the built-in heuristic enhancer (offline, deterministic).
  /// - If runtime env enables Hugging Face, attempts HF Inference API and falls
  ///   back to local on any failure.
  ///
  /// Runtime env keys (optional):
  /// - MISSION_AI_PROVIDER=local|hf (default: local)
  /// - HF_API_TOKEN=... (required when provider=hf)
  /// - HF_MISSION_ENHANCER_MODEL=... (default: allenai/led-base-16384)
  /// - HF_MISSION_ENHANCER_TIMEOUT_MS=... (default: 12000)
  static Future<String> enhance({
    required String title,
    required String description,
    int? expectedMinutes,
  }) async {
    final t = title.trim();
    final d = description.trim();

    if (t.isEmpty && d.isEmpty) {
      return '';
    }

    final provider = (RuntimeEnvService.instance.get('MISSION_AI_PROVIDER') ?? 'local').trim().toLowerCase();
    if (provider != 'hf') {
      return _enhanceLocal(title: t, description: d, expectedMinutes: expectedMinutes);
    }

    final token = (RuntimeEnvService.instance.get('HF_API_TOKEN') ?? '').trim();
    if (token.isEmpty) {
      return _enhanceLocal(title: t, description: d, expectedMinutes: expectedMinutes);
    }

    final model = (RuntimeEnvService.instance.get('HF_MISSION_ENHANCER_MODEL') ?? 'allenai/led-base-16384').trim();
    final timeoutMsRaw = (RuntimeEnvService.instance.get('HF_MISSION_ENHANCER_TIMEOUT_MS') ?? '').trim();
    final timeoutMs = int.tryParse(timeoutMsRaw) ?? 12000;

    final prompt = _buildPrompt(title: t, description: d, expectedMinutes: expectedMinutes);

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
                // Works for text-generation models; harmless for many text2text models.
                'max_new_tokens': 260,
                'temperature': 0.35,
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
        // HF often returns a JSON body with an "error" message.
        return _enhanceLocal(title: t, description: d, expectedMinutes: expectedMinutes);
      }

      final decoded = jsonDecode(resp.body);
      final out = _parseHfOutput(decoded);
      final cleaned = (out ?? '').trim();
      if (cleaned.isEmpty) {
        return _enhanceLocal(title: t, description: d, expectedMinutes: expectedMinutes);
      }

      // Keep runaway outputs under control.
      if (cleaned.length > 2200) {
        return cleaned.substring(0, 2200).trimRight();
      }
      return cleaned;
    } catch (_) {
      return _enhanceLocal(title: t, description: d, expectedMinutes: expectedMinutes);
    }
  }

  static String _buildPrompt({
    required String title,
    required String description,
    required int? expectedMinutes,
  }) {
    final timeboxLine = expectedMinutes != null && expectedMinutes > 0
        ? 'Expected length: ~$expectedMinutes minutes.'
        : 'Expected length: choose a quick first sprint (15–25 minutes).';

    // Designed to work with instruction-following text2text models.
    // If the model is not instruction tuned, we still fall back cleanly.
    return (
      'Rewrite and improve the mission description for a productivity app.\n'
      'Return plain text only.\n'
      'Format exactly like this:\n'
      'Objective: ...\n'
      'Timebox: ...\n'
      '\n'
      'Plan:\n'
      '- ...\n'
      '- ...\n'
      '- ...\n'
      '\n'
      'Done when:\n'
      '- ...\n'
      '- ...\n'
      '\n'
      'Notes:\n'
      '...\n'
      '\n'
      'Title: $title\n'
      '$timeboxLine\n'
      'Current notes: ${description.isEmpty ? '(none)' : description}\n'
    );
  }

  static String? _parseHfOutput(Object? decoded) {
    // Common HF outputs:
    // - [{"generated_text": "..."}]
    // - [{"summary_text": "..."}]
    // - {"generated_text": "..."}
    // - {"error": "..."}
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
      final error = decoded['error'];
      if (error is String) return null;
    }
    if (decoded is String) return decoded;
    return null;
  }

  static String _enhanceLocal({
    required String title,
    required String description,
    int? expectedMinutes,
  }) {
    final t = title.trim();
    final d = description.trim();

    if (t.isEmpty && d.isEmpty) {
      return '';
    }

    final steps = _suggestSteps(t.isNotEmpty ? t : d);
    final timebox = expectedMinutes != null && expectedMinutes > 0
        ? 'Timebox: ~$expectedMinutes min.'
        : 'Timebox: pick a quick first sprint (15–25 min).';

    final objective = t.isNotEmpty ? t : _titleFromDescription(d);

    final buffer = StringBuffer();
    buffer.writeln('Objective: $objective');
    buffer.writeln(timebox);
    buffer.writeln();

    buffer.writeln('Plan:');
    for (final s in steps) {
      buffer.writeln('- $s');
    }
    buffer.writeln();

    buffer.writeln('Done when:');
    buffer.writeln('- You can point to a concrete outcome (notes, commit, completed set, sent message, etc.).');
    buffer.writeln('- Next step is written down (so you restart fast next time).');

    if (d.isNotEmpty) {
      buffer.writeln();
      buffer.writeln('Notes:');
      buffer.writeln(d);
    }

    return buffer.toString().trim();
  }

  static String _titleFromDescription(String d) {
    if (d.isEmpty) return 'Make progress';
    final line = d.split(RegExp(r'\r?\n')).first.trim();
    if (line.isEmpty) return 'Make progress';
    return line.length > 60 ? '${line.substring(0, 60).trim()}…' : line;
  }

  static List<String> _suggestSteps(String text) {
    final lower = text.toLowerCase();

    if (lower.contains('study') || lower.contains('learn') || lower.contains('read')) {
      return const [
        'Pick one sub-topic (avoid “everything”).',
        'Do 20 minutes of focused input (read/watch).',
        'Write a 5-bullet summary + 1 question to answer next.',
      ];
    }

    if (lower.contains('code') || lower.contains('build') || lower.contains('implement') || lower.contains('bug')) {
      return const [
        'Define “done” in one sentence.',
        'Do the smallest possible next change (one file / one function).',
        'Run/verify, then write the next step before you stop.',
      ];
    }

    if (lower.contains('workout') || lower.contains('gym') || lower.contains('lift') || lower.contains('run')) {
      return const [
        'Warm up (2–5 minutes).',
        'Do the main set (track reps/time).',
        'Cool down + log what to improve next session.',
      ];
    }

    if (lower.contains('clean') || lower.contains('organize') || lower.contains('tidy')) {
      return const [
        'Choose a single area (desk, room corner, inbox).',
        'Set a 10–20 min timer and remove obvious clutter first.',
        'Stop when the timer ends; note the next area to tackle.',
      ];
    }

    return const [
      'Choose the smallest next action.',
      'Work in one focused sprint (no multitasking).',
      'Capture the result + the next step.',
    ];
  }
}
