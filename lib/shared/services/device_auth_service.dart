import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';

/// Wrapper around [LocalAuthentication] that is safe to call on platforms
/// without plugin support (e.g., tests/web).
class DeviceAuthService {
  final LocalAuthentication _auth;

  DeviceAuthService({LocalAuthentication? auth}) : _auth = auth ?? LocalAuthentication();

  Future<bool> isSupported() async {
    try {
      // isDeviceSupported covers both biometrics and device credentials.
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<bool> authenticate({
    required String reason,
  }) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false,
          stickyAuth: true,
          useErrorDialogs: true,
        ),
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}
