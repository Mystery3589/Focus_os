import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/wellbeing_state.dart';
import 'runtime_env_service.dart';

/// Updates the user's Body/Mind scores.
///
/// This service is intentionally conservative:
/// - It never throws.
/// - It validates and clamps outputs.
/// - When Hugging Face is required but not configured/reachable, it returns the
///   current state with a short error string so UI can show a banner.
///
/// Runtime env keys:
/// - WELLBEING_AI_PROVIDER=hf|local (default: hf)
/// - HF_API_TOKEN=... (required when provider=hf)
/// - HF_WELLBEING_MODEL=... (default: google/flan-t5-base)
/// - HF_WELLBEING_TIMEOUT_MS=... (default: 12000)
class WellbeingAiService {
  /// Compute an updated wellbeing state.
  ///
  /// [signal] is a bounded, structured summary of what happened since the last
  /// score update (missions, habits, consistency). Keep it small and privacy-safe.
  static Future<WellbeingState> update({
    required WellbeingState current,
    required Map<String, dynamic> signal,
    int? nowMs,
  }) async {
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    final provider = (RuntimeEnvService.instance.get('WELLBEING_AI_PROVIDER') ?? 'hf').trim().toLowerCase();
    if (provider == 'local') {
      final next = _updateLocal(current: current, signal: signal, nowMs: now);
      return next.copyWith(lastAiError: null);
    }

    final token = (RuntimeEnvService.instance.get('HF_API_TOKEN') ?? '').trim();
    if (token.isEmpty) {
      return current.copyWith(
        lastScoredAtMs: now,
        lastAiModel: null,
        lastAiExplanation: null,
        lastAiError: 'AI not configured (missing HF_API_TOKEN).',
      );
    }

    final model = (RuntimeEnvService.instance.get('HF_WELLBEING_MODEL') ?? 'google/flan-t5-base').trim();
    final timeoutMsRaw = (RuntimeEnvService.instance.get('HF_WELLBEING_TIMEOUT_MS') ?? '').trim();
    final timeoutMs = int.tryParse(timeoutMsRaw) ?? 12000;

    final payload = {
      'current': current.toJson(),
      'signal': signal,
      'nowMs': now,
      'instructions': {
        'format': 'json',
        'fields': ['bodyPct', 'mindPct', 'explanation'],
        'constraints': {
          'bodyPct': {'min': 0, 'max': 100},
          'mindPct': {'min': 0, 'max': 100},
        }
      },
    };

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
              // Some instruction-following models use `inputs`.
              // We send compact JSON and ask for JSON back.
              'inputs': jsonEncode(payload),
              'parameters': {
                'max_new_tokens': 220,
                'temperature': 0.2,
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
        return current.copyWith(
          lastScoredAtMs: now,
          lastAiModel: model,
          lastAiExplanation: null,
          lastAiError: 'AI request failed (${resp.statusCode}).',
        );
      }

      final decoded = jsonDecode(resp.body);
      final text = _parseHfText(decoded);
      final parsed = _parseModelJson(text);
      if (parsed == null) {
        return current.copyWith(
          lastScoredAtMs: now,
          lastAiModel: model,
          lastAiExplanation: null,
          lastAiError: 'AI returned an unparseable response.',
        );
      }

      final nextBody = parsed['bodyPct'];
      final nextMind = parsed['mindPct'];

      if (nextBody is! int || nextMind is! int) {
        return current.copyWith(
          lastScoredAtMs: now,
          lastAiModel: model,
          lastAiExplanation: null,
          lastAiError: 'AI response missing required fields.',
        );
      }

      final explanation = parsed['explanation'];
      return current.copyWith(
        bodyPct: nextBody,
        mindPct: nextMind,
        lastScoredAtMs: now,
        lastAiModel: model,
        lastAiExplanation: explanation is String ? explanation : null,
        lastAiError: null,
      );
    } catch (_) {
      return current.copyWith(
        lastScoredAtMs: now,
        lastAiModel: model,
        lastAiExplanation: null,
        lastAiError: 'AI unreachable right now.',
      );
    }
  }

  static WellbeingState _updateLocal({
    required WellbeingState current,
    required Map<String, dynamic> signal,
    required int nowMs,
  }) {
    // Deterministic fallback used for tests/dev.
    // The goal is not to be “smart”, just stable and monotonic.
    final bodyDelta = _num(signal['bodyDelta']) ?? 0;
    final mindDelta = _num(signal['mindDelta']) ?? 0;

    // Keep updates small to avoid surprising jumps.
    final nextBody = (current.bodyPct + bodyDelta.round()).clamp(0, 100).toInt();
    final nextMind = (current.mindPct + mindDelta.round()).clamp(0, 100).toInt();

    return current.copyWith(
      bodyPct: nextBody,
      mindPct: nextMind,
      lastScoredAtMs: nowMs,
      lastAiModel: 'local',
      lastAiExplanation: 'Local deterministic scoring (dev/test).',
    );
  }

  static num? _num(Object? v) {
    if (v is num) return v;
    if (v is String) return num.tryParse(v);
    return null;
  }

  static String? _parseHfText(Object? decoded) {
    // HF common outputs:
    // - [{"generated_text": "..."}]
    // - {"generated_text": "..."}
    // - A raw string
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

  static Map<String, dynamic>? _parseModelJson(String? text) {
    final raw = (text ?? '').trim();
    if (raw.isEmpty) return null;

    // Some models wrap JSON in text; try to extract the first {...} block.
    final start = raw.indexOf('{');
    final end = raw.lastIndexOf('}');
    if (start < 0 || end < 0 || end <= start) return null;

    final slice = raw.substring(start, end + 1);
    try {
      final decoded = jsonDecode(slice);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
      return null;
    } catch (_) {
      return null;
    }
  }
}
