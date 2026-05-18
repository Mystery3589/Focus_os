import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../models/active_focus_session_sync.dart';

/// Latest active-session state observed from Drive (when Drive-primary is enabled).
///
/// This is intentionally NOT persisted inside `UserStats`.
final activeFocusSessionSyncProvider = StateProvider<ActiveFocusSessionSyncState?>((ref) {
  return null;
});
