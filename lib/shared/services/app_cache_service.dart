import 'package:flutter/painting.dart';

import 'online_festival_calendar_service.dart';
import 'public_holiday_service.dart';

class AppCacheClearResult {
  final int removedPrefKeys;
  final bool imageMemoryCacheCleared;

  const AppCacheClearResult({
    required this.removedPrefKeys,
    required this.imageMemoryCacheCleared,
  });
}

/// Clears non-essential caches (not user data).
///
/// This is intentionally conservative: it clears cached network-derived data
/// (holiday lists, online calendar downloads) and in-memory image cache.
///
/// It does NOT delete saved user state, restore points, or sync configuration.
class AppCacheService {
  AppCacheService._();

  static final AppCacheService instance = AppCacheService._();

  Future<AppCacheClearResult> clearAllCaches({
    bool clearImageMemoryCache = true,
  }) async {
    var removed = 0;

    // SharedPreferences-backed caches.
    removed += await OnlineFestivalCalendarService.instance.clearCache();
    removed += await PublicHolidayService.instance.clearCache();

    // In-memory image cache (safe; may reduce memory use).
    var clearedImage = false;
    if (clearImageMemoryCache) {
      try {
        final cache = PaintingBinding.instance.imageCache;
        cache.clear();
        cache.clearLiveImages();
        clearedImage = true;
      } catch (_) {
        clearedImage = false;
      }
    }

    return AppCacheClearResult(removedPrefKeys: removed, imageMemoryCacheCleared: clearedImage);
  }
}
