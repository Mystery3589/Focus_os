import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Called by the Flutter test harness to run the test executable.
/// This allows installing global test-time mocks (e.g. platform channels).
import 'dart:async';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();

  const MethodChannel tzChannel = MethodChannel('flutter_timezone');

  // Mock `getLocalTimezone` to avoid MissingPluginException in tests.
  TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(tzChannel, (MethodCall call) async {
    if (call.method == 'getLocalTimezone') return 'UTC';
    return null;
  });

  // Run the real test main and await if it's async.
  await testMain();
}
