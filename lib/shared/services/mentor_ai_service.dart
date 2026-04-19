import 'dart:convert';
import 'dart:collection';

import 'package:http/http.dart' as http;

import 'runtime_env_service.dart';

/// Lightweight mentor/coach text generator.
///
/// Design goals:
/// - Safe by default: offline + deterministic (no network).
/// - Optional remote boost: Hugging Face Inference API when enabled.
/// - Never throws: always falls back to local heuristics.
class MentorAiService {
  static const int _maxCacheEntries = 120;
  static final LinkedHashMap<String, String> _cache = LinkedHashMap();

  /// Generate a mentor reply to the user's question.
  ///
  /// Runtime env keys (optional):
  /// - AI_PROVIDER=local|hf (default: local)
  /// - HF_API_TOKEN=... (required when provider=hf)
  /// - HF_TEXT_MODEL=... (default: google/flan-t5-base)
  /// - HF_TEXT_TIMEOUT_MS=... (default: 12000)
  static Future<String> reply({
    required String question,
    String? context,
  }) async {
    final q = question.trim();
    final c = (context ?? '').trim();
    if (q.isEmpty) return '';

    // Cache key includes provider + model so switching models/providers doesn't serve stale results.
    final provider = (RuntimeEnvService.instance.get('AI_PROVIDER') ?? 'local').trim().toLowerCase();
    final token = (RuntimeEnvService.instance.get('HF_API_TOKEN') ?? '').trim();
    final model = (RuntimeEnvService.instance.get('HF_TEXT_MODEL') ?? 'google/flan-t5-base').trim();
    final cacheKey = provider == 'hf' && token.isNotEmpty
        ? 'hf|$model|$q|$c'
        : 'local|$q|$c';

    final cached = _cache.remove(cacheKey);
    if (cached != null) {
      // Mark as most-recently-used.
      _cache[cacheKey] = cached;
      return cached;
    }
    if (provider != 'hf') {
      final out = _replyLocal(question: q, context: c.isEmpty ? null : c);
      _writeCache(cacheKey, out);
      return out;
    }
    if (token.isEmpty) {
      final out = _replyLocal(question: q, context: c.isEmpty ? null : c);
      _writeCache(cacheKey, out);
      return out;
    }
    final timeoutMsRaw = (RuntimeEnvService.instance.get('HF_TEXT_TIMEOUT_MS') ?? '').trim();
    final timeoutMs = int.tryParse(timeoutMsRaw) ?? 12000;

    final prompt = _buildPrompt(question: q, context: c);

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
                'max_new_tokens': 220,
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
        final out = _replyLocal(question: q, context: c.isEmpty ? null : c);
        _writeCache(cacheKey, out);
        return out;
      }

      final decoded = jsonDecode(resp.body);
      final out = _parseHfOutput(decoded);
      final cleaned = (out ?? '').trim();
      if (cleaned.isEmpty) {
        final out = _replyLocal(question: q, context: c.isEmpty ? null : c);
        _writeCache(cacheKey, out);
        return out;
      }

      if (cleaned.length > 2200) {
        final out = cleaned.substring(0, 2200).trimRight();
        _writeCache(cacheKey, out);
        return out;
      }
      _writeCache(cacheKey, cleaned);
      return cleaned;
    } catch (_) {
      final out = _replyLocal(question: q, context: c.isEmpty ? null : c);
      _writeCache(cacheKey, out);
      return out;
    }
  }

  static void _writeCache(String key, String value) {
    if (key.isEmpty) return;
    if (value.isEmpty) return;
    _cache[key] = value;
    while (_cache.length > _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
  }

  static String _buildPrompt({
    required String question,
    required String context,
  }) {
    final ctx = context.trim();
    final ctxBlock = ctx.isEmpty ? '' : 'Context: $ctx\n';

    return (
      'You are a focused, tactical productivity mentor inside a gamified app.\n'
      'Return plain text only.\n'
      'Be concise and actionable.\n'
      'Format exactly like:\n'
      'Quick read: ...\n'
      'Next 10 minutes:\n'
      '- ...\n'
      '- ...\n'
      'If stuck, ask yourself:\n'
      '- ...\n'
      '\n'
      '$ctxBlock'
      'Question: $question\n'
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

  static String _replyLocal({
    required String question,
    String? context,
  }) {
    final q = question.trim();
    if (q.isEmpty) return '';

    final lower = q.toLowerCase();
    final ctx = (context ?? '').trim();

    String quickRead;
    List<String> next10;
    List<String> stuck;

    if (lower.contains('habit') || lower.contains('routine') || lower.contains('discipline')) {
      quickRead = 'Make it tiny, make it obvious, then repeat until it feels automatic.';
      next10 = [
        'Pick the smallest version you can do even on a bad day (30–90 seconds).',
        'Choose a trigger (after coffee / after brushing / after opening laptop).',
        'Write down a simple reward (checkmark, music, tea, 2 minutes guilt-free scroll).',
      ];
      stuck = [
        'What is the “two-minute version” of this habit?',
        'What will I do when I miss a day (how do I restart within 24h)?',
      ];
    } else if (lower.contains('study') || lower.contains('learn') || lower.contains('exam')) {
      quickRead = 'Don’t study longer—study narrower. One concept, one output.';
      next10 = [
        'Pick 1 sub-topic and define the output (summary, flashcards, practice questions).',
        'Do 8 minutes of focused input (read/watch) with notes ON.',
        'Spend 2 minutes writing a 5-bullet recap + 1 question to answer next.',
      ];
      stuck = [
        'What would “done for today” look like in one screenshot?',
        'What’s the next measurable question I can answer?',
      ];
    } else if (lower.contains('code') || lower.contains('bug') || lower.contains('implement') || lower.contains('build')) {
      quickRead = 'Shrink the problem until you can change one file confidently.';
      next10 = [
        'Write a one-sentence definition of “done”.',
        'Make the smallest next change (one function / one widget / one test).',
        'Verify quickly (run/check), then write the next step before you stop.',
      ];
      stuck = [
        'What’s the smallest thing I can do that would prove I’m on the right track?',
        'Can I write a failing test or a quick repro first?',
      ];
    } else {
      quickRead = 'Pick one outcome, timebox it, and take the next obvious step.';
      next10 = [
        'Write the outcome in one sentence (what exists when you’re done).',
        'Choose a 10–15 minute sprint and remove distractions.',
        'Start with the easiest sub-step that produces visible progress.',
      ];
      stuck = [
        'If I could only do ONE thing next, what would move the needle most?',
        'What am I avoiding (uncertainty, boredom, fear of being wrong)?',
      ];
    }

    final b = StringBuffer();
    if (ctx.isNotEmpty) {
      b.writeln('Quick read: $quickRead');
      b.writeln('');
      b.writeln('(Context noted: $ctx)');
    } else {
      b.writeln('Quick read: $quickRead');
    }
    b.writeln();
    b.writeln('Next 10 minutes:');
    for (final s in next10) {
      b.writeln('- $s');
    }
    b.writeln();
    b.writeln('If stuck, ask yourself:');
    for (final s in stuck) {
      b.writeln('- $s');
    }

    return b.toString().trim();
  }
}
