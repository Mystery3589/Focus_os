import 'dart:math' as math;

/// Centralized fatigue mechanics.
///
/// Design goals:
/// - Deterministic + testable (pure functions)
/// - Fatigue is 0..[maxFatigue]
/// - Higher fatigue recovers more slowly (nonlinear recovery)
/// - Fatigue affects focus-derived XP and MP recovery/drain
class FatigueService {
  /// Default fatigue cap (legacy scale).
  ///
  /// Most callers should pass a user-specific cap when available.
  static const int maxFatigue = 100;

  /// Minutes after which we apply additional long-session fatigue.
  static const int longSessionThresholdMinutes = 45;

  /// How many minutes per additional long-session fatigue step.
  static const int longSessionStepMinutes = 15;

  static int _normMax(int max) => math.max(1, max);

  /// Clamp fatigue into the canonical 0..[maxFatigue] range.
  ///
  /// When a user-specific cap is available, pass it in.
  static int clamp(int value, {int maxFatigue = FatigueService.maxFatigue}) => value.clamp(0, _normMax(maxFatigue));

  /// XP multiplier for focus-derived XP based on fatigue.
  ///
  /// Linear mapping:
  /// - fatigue 0   -> 1.00
  /// - fatigue 100 -> 0.70
  static double xpMultiplier(int fatigue, {int maxFatigue = FatigueService.maxFatigue}) {
    final cap = _normMax(maxFatigue);
    final f = clamp(fatigue, maxFatigue: cap);
    final m = 1.0 - (f / cap) * 0.30;
    return m.clamp(0.70, 1.00);
  }

  /// MP recovery multiplier for passive recovery ticks.
  ///
  /// Linear mapping:
  /// - fatigue 0   -> 1.00
  /// - fatigue 100 -> 0.55
  static double mpRecoveryMultiplier(int fatigue, {int maxFatigue = FatigueService.maxFatigue}) {
    final cap = _normMax(maxFatigue);
    final f = clamp(fatigue, maxFatigue: cap);
    final m = 1.0 - (f / cap) * 0.45;
    return m.clamp(0.55, 1.00);
  }

  /// Adjust focus-derived XP.
  static int applyFatigueToFocusXp(int rawXp, {required int fatigue, int maxFatigue = FatigueService.maxFatigue}) {
    if (rawXp <= 0) return 0;
    final mult = xpMultiplier(fatigue, maxFatigue: maxFatigue);
    return math.max(0, (rawXp * mult).round());
  }

  /// Fatigue gained when completing a focus session.
  ///
  /// - Base fatigue scales with minutes (roughly 1 per 12 minutes).
  /// - Long sessions add extra fatigue after [longSessionThresholdMinutes].
  static int fatigueGainForFocusMinutes(int minutes, {int maxFatigue = FatigueService.maxFatigue}) {
    final m = math.max(0, minutes);
    if (m <= 0) return 0;

    final base = math.max(1, (m / 12.0).ceil());
    final extra = fatigueLongSessionExtra(m);
    final cap = _normMax(maxFatigue);
    return (base + extra).clamp(0, cap);
  }

  static int fatigueLongSessionExtra(int minutes) {
    final m = math.max(0, minutes);
    if (m <= longSessionThresholdMinutes) return 0;

    final over = m - longSessionThresholdMinutes;
    return math.max(1, (over / longSessionStepMinutes).ceil());
  }

  /// Fatigue gained for skipping a suggested break.
  static int fatigueGainForBreakSkipped() => 3;

  /// Fatigue recovered for taking a break (instant recovery).
  static int fatigueRecoveryForBreakTaken() => 4;

  /// Fatigue recovered when pausing a running focus session.
  static int fatigueRecoveryForPause() => 2;

  /// Fatigue gained for completing a workout based on difficulty (1..5).
  static int fatigueGainForWorkoutDifficulty(int difficultyRating) {
    final d = difficultyRating.clamp(1, 5);
    // 1..5 => 1..5, with a small bump for hard days.
    final bump = d >= 4 ? 2 : 0;
    return (d + bump).clamp(0, 10);
  }

