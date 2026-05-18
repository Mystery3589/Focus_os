/// Utilities for rewriting `.env` files while preserving unrelated lines.
///
/// Goals:
/// - Preserve comments and ordering as much as possible.
/// - Update existing KEY=... lines in-place.
/// - Append missing keys at the end under a marker.
///
/// Notes:
/// - This is intentionally conservative and line-based (no multiline values).
/// - We treat `export KEY=VALUE` as a key assignment line.
library;

class DotEnvRewriter {
  static String rewrite({
    required String raw,
    Map<String, String> setValues = const <String, String>{},
    Set<String> clearKeys = const <String>{},
    Set<String> removeKeys = const <String>{},
    String markerComment = '# --- Disciplo runtime env (managed) ---',
  }) {
    final newline = raw.contains('\r\n') ? '\r\n' : '\n';
    final inputLines = raw.split(RegExp(r'\r?\n'));

    final out = <String>[];
    final handledSet = <String>{};
    final handledClear = <String>{};

    for (final originalLine in inputLines) {
      final key = _tryParseKey(originalLine);
      if (key == null) {
        out.add(originalLine);
        continue;
      }

      if (removeKeys.contains(key)) {
        // Remove all occurrences.
        continue;
      }

      final setValue = setValues[key];
      if (setValue != null) {
        out.add('$key=$setValue');
        handledSet.add(key);
        continue;
      }

      if (clearKeys.contains(key)) {
        out.add('$key=');
        handledClear.add(key);
        continue;
      }

      out.add(originalLine);
    }

    final remainingSetKeys = setValues.keys.where((k) => !handledSet.contains(k) && !removeKeys.contains(k)).toList()..sort();
    final remainingClearKeys = clearKeys.where((k) => !handledClear.contains(k) && !removeKeys.contains(k)).toList()..sort();

    if (remainingSetKeys.isNotEmpty || remainingClearKeys.isNotEmpty) {
      // Ensure there is a blank line before appending our block when the file
      // already has content.
      if (out.isNotEmpty && out.last.trim().isNotEmpty) {
        out.add('');
      }
      out.add(markerComment);

      for (final k in remainingSetKeys) {
        out.add('$k=${setValues[k] ?? ''}');
      }
      for (final k in remainingClearKeys) {
        out.add('$k=');
      }
    }

    // Join using the original newline style when possible.
    var result = out.join(newline);

    // Preserve trailing newline if the original had one, or if we appended keys.
    final originalHadTrailingNewline = raw.endsWith('\n') || raw.endsWith('\r\n');
    if ((originalHadTrailingNewline || (remainingSetKeys.isNotEmpty || remainingClearKeys.isNotEmpty)) && result.isNotEmpty && !result.endsWith('\n')) {
      result += newline;
    }

    return result;
  }

  static String? _tryParseKey(String line) {
    var t = line.trimLeft();
    if (t.isEmpty) return null;
    if (t.startsWith('#')) return null;

    if (t.startsWith('export ')) {
      t = t.substring('export '.length).trimLeft();
    }

    final eq = t.indexOf('=');
    if (eq <= 0) return null;

    final key = t.substring(0, eq).trim();
    if (key.isEmpty) return null;
    return key;
  }
}
