import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:focus_flutter/shared/services/app_cache_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppCacheService.clearAllCaches removes known cache keys', () async {
    SharedPreferences.setMockInitialValues({
      // PublicHolidayService cache.
      'public_holidays_IN_2026': '[]',
      'public_holidays_US_2025': '[]',

      // OnlineFestivalCalendarService cache (any version prefix).
      'online_festival_ics_v2_deadbeef_2026': '{"calendarName":null,"events":[]}',
      'online_festival_ics_v1_deadbeef_2025': '{"calendarName":null,"events":[]}',

      // Unrelated prefs should remain.
      'some_other_key': 'keep',
    });

    final before = await SharedPreferences.getInstance();
    expect(before.getString('some_other_key'), 'keep');

    final result = await AppCacheService.instance.clearAllCaches(clearImageMemoryCache: false);

    final after = await SharedPreferences.getInstance();
    expect(after.getString('some_other_key'), 'keep');

    expect(after.getString('public_holidays_IN_2026'), isNull);
    expect(after.getString('public_holidays_US_2025'), isNull);
    expect(after.getString('online_festival_ics_v2_deadbeef_2026'), isNull);
    expect(after.getString('online_festival_ics_v1_deadbeef_2025'), isNull);

    expect(result.removedPrefKeys, 4);
  });
}
