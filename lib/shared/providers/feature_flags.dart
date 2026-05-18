import 'package:flutter_riverpod/flutter_riverpod.dart';

// Runtime feature flags to allow gradual removal of cross-cutting features.
// Default values are conservative (enabled) so behavior is unchanged until
// a flag is explicitly toggled in higher-level code or tests.
final enableLevelingProvider = Provider<bool>((ref) => true);
