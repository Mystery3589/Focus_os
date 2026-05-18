import '../models/user_stats.dart';

class FocusShieldService {
  FocusShieldService._();

  static final FocusShieldService instance = FocusShieldService._();

  Future<void> applyConfig(DistractionControlSettings settings) async {}

  Future<void> setFocusActive(bool active) async {}

  Future<void> openNotificationListenerSettings() async {}

  Future<void> openAccessibilitySettings() async {}

  Future<void> openWindowsNotificationsSettings() async {}

  Future<void> openWindowsDoNotDisturbSettings() async {}
}
