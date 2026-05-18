import '../shared/services/runtime_env_service.dart';

/// Centralized environment/config access.
///
/// Precedence (highest to lowest):
/// 1) Runtime env (editable in-app, stored in app support dir)
/// 2) Compile-time defines (via --dart-define / --dart-define-from-file)
/// 3) Code defaults
///
/// This lets users override built-in defaults without rebuilding, while still
/// supporting local developer configuration via `.env` files.
class AppEnv {
  const AppEnv._();

  static String _runtime(String key) => (RuntimeEnvService.instance.get(key) ?? '').trim();

  static String _preferString({
    required String key,
    required String compileTime,
    String defaultValue = '',
  }) {
    final r = _runtime(key);
    if (r.isNotEmpty) return r;
    final c = compileTime.trim();
    if (c.isNotEmpty) return c;
    return defaultValue;
  }

  static int _preferInt({
    required String key,
    required String compileTime,
    required int defaultValue,
    int? min,
    int? max,
  }) {
    final s = _preferString(key: key, compileTime: compileTime);
    final parsed = int.tryParse(s);
    var v = parsed ?? defaultValue;
    if (min != null) v = v < min ? min : v;
    if (max != null) v = v > max ? max : v;
    return v;
  }

  // --- Test gates ---
  static bool get isFlutterTest => const bool.fromEnvironment('FLUTTER_TEST');

  // --- Google Drive OAuth (desktop loopback) ---
  static String get googleOAuthDesktopClientId => _preferString(
        key: 'GOOGLE_OAUTH_DESKTOP_CLIENT_ID',
        compileTime: const String.fromEnvironment('GOOGLE_OAUTH_DESKTOP_CLIENT_ID'),
      );

  static String get googleOAuthDesktopClientSecret => _preferString(
        key: 'GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET',
        compileTime: const String.fromEnvironment('GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET'),
      );

  // --- Finance ---
  static String get financeFxProvider => _preferString(
        key: 'FINANCE_FX_PROVIDER',
        compileTime: const String.fromEnvironment('FINANCE_FX_PROVIDER'),
      );

  static String get financeFxApiKey => _preferString(
        key: 'FINANCE_FX_API_KEY',
        compileTime: const String.fromEnvironment('FINANCE_FX_API_KEY'),
      );

  // --- Mentor AI (chat) ---
  static String get mentorAiProvider => _preferString(
        key: 'AI_PROVIDER',
        compileTime: const String.fromEnvironment('AI_PROVIDER'),
        defaultValue: 'local',
      ).toLowerCase();

  static String get hfApiToken => _preferString(
        key: 'HF_API_TOKEN',
        compileTime: const String.fromEnvironment('HF_API_TOKEN'),
      );

  static String get hfTextModel => _preferString(
        key: 'HF_TEXT_MODEL',
        compileTime: const String.fromEnvironment('HF_TEXT_MODEL'),
        defaultValue: 'google/flan-t5-base',
      );

  static int get hfTextTimeoutMs => _preferInt(
        key: 'HF_TEXT_TIMEOUT_MS',
        compileTime: const String.fromEnvironment('HF_TEXT_TIMEOUT_MS'),
        defaultValue: 12000,
        min: 1000,
        max: 60000,
      );

  // --- Mission description enhancer ---
  static String get missionAiProvider => _preferString(
        key: 'MISSION_AI_PROVIDER',
        compileTime: const String.fromEnvironment('MISSION_AI_PROVIDER'),
        defaultValue: 'local',
      ).toLowerCase();

  static String get hfMissionEnhancerModel => _preferString(
        key: 'HF_MISSION_ENHANCER_MODEL',
        compileTime: const String.fromEnvironment('HF_MISSION_ENHANCER_MODEL'),
        defaultValue: 'allenai/led-base-16384',
      );

  static int get hfMissionEnhancerTimeoutMs => _preferInt(
        key: 'HF_MISSION_ENHANCER_TIMEOUT_MS',
        compileTime: const String.fromEnvironment('HF_MISSION_ENHANCER_TIMEOUT_MS'),
        defaultValue: 12000,
        min: 1000,
        max: 60000,
      );

  // --- Wellbeing scoring (Body/Mind) ---
  static String get wellbeingAiProvider => _preferString(
        key: 'WELLBEING_AI_PROVIDER',
        compileTime: const String.fromEnvironment('WELLBEING_AI_PROVIDER'),
        defaultValue: 'hf',
      ).toLowerCase();

  static String get hfWellbeingModel => _preferString(
        key: 'HF_WELLBEING_MODEL',
        compileTime: const String.fromEnvironment('HF_WELLBEING_MODEL'),
        defaultValue: 'google/flan-t5-base',
      );

  static int get hfWellbeingTimeoutMs => _preferInt(
        key: 'HF_WELLBEING_TIMEOUT_MS',
        compileTime: const String.fromEnvironment('HF_WELLBEING_TIMEOUT_MS'),
        defaultValue: 12000,
        min: 1000,
        max: 60000,
      );

  // --- Habit domain tagging (Body/Mind) ---
  static String get habitDomainAiProvider => _preferString(
        key: 'HABIT_DOMAIN_AI_PROVIDER',
        compileTime: const String.fromEnvironment('HABIT_DOMAIN_AI_PROVIDER'),
        defaultValue: 'local',
      ).toLowerCase();
}
