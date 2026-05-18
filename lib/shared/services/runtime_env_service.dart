import 'dart:async';

import 'package:flutter/foundation.dart';

import 'env_file_service.dart';

/// Runtime env/config backed by an app-owned `.env` file.
///
/// Why this exists:
/// - `--dart-define` and `String.fromEnvironment()` are compile-time.
/// - Editing a project `.env` file is not viable on mobile.
///
/// This service provides a cross-platform, runtime-updatable key/value store.
class RuntimeEnvService {
  RuntimeEnvService._();

  static final RuntimeEnvService instance = RuntimeEnvService._();

  String? _path;
  Map<String, String> _values = const {};

  bool get isInitialized => _path != null;

  String? get envPath => _path;

  Map<String, String> get values => _values;

  String? get(String key) => _values[key];

  /// Loads env values from the app-owned `.env` file.
  Future<void> init() async {
    if (kIsWeb) {
      _path = null;
      _values = const {};
      return;
    }

    final path = await EnvFileService.instance.findDefaultEnvPath();
    if (path == null) {
      _path = null;
      _values = const {};
      return;
    }
    _path = path;

    // Best-effort: ensure a file exists so the editor has something to open.
    await EnvFileService.instance.ensureExists(path: path);
    await reload();
  }

  Future<void> reload() async {
    final path = _path;
    if (path == null) return;

    final raw = await EnvFileService.instance.readEnv(path: path);
    _values = _parseDotEnv(raw ?? '');
  }

  Future<void> saveRaw(String rawContents) async {
    final path = _path;
    if (path == null) return;

    await EnvFileService.instance.writeEnv(path: path, contents: rawContents);
    _values = _parseDotEnv(rawContents);
  }

  static Map<String, String> _parseDotEnv(String raw) {
    final out = <String, String>{};
    final lines = raw.split(RegExp(r'\r?\n'));

    for (var line in lines) {
      line = line.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#')) continue;
      if (line.startsWith('export ')) {
        line = line.substring('export '.length).trim();
      }

      final eq = line.indexOf('=');
      if (eq <= 0) continue;

      final key = line.substring(0, eq).trim();
      var value = line.substring(eq + 1).trim();

      // Strip surrounding quotes.
      if (value.length >= 2) {
        final first = value[0];
        final last = value[value.length - 1];
        if ((first == '"' && last == '"') || (first == "'" && last == "'")) {
          value = value.substring(1, value.length - 1);
        }
      }

      if (key.isEmpty) continue;
      out[key] = value;
    }

    return out;
  }
}
