import 'package:shared_preferences/shared_preferences.dart';

class DiaryLockPrefs {
  static const String _keyDiaryLockEnabled = 'diary_lock_enabled_v1';

  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDiaryLockEnabled) ?? false;
  }

  static Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDiaryLockEnabled, enabled);
  }
}
