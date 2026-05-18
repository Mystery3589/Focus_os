import 'package:flutter_test/flutter_test.dart';

import 'package:focus_flutter/shared/services/streak_timeline_service.dart';

void main() {
  test('buildCells returns contiguous days ending today (oldest -> newest)', () {
    final now = DateTime(2026, 4, 15, 18, 30);

    final minutes = <int, int>{
      // 2026-04-14
      20260414: 25,
      // 2026-04-15
      20260415: 60,
    };

    final cells = StreakTimelineService.buildCells(minutes, now: now, days: 7);

    expect(cells.length, 7);

    // Oldest should be 6 days before 2026-04-15.
    expect(cells.first.dayKey, 20260409);
    expect(cells.last.dayKey, 20260415);

    // Missing days default to 0.
    expect(cells[cells.length - 3].dayKey, 20260413);
    expect(cells[cells.length - 3].minutes, 0);

    // Provided values pass through.
    expect(cells[cells.length - 2].dayKey, 20260414);
    expect(cells[cells.length - 2].minutes, 25);
    expect(cells.last.minutes, 60);
  });

  test('intensityBucket maps minutes to 4 levels', () {
    expect(StreakTimelineService.intensityBucket(0), 0);
    expect(StreakTimelineService.intensityBucket(-5), 0);

    expect(StreakTimelineService.intensityBucket(1), 1);
    expect(StreakTimelineService.intensityBucket(24), 1);

    expect(StreakTimelineService.intensityBucket(25), 2);
    expect(StreakTimelineService.intensityBucket(59), 2);

    expect(StreakTimelineService.intensityBucket(60), 3);
    expect(StreakTimelineService.intensityBucket(120), 3);
  });
}
