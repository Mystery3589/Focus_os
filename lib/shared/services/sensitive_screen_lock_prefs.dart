import 'package:shared_preferences/shared_preferences.dart';

/// Preferences for optional device-auth locks on sensitive screens.
///
/// This is intentionally stored in SharedPreferences (per device).
/// If enabled, the screen will prompt for biometrics/device credentials.
class SensitiveScreenLockPrefs {
  static const String keyLockAiInbox = 'sensitive_lock_ai_inbox_v1';
  static const String keyLockCloudRestore = 'sensitive_lock_cloud_restore_v1';
  static const String keyLockFinance = 'sensitive_lock_finance_v1';

  static Future<bool> lockAiInboxEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyLockAiInbox) ?? false;
  }

  static Future<void> setLockAiInboxEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyLockAiInbox, enabled);
  }

  static Future<bool> lockCloudRestoreEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyLockCloudRestore) ?? false;
  }

  static Future<void> setLockCloudRestoreEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyLockCloudRestore, enabled);
  }

  static Future<bool> lockFinanceEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(keyLockFinance) ?? false;
  }

  static Future<void> setLockFinanceEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(keyLockFinance, enabled);
  }
}
