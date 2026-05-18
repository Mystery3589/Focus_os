import 'package:shared_preferences/shared_preferences.dart';

/// Persists pinned AI inbox message IDs (per device).
///
/// We keep this separate from the main UserStats payload to avoid migrations
/// for purely UI-level personalization.
class AiInboxPinPrefs {
  static const String keyPinnedIds = 'ai_inbox_pinned_ids_v1';

  static Future<Set<String>> getPinnedIds() async {
    final prefs = await SharedPreferences.getInstance();
    final list = prefs.getStringList(keyPinnedIds) ?? const <String>[];
    return list.where((e) => e.trim().isNotEmpty).toSet();
  }

  static Future<void> setPinnedIds(Set<String> ids) async {
    final prefs = await SharedPreferences.getInstance();
    final list = ids.where((e) => e.trim().isNotEmpty).toList(growable: false);
    await prefs.setStringList(keyPinnedIds, list);
  }

  static Future<Set<String>> togglePinned(String id) async {
    final next = await getPinnedIds();
    if (next.contains(id)) {
      next.remove(id);
    } else {
      next.add(id);
    }
    await setPinnedIds(next);
    return next;
  }
}