  /// Passive fatigue recovery per idle tick.
  ///
  /// IMPORTANT: Nonlinear requirement:
  /// - higher fatigue recovers more slowly.
  ///
  /// This returns the amount to subtract from fatigue.
  static int fatigueRecoveryPerIdleTick(int currentFatigue, {int maxFatigue = FatigueService.maxFatigue}) {
    final cap = _normMax(maxFatigue);
    final f = clamp(currentFatigue, maxFatigue: cap);
    if (f <= 0) return 0;

    final pct = f / cap;
    if (pct >= 0.80) return 1;
    if (pct >= 0.60) return 2;
    if (pct >= 0.40) return 3;
    if (pct >= 0.20) return 4;
    return 5;
  }

  /// Apply passive fatigue recovery repeatedly for offline periods.
  ///
  /// [periods] represents the number of idle recovery ticks elapsed.
  static int applyOfflineIdleRecovery({required int fatigue, required int periods, int maxFatigue = FatigueService.maxFatigue}) {
    final cap = _normMax(maxFatigue);
    var f = clamp(fatigue, maxFatigue: cap);
    var p = math.max(0, periods);
    if (p == 0 || f == 0) return f;

    // Apply in bracket-sized chunks to avoid huge loops after long offline time.
    // Brackets and step sizes are defined by [fatigueRecoveryPerIdleTick].
    while (p > 0 && f > 0) {
      // Chunk within the current bracket where the step is constant.
      if (f >= (cap * 0.80).ceil()) {
        const step = 1;
        final bracketFloor = (cap * 0.80).ceil();
        final nextTop = bracketFloor - 1;
        final ticksToExitBracket = math.max(0, f - nextTop);
        final t = math.min(p, ticksToExitBracket);
        f = clamp(f - t * step, maxFatigue: cap);
        p -= t;
      } else if (f >= (cap * 0.60).ceil()) {
        const step = 2;
        final nextTop = (cap * 0.60).ceil() - 1;
        final ticksToExitBracket = ((f - nextTop + step - 1) ~/ step);
        final t = math.min(p, ticksToExitBracket);
        f = clamp(f - t * step, maxFatigue: cap);
        p -= t;
      } else if (f >= (cap * 0.40).ceil()) {
        const step = 3;
        final nextTop = (cap * 0.40).ceil() - 1;
        final ticksToExitBracket = ((f - nextTop + step - 1) ~/ step);
        final t = math.min(p, ticksToExitBracket);
        f = clamp(f - t * step, maxFatigue: cap);
        p -= t;
      } else if (f >= (cap * 0.20).ceil()) {
        const step = 4;
        final nextTop = (cap * 0.20).ceil() - 1;
        final ticksToExitBracket = ((f - nextTop + step - 1) ~/ step);
        final t = math.min(p, ticksToExitBracket);
        f = clamp(f - t * step, maxFatigue: cap);
        p -= t;
      } else {
        const step = 5;
        final ticksToZero = ((f + step - 1) ~/ step);
        final t = math.min(p, ticksToZero);
        f = clamp(f - t * step, maxFatigue: cap);
        p -= t;
      }
    }

    return f;
  }

  /// MP drain when completing a focus session.
  ///
  /// This is intentionally modest so MP doesn't become frustrating.
  static int mpDrainForFocusCompletion({required int minutes, required int fatigue, int maxFatigue = FatigueService.maxFatigue}) {
    final m = math.max(0, minutes);
    if (m <= 0) return 0;

    final base = math.max(0, (m / 25.0).floor());
    final cap = _normMax(maxFatigue);
    final f = clamp(fatigue, maxFatigue: cap);
    final extra = (f / cap) >= 0.70 ? 1 : 0;
    final longExtra = fatigueLongSessionExtra(m) >= 2 ? 1 : 0;
    return (base + extra + longExtra).clamp(0, 8);
  }
}
