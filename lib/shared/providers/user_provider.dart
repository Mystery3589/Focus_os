import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../models/finance.dart';
import '../models/user_stats.dart';
import '../models/quest.dart';
import '../models/focus_session.dart';
import '../models/skill.dart';
import '../models/user_event.dart';
import '../models/focus_event.dart';
import '../models/habit.dart';
import '../models/habit_intent.dart';
import '../models/workout.dart';
import '../models/active_focus_session_sync.dart';
import '../models/principle.dart';
import '../services/notification_service.dart';
import '../services/drive_sync_service.dart';
import '../services/job_title_unlock_service.dart';
import '../services/local_backup_service.dart';
import '../services/backup_crypto_service.dart';
import '../services/device_auth_service.dart';
import '../services/device_identity_service.dart';
import '../services/workout_plan_service.dart';
import '../services/doctrine_service.dart';
import '../services/focus_shield_service.dart';
import '../services/fatigue_service.dart';
import '../services/sensitive_screen_lock_prefs.dart';
import '../services/habit_domain_ai_service.dart';
import 'active_focus_session_sync_provider.dart';
import 'level_up_provider.dart';
import 'feature_flags.dart';

final userProvider = StateNotifierProvider<UserNotifier, UserStats>((ref) {
  return UserNotifier(ref);
});

/// Set to true once the user has provided a non-empty profile name.
///
/// Used to avoid showing the onboarding name prompt during early startup
/// before stats have finished loading (common on some Android devices).
const String prefHasOnboardedName = 'userHasOnboardedName';

class WorkoutHistoryImportResult {
  final bool ok;
  final int addedCompletions;
  final int skippedCompletions;
  final int addedWeights;
  final int skippedWeights;
  final String? error;

  const WorkoutHistoryImportResult({
    required this.ok,
    required this.addedCompletions,
    required this.skippedCompletions,
    required this.addedWeights,
    required this.skippedWeights,
    this.error,
  });

  const WorkoutHistoryImportResult.ok({
    required this.addedCompletions,
    required this.skippedCompletions,
    required this.addedWeights,
    required this.skippedWeights,
  }) : ok = true,
       error = null;

  const WorkoutHistoryImportResult.fail(String message)
    : ok = false,
      addedCompletions = 0,
      skippedCompletions = 0,
      addedWeights = 0,
      skippedWeights = 0,
      error = message;
}

class UserNotifier extends StateNotifier<UserStats> {
  final Ref ref;

  UserNotifier(this.ref) : super(UserStats.initial()) {
    _loadUserStats();
  }

  bool _autoDownloadAttemptedThisRun = false;
  bool _notifiedCloudRestoreAuthUnsupportedThisRun = false;

  DeviceIdentity? _deviceIdentity;

  Timer? _recoveryTimer;
  Timer? _activeSessionHeartbeatTimer;
  Timer? _activeSessionPollTimer;
  Timer? _offlineRecoveryUploadTimer;
  int _lastActiveSessionSidecarUploadAtMs = 0;

  bool _didOfflineRecoveryThisRun = false;

  static const _uuid = Uuid();

  bool _hasRunningFocusSession(UserStats stats) {
    return stats.focus.openSessions.any((s) => s.status == 'running');
  }

  int _applyFocusXpFatigue(int rawXp, {int? fatigueOverride}) {
    final fatigue = fatigueOverride ?? state.fatigue;
    return FatigueService.applyFatigueToFocusXp(
      rawXp,
      fatigue: fatigue,
      maxFatigue: state.maxFatigue,
    );
  }

  static List<T> _prependBounded<T>(
    List<T> existing,
    T entry, {
    required int maxLen,
  }) {
    if (maxLen <= 0) return <T>[];
    if (existing.isEmpty) return <T>[entry];
    final out = <T>[entry, ...existing];
    return out.length > maxLen ? out.take(maxLen).toList(growable: false) : out;
  }

  bool get _isTestEnv {
    // Avoid importing flutter_test into lib/ code.
    try {
      final name = WidgetsBinding.instance.runtimeType.toString();
      return name.contains('TestWidgetsFlutterBinding') ||
          name.contains('AutomatedTestWidgetsFlutterBinding');
    } catch (_) {
      return false;
    }
  }

  Future<DeviceIdentity?> _deviceBestEffort() async {
    final cached = _deviceIdentity;
    if (cached != null) return cached;
    try {
      final id = await DeviceIdentityService.instance.getIdentity();
      _deviceIdentity = id;
      return id;
    } catch (_) {
      return null;
    }
  }

  bool _evaluatingUnlocks = false;

  void _evaluateAchievementUnlocks({int? nowMs}) {
    if (!mounted) return;
    if (_evaluatingUnlocks) return;
    _evaluatingUnlocks = true;
    try {
      final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

      final unlocks = JobTitleUnlockService.computeUnlocks(
        stats: state,
        jobCatalog: _jobCatalog,
        titleCatalog: _titleCatalog,
        nowMs: now,
      );
      if (unlocks.isEmpty) return;

      // Apply unlocks (do not auto-switch active job/title).
      for (final u in unlocks) {
        if (u.type == UnlockType.job) {
          _unlockJobInternal(u.name, setActive: false);
        } else {
          _unlockTitleInternal(u.name, setActive: false);
        }
      }

      // Ensure active selections are valid (defensive for legacy payloads).
      final nextJob =
          (state.job != null && state.unlockedJobs.contains(state.job))
          ? state.job
          : (state.unlockedJobs.isNotEmpty ? state.unlockedJobs.first : null);
      final nextTitle =
          (state.title != null && state.unlockedTitles.contains(state.title))
          ? state.title
          : (state.unlockedTitles.isNotEmpty
                ? state.unlockedTitles.first
                : null);

      String formatMessage() {
        const maxLines = 8;
        final shown = unlocks.take(maxLines).toList(growable: false);
        final extra = unlocks.length - shown.length;
        final lines = shown
            .map((u) => '- ${u.typeLabel}: ${u.name} — ${u.reason}')
            .join('\n');
        final more = extra > 0 ? '\n…and $extra more.' : '';
        return 'Achievement unlocked!\n$lines$more\n\nYou can select them in Profile.';
      }

      final message = formatMessage();
      final entry = AiInboxMessage(
        id: _uuid.v4(),
        text: message,
        createdAtMs: now,
        read: false,
      );

      state = state.copyWith(
        job: nextJob,
        title: nextTitle,
        pendingAiMessage: message,
        pendingAiMessageAtMs: now,
        aiInbox: [entry, ...state.aiInbox].take(200).toList(),
        // Legacy schedule no longer used.
        nextJobTitleGrantAtMs: null,
      );
    } finally {
      _evaluatingUnlocks = false;
    }
  }

  void _logFocusEvent({
    required String type,
    String? questId,
    String? sessionId,
    int? value,
    int? atMs,
  }) {
    final now = atMs ?? DateTime.now().millisecondsSinceEpoch;
    final entry = FocusEvent(
      id: _uuid.v4(),
      type: type,
      atMs: now,
      questId: questId,
      sessionId: sessionId,
      value: value,
    );

    // Bound the log to avoid unbounded growth.
    const maxEvents = 2000;
    final existing = state.focusEvents;
    final next = existing.length >= maxEvents
        ? [...existing.sublist(existing.length - (maxEvents - 1)), entry]
        : [...existing, entry];
    state = state.copyWith(focusEvents: next);

    _evaluateDoctrineOnFocusEvent(entry, nowMs: now);
  }

  void _safeUnawaited(Future<void> Function() fn) {
    unawaited(() async {
      if (!mounted) return;
      try {
        await fn();
      } catch (_) {
        // Best-effort: swallow errors in background tasks.
      }
    }());
  }

  void _evaluateDoctrineOnFocusEvent(FocusEvent event, {required int nowMs}) {
    if (!mounted) return;
    if (state.principles.isEmpty) return;

    final res = DoctrineService.evaluateOnFocusEvent(
      principles: state.principles,
      event: event,
      nowMs: nowMs,
      uuid: _uuid.v4,
    );

    _applyDoctrineEvaluationResult(res, nowMs: nowMs);
  }

  void _applyDoctrineEvaluationResult(
    DoctrineEvaluationResult res, {
    required int nowMs,
    bool persist = true,
  }) {
    if (!mounted) return;
    if (res.newEvents.isEmpty && res.aiInboxMessage == null) return;

    // Bound the log to avoid unbounded growth.
    const maxEvents = 2000;
    final existing = state.principleEvents;
    final appended = [...existing, ...res.newEvents];
    final nextEvents = appended.length > maxEvents
        ? appended.sublist(appended.length - maxEvents)
        : appended;

    var nextState = state.copyWith(
      principles: res.updatedPrinciples,
      principleEvents: nextEvents,
    );

    final inbox = res.aiInboxMessage;
    if (inbox != null && inbox.trim().isNotEmpty) {
      final entry = AiInboxMessage(
        id: _uuid.v4(),
        text: inbox.trim(),
        createdAtMs: nowMs,
        read: false,
      );
      nextState = nextState.copyWith(
        pendingAiMessage: entry.text,
        pendingAiMessageAtMs: nowMs,
        aiInbox: [entry, ...nextState.aiInbox].take(200).toList(),
      );
    }

    state = nextState;
    if (persist) {
      _saveUserStats();
    }
  }

  int _totalFocusMsFromSegments(
    List<FocusSegment> segments, {
    required int nowMs,
  }) {
    int total = 0;
    for (final s in segments) {
      final end = s.endMs ?? nowMs;
      final delta = end - s.startMs;
      if (delta > 0) total += delta;
    }
    return total;
  }

  int _nextBreakIntervalMinutes({
    required FocusOpenSession session,
    required BreakSettings settings,
  }) {
    final minI = settings.minIntervalMinutes.clamp(5, 24 * 60);
    final maxI = settings.maxIntervalMinutes.clamp(minI, 24 * 60);

    // Stable-ish RNG: based on session id and offer count.
    final seed =
        session.id.hashCode ^
        session.questId.hashCode ^
        session.createdAt ^
        (session.breakOffers * 997);
    final rng = Random(seed);
    if (maxI == minI) return minI;
    return minI + rng.nextInt(maxI - minI + 1);
  }

  /// Offers a break for a paused session if due, or always when [force] is true.
  ///
  /// Returns the break offer (minutes + skip bonus) if an offer was created.
  ({int breakMinutes, int skipBonusXp, bool issued, String? reason})?
  offerBreakForSession(
    String sessionId, {
    bool force = false,
    bool issued = false,
    bool allowDuringRunning = false,
  }) {
    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return null;

    final session = focus.openSessions[idx];
    final isPaused = session.status == 'paused';
    final isRunning = session.status == 'running';
    final director = focus.settings.aiDirector;
    final allowRunningOffers =
        allowDuringRunning && director.allowBreakOffersDuringRunning;
    if (!(isPaused || (allowRunningOffers && isRunning))) return null;

    final settings = focus.settings.breaks;
    if (!settings.enabled && !force) return null;

    final now = DateTime.now().millisecondsSinceEpoch;
    final totalMs = _totalFocusMsFromSegments(session.segments, nowMs: now);
    final totalMinutes = (totalMs / 60000).floor();
    final dueBySchedule = totalMinutes >= session.nextBreakAtTotalMinutes;
    var due = dueBySchedule;

    // Fatigue-aware early break suggestion: when running and very fatigued,
    // allow the offer a few minutes earlier to encourage pacing.
    final aggr = director.breakAggressiveness.clamp(0.5, 2.0);

    var dueByFatigue = false;
    if (!due && isRunning && allowRunningOffers && state.maxFatigue > 0) {
      final fatiguePct = state.fatigue / state.maxFatigue;
      final earlyWindow = fatiguePct >= 0.85
          ? (10 * aggr).round()
          : fatiguePct >= 0.75
          ? (5 * aggr).round()
          : 0;

      if (earlyWindow > 0 &&
          totalMinutes >= (session.nextBreakAtTotalMinutes - earlyWindow)) {
        due = true;
        dueByFatigue = true;
      }
    }

    // If the user keeps skipping breaks, become a bit more persistent.
    var dueBySkips = false;
    if (!due &&
        isRunning &&
        allowRunningOffers &&
        session.breaksSkipped > session.breaksTaken &&
        session.breakOffers >= 2) {
      final nudge = max(1, (3 * aggr).round());
      if (totalMinutes >= (session.nextBreakAtTotalMinutes - nudge)) {
        due = true;
        dueBySkips = true;
      }
    }
    if (!force && !due) return null;

    String? reason;
    if (force) {
      reason = issued ? 'Break issued.' : 'Break suggested.';
    } else if (dueByFatigue) {
      reason = 'High fatigue — take a quick recovery break.';
    } else if (dueBySkips) {
      reason = 'You’ve skipped a few breaks — time to reset.';
    } else if (dueBySchedule) {
      reason = 'Scheduled break — short rests improve recovery.';
    }

    var nextInterval = _nextBreakIntervalMinutes(
      session: session,
      settings: settings,
    );
    if (isRunning && allowRunningOffers && state.maxFatigue > 0) {
      final fatiguePct = (state.fatigue / state.maxFatigue).clamp(0.0, 1.0);
      final skipFactor =
          (1.0 - (session.breaksSkipped.clamp(0, 10) * 0.03 * aggr)).clamp(
            0.60,
            1.0,
          );
      final fatigueFactor = (1.0 - fatiguePct * 0.25 * aggr).clamp(0.60, 1.0);
      final scaled = (nextInterval * skipFactor * fatigueFactor).round();
      nextInterval = max(5, scaled);
      // Respect the user-configured upper bound; allow going below min when fatigued.
      nextInterval = min(
        nextInterval,
        settings.maxIntervalMinutes.clamp(5, 24 * 60),
      );
    }
    final nextThreshold = (totalMinutes + nextInterval).clamp(0, 1 << 30);

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: session.status,
      segments: session.segments,
      distractions: session.distractions,
      deviceId: session.deviceId,
      deviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: session.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: nextThreshold,
      breakOffers: session.breakOffers + 1,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: focus.activeSessionId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    _logFocusEvent(
      type: issued ? 'break_issued' : 'break_offer',
      questId: session.questId,
      sessionId: session.id,
      atMs: now,
    );

    return (
      breakMinutes: settings.breakMinutes,
      skipBonusXp: settings.skipBonusXp,
      issued: issued,
      reason: reason,
    );
  }

  void recordBreakTaken(String sessionId) {
    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final s = focus.openSessions[idx];

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: s.id,
      questId: s.questId,
      heading: s.heading,
      createdAt: s.createdAt,
      status: s.status,
      segments: s.segments,
      distractions: s.distractions,
      deviceId: s.deviceId,
      deviceLabel: s.deviceLabel,
      lastHeartbeatAtMs: s.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: s.nextBreakAtTotalMinutes,
      breakOffers: s.breakOffers,
      breaksTaken: s.breaksTaken + 1,
      breaksSkipped: s.breaksSkipped,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: focus.activeSessionId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    // Breaks are a direct recovery lever.
    final recovered = FatigueService.fatigueRecoveryForBreakTaken();
    if (recovered > 0 && state.fatigue > 0) {
      state = state.copyWith(
        fatigue: FatigueService.clamp(
          state.fatigue - recovered,
          maxFatigue: state.maxFatigue,
        ),
      );
    }

    _logFocusEvent(type: 'break_taken', questId: s.questId, sessionId: s.id);
    _saveUserStats();
  }

  void recordBreakSkipped(String sessionId) {
    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;
    final s = focus.openSessions[idx];

    final bonus = focus.settings.breaks.skipBonusXp;

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: s.id,
      questId: s.questId,
      heading: s.heading,
      createdAt: s.createdAt,
      status: s.status,
      segments: s.segments,
      distractions: s.distractions,
      deviceId: s.deviceId,
      deviceLabel: s.deviceLabel,
      lastHeartbeatAtMs: s.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: s.nextBreakAtTotalMinutes,
      breakOffers: s.breakOffers,
      breaksTaken: s.breaksTaken,
      breaksSkipped: s.breaksSkipped + 1,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: focus.activeSessionId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    // Skipping breaks increases fatigue.
    final gain = FatigueService.fatigueGainForBreakSkipped();
    if (gain > 0) {
      state = state.copyWith(
        fatigue: FatigueService.clamp(
          state.fatigue + gain,
          maxFatigue: state.maxFatigue,
        ),
      );
    }

    _logFocusEvent(type: 'break_skipped', questId: s.questId, sessionId: s.id);
    if (bonus > 0) {
      final adjusted = _applyFocusXpFatigue(bonus);
      _logFocusEvent(
        type: 'bonus_xp',
        questId: s.questId,
        sessionId: s.id,
        value: adjusted,
      );
      addExp(adjusted);
    } else {
      _saveUserStats();
    }
  }

  Future<SharedPreferences?> _prefsBestEffort() async {
    // On some Android builds, plugins can be briefly unavailable during very early startup.
    // Instead of crashing, retry a few times.
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        return await SharedPreferences.getInstance();
      } catch (_) {
        // Small backoff: 40ms, 80ms, 160ms, 320ms
        final delayMs = 40 * (1 << attempt);
        await Future<void>.delayed(Duration(milliseconds: delayMs));
      }
    }
    return null;
  }

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  void addDistractionNote(String sessionId, {required String text, int? atMs}) {
    final cleaned = text.trim();
    if (cleaned.isEmpty) return;

    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;

    final session = focus.openSessions[idx];
    if (session.status == 'abandoned') return;

    final now = atMs ?? DateTime.now().millisecondsSinceEpoch;
    final nextNotes = <DistractionNote>[
      ...session.distractions,
      DistractionNote(atMs: now, text: cleaned),
    ];

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: session.status,
      segments: session.segments,
      distractions: nextNotes,
      deviceId: session.deviceId,
      deviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: session.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: session.nextBreakAtTotalMinutes,
      breakOffers: session.breakOffers,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: focus.activeSessionId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    _logFocusEvent(
      type: 'distraction_note',
      questId: session.questId,
      sessionId: session.id,
      atMs: now,
    );
    // Treat as live-session update (avoid full Drive rewrites).
    _saveUserStats(markDirtyForSync: false);
    _scheduleActiveSessionSyncUpdate();
  }

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  static const List<String> _jobCatalog = <String>[
    'Novice',
    'Apprentice',
    'Adventurer',
    'Scout',
    'Tactician',
    'Artisan',
    'Scholar',
    'Sentinel',
    'Pathfinder',
    'Strategist',
    'Warden',
    'Chronomancer',
    'Seeker',
    'Craftmaster',
    'Field Medic',
    'Navigator',
    'Archivist',
    'Vanguard',
    'Ranger',
    'Commander',
  ];

  static const List<String> _titleCatalog = <String>[
    'Rookie',
    'The Focused',
    'The Patient',
    'The Persistent',
    'The Steady',
    'Task Breaker',
    'Timekeeper',
    'Momentum Builder',
    'Streak Starter',
    'Streak Keeper',
    'Streak Guardian',
    'Streak Titan',
    'Mindful Worker',
    'Storm Calmer',
    'The Unshaken',
    'The Reliable',
    'The Determined',
    'The Prepared',
    'The Unstoppable',
    'The Disciplined',
    'The Strategist',
    'The Builder',
    'The Finisher',
    'The Quiet Force',
  ];

  @override
  void dispose() {
    _recoveryTimer?.cancel();
    _recoveryTimer = null;
    _activeSessionHeartbeatTimer?.cancel();
    _activeSessionHeartbeatTimer = null;
    _activeSessionPollTimer?.cancel();
    _activeSessionPollTimer = null;
    _offlineRecoveryUploadTimer?.cancel();
    _offlineRecoveryUploadTimer = null;
    super.dispose();
  }

  Future<void> _loadUserStats() async {
    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) {
      _startRecoveryTimer();
      return;
    }

    // Cache a per-install device id for cross-device focus semantics.
    _safeUnawaited(() => _deviceBestEffort());

    final jsonString = prefs.getString('soloLevelUpUserStats');
    if (jsonString != null) {
      try {
        final jsonMap = jsonDecode(jsonString);
        state = UserStats.fromJson(jsonMap);
        _migrateLegacySkillMissionsToQuests();
        _didOfflineRecoveryThisRun = false;
        _checkOfflineRecovery(prefs);
        _applyOverduePenalties();
        // Catch up unlocks deterministically based on progress.
        _evaluateAchievementUnlocks();

        // Best-effort: prime Android focus shield with latest config + state.
        _safeUnawaited(() => FocusShieldService.instance.applyConfig(state.distractionControls));
        final session = _currentNonAbandonedOpenSession();
        final running =
            session != null &&
            session.status == 'running' &&
            state.focus.activeSessionId != null;
        _safeUnawaited(() => FocusShieldService.instance.setFocusActive(running));
      } catch (e) {
        // print('Error loading stats: $e');
      }
    }
    _startRecoveryTimer();

    // If offline HP/MP recovery applied during initial load, optionally push
    // the updated cache to Drive (best-effort) so other devices can see regen.
    _scheduleOfflineRecoveryUploadOnOpen();

    // Optional: download cloud backup on startup and overwrite local state.
    // This is intentionally best-effort and runs after local load so the UI
    // can render even if Drive is slow/unavailable.
    _safeUnawaited(() => _maybeAutoDownloadFromDriveOnOpen(prefs));

    // Drive-primary live focus session sync (best-effort).
    _startActiveSessionSyncLoops();
  }

  void _scheduleOfflineRecoveryUploadOnOpen() {
    if (!mounted) return;
    if (_isTestEnv) return;
    if (!_didOfflineRecoveryThisRun) return;

    // One-shot, delayed so startup isn't blocked.
    _offlineRecoveryUploadTimer?.cancel();
    _offlineRecoveryUploadTimer = Timer(const Duration(seconds: 6), () {
      _safeUnawaited(() => _maybeUploadAfterOfflineRecovery());
    });
  }

  Future<void> _maybeUploadAfterOfflineRecovery() async {
    if (!mounted) return;
    if (_isTestEnv) return;

    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) return;

    // Respect conflict pausing.
    final conflictPending =
        prefs.getBool(DriveSyncService.prefConflictPending) ?? false;
    if (conflictPending) return;

    final drivePrimary =
        prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? false;
    final autoUpload = prefs.getBool(DriveSyncService.prefAutoUpload) ?? false;
    if (!(drivePrimary || autoUpload)) return;

    await DriveSyncService.instance.signInSilently();
    final signedIn = await DriveSyncService.instance.isSignedIn();
    if (!signedIn) return;

    // Upload without snapshots; this is just a small derived update.
    final json = exportUserStatsJson(pretty: false);
    await DriveSyncService.instance.uploadLatest(
      json,
      allowDailySnapshot: false,
    );
  }

  void _startActiveSessionSyncLoops() {
    if (!mounted) return;
    if (_isTestEnv) return;

    _ensureActiveSessionPollLoop();
    _updateActiveSessionHeartbeatLoop();
    // Publish current state once (paused/running/none).
    _safeUnawaited(() => _publishActiveSessionSidecar());
  }

  void _ensureActiveSessionPollLoop() {
    if (!mounted) return;
    if (_isTestEnv) return;
    if (_activeSessionPollTimer != null) return;

    _activeSessionPollTimer = Timer.periodic(const Duration(seconds: 18), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _safeUnawaited(() => _pollActiveSessionFromDrive());
    });
  }

  void _scheduleActiveSessionSyncUpdate() {
    if (!mounted) return;
    if (_isTestEnv) return;
    _updateActiveSessionHeartbeatLoop();
    _safeUnawaited(() => _publishActiveSessionSidecar());
  }

  FocusOpenSession? _currentNonAbandonedOpenSession() {
    final focus = state.focus;

    final activeId = focus.activeSessionId;
    if (activeId != null) {
      final idx = focus.openSessions.indexWhere((s) => s.id == activeId);
      if (idx != -1) {
        final s = focus.openSessions[idx];
        if (s.status != 'abandoned') return s;
      }
    }

    // Fallback: find a paused session (we enforce only one non-abandoned open session).
    return focus.openSessions.cast<FocusOpenSession?>().firstWhere(
      (s) => s != null && s.status != 'abandoned',
      orElse: () => null,
    );
  }

  ActiveFocusSessionSyncState? _buildActiveSessionSidecarPayload({
    required int nowMs,
  }) {
    final session = _currentNonAbandonedOpenSession();
    if (session == null) return null;

    final status = session.status;
    if (status != 'running' && status != 'paused') return null;

    int accumulatedMs = 0;
    int? runningSinceMs;
    for (final seg in session.segments) {
      final end = seg.endMs;
      if (end == null) {
        runningSinceMs = seg.startMs;
      } else {
        accumulatedMs += (end - seg.startMs);
      }
    }
    if (status != 'running') {
      runningSinceMs = null;
    }

    return ActiveFocusSessionSyncState(
      schemaVersion: ActiveFocusSessionSyncState.currentSchemaVersion,
      sessionId: session.id,
      questId: session.questId,
      heading: session.heading,
      status: status,
      createdAtMs: session.createdAt,
      accumulatedMs: accumulatedMs,
      runningSinceMs: runningSinceMs,
      controlledByDeviceId: session.deviceId,
      controlledByDeviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: nowMs,
    );
  }

  Future<void> _publishActiveSessionSidecar({bool heartbeat = false}) async {
    if (!mounted) return;
    if (_isTestEnv) return;

    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) return;

    final drivePrimary =
        prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? false;
    if (!drivePrimary) {
      // If Drive-primary is off, ensure UI doesn't show stale remote state.
      ref.read(activeFocusSessionSyncProvider.notifier).state = null;
      return;
    }

    // Throttle heartbeat uploads to avoid accidental spamming.
    final now = DateTime.now().millisecondsSinceEpoch;
    if (heartbeat && (now - _lastActiveSessionSidecarUploadAtMs) < 7000) return;

    await DriveSyncService.instance.signInSilently();
    final signedIn = await DriveSyncService.instance.isSignedIn();
    if (!signedIn) return;

    final payload = _buildActiveSessionSidecarPayload(nowMs: now);
    if (payload == null) {
      await DriveSyncService.instance.deleteActiveSession();
      ref.read(activeFocusSessionSyncProvider.notifier).state = null;
      _lastActiveSessionSidecarUploadAtMs = now;
      return;
    }

    final ok = await DriveSyncService.instance.uploadActiveSession(
      jsonEncode(payload.toJson()),
    );
    if (!ok) return;

    _lastActiveSessionSidecarUploadAtMs = now;
    ref.read(activeFocusSessionSyncProvider.notifier).state = payload;
  }

  Future<void> _pollActiveSessionFromDrive() async {
    if (!mounted) return;
    if (_isTestEnv) return;

    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) return;

    final drivePrimary =
        prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? false;
    if (!drivePrimary) {
      ref.read(activeFocusSessionSyncProvider.notifier).state = null;
      return;
    }

    await DriveSyncService.instance.signInSilently();
    final signedIn = await DriveSyncService.instance.isSignedIn();
    if (!signedIn) return;

    final dl = await DriveSyncService.instance.downloadActiveSession();
    if (dl == null || dl.json.trim().isEmpty) {
      ref.read(activeFocusSessionSyncProvider.notifier).state = null;
      return;
    }

    final decrypted = await BackupCryptoService.instance
        .maybeDecryptFromStorage(dl.json);
    if (decrypted == null || decrypted.trim().isEmpty) {
      ref.read(activeFocusSessionSyncProvider.notifier).state = null;
      return;
    }

    try {
      final decoded = jsonDecode(decrypted);
      if (decoded is! Map<String, dynamic>) return;
      final parsed = ActiveFocusSessionSyncState.fromJson(decoded);
      if (parsed.sessionId.trim().isEmpty || parsed.questId.trim().isEmpty) {
        ref.read(activeFocusSessionSyncProvider.notifier).state = null;
        return;
      }
      ref.read(activeFocusSessionSyncProvider.notifier).state = parsed;
    } catch (_) {
      // Ignore invalid payloads (best-effort).
    }
  }

  void _updateActiveSessionHeartbeatLoop() {
    _activeSessionHeartbeatTimer?.cancel();
    _activeSessionHeartbeatTimer = null;

    if (!mounted) return;
    if (_isTestEnv) return;

    final focus = state.focus;
    final activeId = focus.activeSessionId;
    if (activeId == null) return;

    final idx = focus.openSessions.indexWhere((s) => s.id == activeId);
    if (idx == -1) return;
    final session = focus.openSessions[idx];
    if (session.status != 'running') return;

    // Push immediately then maintain heartbeat while running.
    _safeUnawaited(() => _publishActiveSessionSidecar(heartbeat: true));
    _activeSessionHeartbeatTimer = Timer.periodic(const Duration(seconds: 20), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      _safeUnawaited(() => _publishActiveSessionSidecar(heartbeat: true));
    });
  }

  bool _isRemoteModifiedNewer(String remoteIso, String localIso) {
    final r = DateTime.tryParse(remoteIso);
    final l = DateTime.tryParse(localIso);
    if (r == null || l == null) return remoteIso.compareTo(localIso) > 0;
    return r.isAfter(l);
  }

  int _remoteIsoToUtcMs(String? iso) {
    if (iso == null) return 0;
    try {
      return DateTime.parse(iso).toUtc().millisecondsSinceEpoch;
    } catch (_) {
      return 0;
    }
  }

  void _notifyCloudRestoreAuthUnsupportedOnce() {
    if (_notifiedCloudRestoreAuthUnsupportedThisRun) return;
    _notifiedCloudRestoreAuthUnsupportedThisRun = true;
    pushAiInboxMessage(
      'Cloud restore is locked, but this device/platform does not support device authentication. Restore was blocked.',
      read: false,
      setPending: false,
    );
  }

  Future<bool> _ensureCloudRestoreUnlockedForOverwrite(
    SharedPreferences prefs,
  ) async {
    final locked =
        prefs.getBool(SensitiveScreenLockPrefs.keyLockCloudRestore) ?? false;
    if (!locked) return true;

    final auth = DeviceAuthService();
    final supported = await auth.isSupported();
    if (!supported) {
      _notifyCloudRestoreAuthUnsupportedOnce();
      return false;
    }

    return auth.authenticate(reason: 'Unlock to restore from cloud');
  }

  /// Polls Drive for a newer backup and overwrites local data when found.
  ///
  /// This is used for cross-device sync ("upload on device A" → "download on device B").
  ///
  /// Safety: always writes a local restore point before overwriting.
  Future<void> syncFromDriveIfRemoteNewer({bool force = false}) async {
    if (!mounted) return;

    // In widget/unit tests, never attempt Drive auth/sync. The google_sign_in
    // plugin uses timeouts which create pending timers under FakeAsync.
    if (_isTestEnv) return;

    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) return;

    // Reuse the existing overwrite toggle, but allow a stronger "Drive primary"
    // mode where Drive acts as the main storage.
    //
    // IMPORTANT: If the user is signed in but has never set the preference, we
    // default to Drive-primary to satisfy "Drive as main storage" behavior.
    final enabled =
        prefs.getBool(DriveSyncService.prefAutoDownloadOnOpen) ?? false;
    final hasDrivePrimaryPref = prefs.containsKey(
      DriveSyncService.prefDrivePrimaryStorage,
    );
    var drivePrimary =
        prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? false;

    // If the user explicitly configured storage behavior (pref exists), respect
    // it. If the pref is missing, we will attempt silent sign-in and then
    // default to Drive-primary when signed in.
    if (!force && !enabled && !drivePrimary && hasDrivePrimaryPref) return;

    await DriveSyncService.instance.signInSilently();
    final signedIn = await DriveSyncService.instance.isSignedIn();
    if (!signedIn) return;

    if (!hasDrivePrimaryPref) {
      // First-time defaults after a successful sign-in.
      drivePrimary = true;
      await prefs.setBool(DriveSyncService.prefDrivePrimaryStorage, true);
      await prefs.setBool(DriveSyncService.prefAutoUpload, true);
      await prefs.setBool(DriveSyncService.prefAutoDownloadOnOpen, true);
      await prefs.setBool(
        DriveSyncService.prefDrivePrimaryAutoResolveConflicts,
        true,
      );
    }

    final localSeenRemoteIso = prefs.getString(
      DriveSyncService.prefLastRemoteModified,
    );
    final remoteIso = await DriveSyncService.instance
        .peekLatestRemoteModifiedTimeRfc3339();

    // If Drive is primary storage and there's no remote yet, upload our current
    // local cache to initialize Drive.
    if (drivePrimary && (remoteIso == null || remoteIso.trim().isEmpty)) {
      final status = await DriveSyncService.instance.getStatus();
      final lastLocalSaveAt =
          status.lastLocalSaveAtMs ??
          prefs.getInt(DriveSyncService.prefLastLocalSaveAtMs) ??
          0;
      // Only upload if we've ever saved locally (avoid uploading totally empty installs).
      if (lastLocalSaveAt > 0) {
        final json = exportUserStatsJson(pretty: false);
        await DriveSyncService.instance.uploadLatest(
          json,
          allowDailySnapshot: true,
        );
      }
      return;
    }

    if (remoteIso == null || remoteIso.trim().isEmpty) return;

    // Drive primary: true bidirectional sync.
    if (drivePrimary) {
      final status = await DriveSyncService.instance.getStatus();
      final lastUploadAt = status.lastUploadAtMs ?? 0;
      final lastLocalSaveAt =
          status.lastLocalSaveAtMs ??
          prefs.getInt(DriveSyncService.prefLastLocalSaveAtMs) ??
          0;
      final remoteMs = _remoteIsoToUtcMs(remoteIso);

      final autoResolveConflicts =
          prefs.getBool(
            DriveSyncService.prefDrivePrimaryAutoResolveConflicts,
          ) ??
          true;
      if (autoResolveConflicts) {
        // If previously stuck in conflict mode, clear and continue.
        await prefs.remove(DriveSyncService.prefConflictPending);
        await prefs.remove(DriveSyncService.prefConflictRemoteModified);
        await prefs.remove(DriveSyncService.prefConflictDetectedAtMs);
      }

      final localHasUnuploadedChanges = lastLocalSaveAt > lastUploadAt + 1000;
      final remoteNewerThanLastUpload = remoteMs > lastUploadAt + 1000;

      // Conflict: both sides changed since our last successful upload.
      // Do NOT auto-pick a winner; ask the user to resolve from settings.
      if (!force &&
          localHasUnuploadedChanges &&
          remoteNewerThanLastUpload &&
          !autoResolveConflicts) {
        await prefs.setBool(DriveSyncService.prefConflictPending, true);
        await prefs.setString(
          DriveSyncService.prefConflictRemoteModified,
          remoteIso,
        );
        await prefs.setInt(
          DriveSyncService.prefConflictDetectedAtMs,
          DateTime.now().millisecondsSinceEpoch,
        );
        return;
      }

      // If remote is newer than our latest local save, pull it.
      if (force || (remoteMs > 0 && remoteMs > lastLocalSaveAt + 1000)) {
        final dl = await DriveSyncService.instance.downloadLatest();
        if (dl == null) return;

        final unlocked = await _ensureCloudRestoreUnlockedForOverwrite(prefs);
        if (!unlocked) return;

        final localBefore = exportUserStatsJson(pretty: false);
        try {
          await LocalBackupService.instance.saveRestorePoint(
            json: localBefore,
            reason: 'drive_primary_pull_remote_newer',
          );
        } catch (_) {}

        final ok = await importUserStatsJson(dl.json);
        if (!ok) return;

        await prefs.setInt(
          DriveSyncService.prefLastAutoDownloadAtMs,
          DateTime.now().millisecondsSinceEpoch,
        );
        return;
      }

      // Otherwise, if local has changes not uploaded yet, push them.
      if (force || localHasUnuploadedChanges) {
        final json = exportUserStatsJson(pretty: false);
        await DriveSyncService.instance.uploadLatest(
          json,
          allowDailySnapshot: true,
        );
      }
      return;
    }

    // Backup-style: only pull when remote is newer than our last seen remote.
    if (!force &&
        localSeenRemoteIso != null &&
        localSeenRemoteIso.trim().isNotEmpty) {
      if (!_isRemoteModifiedNewer(remoteIso, localSeenRemoteIso)) return;
    }

    final dl = await DriveSyncService.instance.downloadLatest();
    if (dl == null) return;

    final unlocked = await _ensureCloudRestoreUnlockedForOverwrite(prefs);
    if (!unlocked) return;

    final localBefore = exportUserStatsJson(pretty: false);
    try {
      await LocalBackupService.instance.saveRestorePoint(
        json: localBefore,
        reason: 'drive_auto_sync_remote_change',
      );
    } catch (_) {}

    final ok = await importUserStatsJson(dl.json);
    if (!ok) return;

    await prefs.setInt(
      DriveSyncService.prefLastAutoDownloadAtMs,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _maybeAutoDownloadFromDriveOnOpen(
    SharedPreferences prefs,
  ) async {
    if (!mounted) return;
    if (_autoDownloadAttemptedThisRun) return;
    _autoDownloadAttemptedThisRun = true;

    // In widget/unit tests, never attempt Drive auth/sync.
    if (_isTestEnv) return;

    final enabled =
        prefs.getBool(DriveSyncService.prefAutoDownloadOnOpen) ?? false;
    if (!enabled) return;

    // Try to authenticate silently.
    await DriveSyncService.instance.signInSilently();
    final signedIn = await DriveSyncService.instance.isSignedIn();
    if (!signedIn) return;

    final dl = await DriveSyncService.instance.downloadLatest();
    if (dl == null) return;

    final unlocked = await _ensureCloudRestoreUnlockedForOverwrite(prefs);
    if (!unlocked) return;

    // Save a local restore point before overwriting.
    final localBefore = exportUserStatsJson(pretty: false);
    try {
      await LocalBackupService.instance.saveRestorePoint(
        json: localBefore,
        reason: 'drive_auto_download_overwrite',
      );
    } catch (_) {
      // Best-effort; proceed with overwrite even if restore point fails.
    }

    // Overwrite local data with the remote backup.
    final ok = await importUserStatsJson(dl.json);
    if (ok) {
      await prefs.setInt(
        DriveSyncService.prefLastAutoDownloadAtMs,
        DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  bool _unlockJobInternal(String job, {bool setActive = true}) {
    final trimmed = job.trim();
    if (trimmed.isEmpty) return false;

    final updated = List<String>.from(state.unlockedJobs);
    final alreadyUnlocked = updated.contains(trimmed);
    if (!alreadyUnlocked) {
      updated.add(trimmed);
    }

    state = state.copyWith(
      unlockedJobs: updated,
      job: setActive ? trimmed : state.job,
    );
    return !alreadyUnlocked;
  }

  bool _unlockTitleInternal(String title, {bool setActive = true}) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;

    final updated = List<String>.from(state.unlockedTitles);
    final alreadyUnlocked = updated.contains(trimmed);
    if (!alreadyUnlocked) {
      updated.add(trimmed);
    }

    state = state.copyWith(
      unlockedTitles: updated,
      title: setActive ? trimmed : state.title,
    );
    return !alreadyUnlocked;
  }

  /// Unlock a new job and optionally make it active.
  ///
  /// Jobs are intended to be granted by the game's "AI".
  bool unlockJob(String job, {bool setActive = true}) {
    final changed = _unlockJobInternal(job, setActive: setActive);
    if (changed) _saveUserStats();
    return changed;
  }

  /// Unlock a new title and optionally make it active.
  ///
  /// Titles are intended to be granted by the game's "AI".
  bool unlockTitle(String title, {bool setActive = true}) {
    final changed = _unlockTitleInternal(title, setActive: setActive);
    if (changed) _saveUserStats();
    return changed;
  }

  /// Select your active job from already-unlocked jobs.
  void setActiveJob(String job) {
    final trimmed = job.trim();
    if (trimmed.isEmpty) return;
    if (!state.unlockedJobs.contains(trimmed)) return;
    if (state.job == trimmed) return;
    state = state.copyWith(job: trimmed);
    _saveUserStats();
  }

  /// Select your active title from already-unlocked titles.
  void setActiveTitle(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    if (!state.unlockedTitles.contains(trimmed)) return;
    if (state.title == trimmed) return;
    state = state.copyWith(title: trimmed);
    _saveUserStats();
  }

  Future<void> _saveUserStats({bool markDirtyForSync = true}) async {
    if (!mounted) return;

    // Unlocks are evaluated deterministically whenever we persist.
    // This keeps the UX consistent and avoids random/time-based grants.
    _evaluateAchievementUnlocks();

    final prefs = await _prefsBestEffort();
    if (!mounted) return;
    if (prefs == null) return;
    final payload = jsonEncode(state.toJson());
    await prefs.setString('soloLevelUpUserStats', payload);

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    // Always record local persistence time for diagnostics/UI.
    await prefs.setInt(DriveSyncService.prefLastLocalPersistAtMs, nowMs);

    // Used for best-effort sync conflict detection.
    // Only update when the change is "meaningful" for cross-device sync.
    if (markDirtyForSync) {
      await prefs.setInt(DriveSyncService.prefLastLocalSaveAtMs, nowMs);
    }

    final drivePrimary =
        prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? false;
    final autoUpload = prefs.getBool(DriveSyncService.prefAutoUpload) ?? false;
    final effectiveAutoUpload = drivePrimary || autoUpload;
    if (markDirtyForSync && effectiveAutoUpload) {
      DriveSyncService.instance.scheduleAutoUploadLatest(payload);
    }
  }

  /// Exports the current state to JSON for backups.
  ///
  /// Use [pretty] for human-readable formatting.
  String exportUserStatsJson({bool pretty = true}) {
    final map = state.toJson();
    if (!pretty) return jsonEncode(map);
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  /// Imports a backup JSON payload and overwrites local state.
  ///
  /// Returns `true` on success, `false` if the payload is invalid.
  ///
  /// Side effects:
  /// - runs migrations
  /// - restarts recovery timer
  /// - re-syncs notifications
  Future<bool> importUserStatsJson(String jsonString) async {
    try {
      final preservedName = state.name;
      final maybeDecrypted = await BackupCryptoService.instance
          .maybeDecryptFromStorage(jsonString);
      if (maybeDecrypted == null) return false;

      final decoded = jsonDecode(maybeDecrypted);
      if (decoded is! Map<String, dynamic>) return false;

      state = UserStats.fromJson(decoded);

      // If the incoming payload doesn't have a name (common when syncing between
      // devices that haven't completed onboarding), keep the existing local name
      // so we don't re-prompt every app start.
      if (state.name.trim().isEmpty && preservedName.trim().isNotEmpty) {
        state = state.copyWith(name: preservedName);
      }

      // If we end up with a non-empty name after import, remember onboarding.
      if (state.name.trim().isNotEmpty) {
        final prefs = await _prefsBestEffort();
        if (prefs != null) {
          await prefs.setBool(prefHasOnboardedName, true);
        }
      }

      // Bring older payloads forward.
      _migrateLegacySkillMissionsToQuests();
      _applyOverduePenalties();
      _startRecoveryTimer();
      _resyncAllNotifications();

      await _saveUserStats(markDirtyForSync: false);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Export workout history as JSON (clipboard friendly).
  ///
  /// This is intentionally *not* encrypted and does not contain the full app
  /// state; it's meant for moving workout history between installs.
  String exportWorkoutHistoryJson({bool pretty = true}) {
    final w = state.workout;
    final map = <String, dynamic>{
      'schema': 'disciplo_workout_history_v1',
      'exportedAtMs': DateTime.now().millisecondsSinceEpoch,
      'history': w.history.map((h) => h.toJson()).toList(growable: false),
      'weightLog': w.weightLog.map((e) => e.toJson()).toList(growable: false),
    };
    if (!pretty) return jsonEncode(map);
    return const JsonEncoder.withIndent('  ').convert(map);
  }

  static String _csvEscape(String v) {
    final needsQuotes =
        v.contains(',') ||
        v.contains('\n') ||
        v.contains('"') ||
        v.contains('\r');
    final escaped = v.replaceAll('"', '""');
    return needsQuotes ? '"$escaped"' : escaped;
  }

  static DateTime? _dateFromDayKey(int dayKey) {
    if (dayKey <= 0) return null;
    final y = dayKey ~/ 10000;
    final m = (dayKey % 10000) ~/ 100;
    final d = dayKey % 100;
    if (y < 1970 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final dt = DateTime(y, m, d);
    // DateTime normalizes invalid dates; verify exact.
    if (dt.year != y || dt.month != m || dt.day != d) return null;
    return dt;
  }

  /// Export workout history as CSV.
  ///
  /// Columns: date, dayKey, area, difficultyRating, caloriesBurned, exercises.
  String exportWorkoutHistoryCsv() {
    final history = state.workout.history.toList()
      ..sort((a, b) => a.dayKey.compareTo(b.dayKey));
    final rows = <String>[
      'date,dayKey,area,difficultyRating,caloriesBurned,exercises',
    ];
    for (final h in history) {
      final dt = _dateFromDayKey(h.dayKey);
      final dateStr = dt == null
          ? ''
          : '${dt.year.toString().padLeft(4, '0')}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final exercises = h.exercises
          .map((e) => e.name.trim())
          .where((s) => s.isNotEmpty)
          .join(' | ');
      rows.add(
        [
          _csvEscape(dateStr),
          _csvEscape(h.dayKey.toString()),
          _csvEscape(h.area),
          _csvEscape(h.difficultyRating.toString()),
          _csvEscape(h.caloriesBurned.toStringAsFixed(0)),
          _csvEscape(exercises),
        ].join(','),
      );
    }
    return rows.join('\n');
  }

  /// Import workout history JSON.
  ///
  /// Import behavior:
  /// - merges into existing history
  /// - ignores duplicate dayKeys (1 workout per day)
  /// - merges weight log entries, keyed by atMs
  WorkoutHistoryImportResult importWorkoutHistoryJson(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);

      List<dynamic>? rawHistory;
      List<dynamic>? rawWeights;

      if (decoded is List) {
        rawHistory = decoded;
      } else if (decoded is Map) {
        final m = Map<String, dynamic>.from(decoded);
        final h = m['history'];
        final w = m['weightLog'];
        rawHistory = h is List ? h : null;
        rawWeights = w is List ? w : null;

        // Back-compat: allow {workout:{history:[...]}}.
        if (rawHistory == null && m['workout'] is Map) {
          final wm = Map<String, dynamic>.from(m['workout'] as Map);
          final hh = wm['history'];
          final ww = wm['weightLog'];
          rawHistory = hh is List ? hh : rawHistory;
          rawWeights = ww is List ? ww : rawWeights;
        }
      } else {
        return const WorkoutHistoryImportResult.fail(
          'Invalid JSON (expected an array or object).',
        );
      }

      if (rawHistory == null) {
        return const WorkoutHistoryImportResult.fail(
          'No "history" array found in JSON.',
        );
      }

      final existing = state.workout;
      final existingKeys = existing.history.map((e) => e.dayKey).toSet();
      final nextHistory = List<WorkoutCompletion>.from(existing.history);

      var addedCompletions = 0;
      var skippedCompletions = 0;

      for (final item in rawHistory) {
        if (item is! Map) {
          skippedCompletions++;
          continue;
        }

        final parsed = WorkoutCompletion.fromJson(
          Map<String, dynamic>.from(item),
        );
        final dt = _dateFromDayKey(parsed.dayKey);
        if (dt == null) {
          skippedCompletions++;
          continue;
        }

        if (existingKeys.contains(parsed.dayKey)) {
          skippedCompletions++;
          continue;
        }

        final sanitized = WorkoutCompletion(
          dayKey: parsed.dayKey,
          completedAtMs: parsed.completedAtMs <= 0
              ? DateTime.now().millisecondsSinceEpoch
              : parsed.completedAtMs,
          difficultyRating: parsed.difficultyRating.clamp(1, 5),
          area: parsed.area,
          caloriesBurned: parsed.caloriesBurned,
          exercises: parsed.exercises,
        );

        nextHistory.add(sanitized);
        existingKeys.add(sanitized.dayKey);
        addedCompletions++;
      }

      nextHistory.sort((a, b) => a.dayKey.compareTo(b.dayKey));

      final existingWeight = List<WorkoutWeightEntry>.from(existing.weightLog);
      final existingWeightKeys = existingWeight.map((e) => e.atMs).toSet();
      var addedWeights = 0;
      var skippedWeights = 0;

      if (rawWeights != null) {
        for (final item in rawWeights) {
          if (item is! Map) {
            skippedWeights++;
            continue;
          }
          final parsed = WorkoutWeightEntry.fromJson(
            Map<String, dynamic>.from(item),
          );
          if (_dateFromDayKey(parsed.dayKey) == null ||
              parsed.weightKg <= 0 ||
              parsed.atMs <= 0) {
            skippedWeights++;
            continue;
          }
          if (existingWeightKeys.contains(parsed.atMs)) {
            skippedWeights++;
            continue;
          }
          existingWeight.add(parsed);
          existingWeightKeys.add(parsed.atMs);
          addedWeights++;
        }
        existingWeight.sort((a, b) => a.atMs.compareTo(b.atMs));
      }

      state = state.copyWith(
        workout: existing.copyWith(
          history: nextHistory,
          weightLog: existingWeight,
        ),
      );

      // Non-blocking persist.
      _saveUserStats();

      return WorkoutHistoryImportResult.ok(
        addedCompletions: addedCompletions,
        skippedCompletions: skippedCompletions,
        addedWeights: addedWeights,
        skippedWeights: skippedWeights,
      );
    } catch (_) {
      return const WorkoutHistoryImportResult.fail(
        'Import failed (invalid JSON).',
      );
    }
  }

  NotificationSettings get _notificationSettings =>
      state.focus.settings.notifications;

  String _pausedReminderTitleForSession(FocusOpenSession session) {
    if (session.questId.startsWith('custom-')) {
      final h = session.heading?.trim();
      return (h != null && h.isNotEmpty) ? h : 'Custom Session';
    }

    final q = state.quests.cast<Quest?>().firstWhere(
      (q) => q != null && q.id == session.questId,
      orElse: () => null,
    );
    return q?.title ?? 'Mission';
  }

  void _syncQuestDueReminder(Quest quest) {
    final notifications = _notificationSettings;

    // Cancel unless all requirements are met.
    if (!notifications.enabled ||
        !notifications.dueDateReminder ||
        quest.completed ||
        quest.dueDateMs == null) {
      _safeUnawaited(() => NotificationService.instance.cancelDueDateReminder(quest.id));
      return;
    }

    final due = DateTime.fromMillisecondsSinceEpoch(quest.dueDateMs!);
    _safeUnawaited(() => NotificationService.instance.scheduleDueDateReminder(
          questId: quest.id,
          title: quest.title,
          dueDate: due,
          hour: notifications.dueDateReminderHour,
        ));
  }

  void _syncPausedReminderForSession(FocusOpenSession session) {
    final notifications = _notificationSettings;

    // Cancel unless all requirements are met.
    if (!notifications.enabled ||
        !notifications.pausedMissionReminder ||
        session.status != 'paused') {
      _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(session.id));
      return;
    }

    _safeUnawaited(() => NotificationService.instance.schedulePausedMissionReminder(
          sessionId: session.id,
          title: _pausedReminderTitleForSession(session),
          after: NotificationService.instance.pausedReminderDelayMinutes(
            notifications.pausedMissionReminderMinutes,
          ),
        ));
  }

  void _syncUserEventReminder(UserEvent event) {
    final notifications = _notificationSettings;

    // Always clean up legacy and multi-slot reminders (best-effort) before re-scheduling.
    _safeUnawaited(() => NotificationService.instance.cancelEventReminder(event.id));
    _safeUnawaited(() => NotificationService.instance.cancelEventReminders(eventId: event.id));

    // Cancel unless all requirements are met.
    if (!notifications.enabled ||
        !notifications.eventReminder ||
        !event.remind) {
      return;
    }

    final now = DateTime.now();
    const horizonDays = 45;
    final horizonEnd = now.add(const Duration(days: horizonDays));

    final occs = event.occurrencesWithin(
      rangeStart: now,
      rangeEnd: horizonEnd,
      limit: 20,
    );
    if (occs.isEmpty) return;

    _safeUnawaited(() => NotificationService.instance.scheduleEventReminders(
          eventId: event.id,
          title: event.title,
          occurrenceStarts: occs,
          allDay: event.allDay,
          hourIfAllDay: notifications.eventReminderHour,
          allDayReminderMinutesSinceMidnight:
              event.allDayReminderMinutesSinceMidnight,
          minutesBefore: event.remindMinutesBefore,
        ));
  }

  void _syncHabitReminder(Habit habit) {
    final notifications = _notificationSettings;

    // Cancel unless all requirements are met.
    if (!notifications.enabled ||
        !notifications.habitReminder ||
        !habit.remind ||
        habit.archived) {
      _safeUnawaited(() => NotificationService.instance.cancelHabitReminder(habit.id));
      return;
    }

    final now = DateTime.now();
    final today = _dayStart(now);
    final todayKey = _dayKey(today);

    final hour = notifications.habitReminderHour.clamp(0, 23);
    final baseDay = habit.isCompletedForDayKey(todayKey)
        ? today.add(const Duration(days: 1))
        : today;
    var when = DateTime(baseDay.year, baseDay.month, baseDay.day, hour);
    if (when.isBefore(now)) {
      when = when.add(const Duration(days: 1));
    }

    _safeUnawaited(() => NotificationService.instance.scheduleHabitReminder(
          habitId: habit.id,
          title: habit.title,
          when: when,
        ));
  }

  void _resyncAllNotifications() {
    for (final q in state.quests) {
      _syncQuestDueReminder(q);
    }
    for (final s in state.focus.openSessions) {
      _syncPausedReminderForSession(s);
    }
    for (final e in state.userEvents) {
      _syncUserEventReminder(e);
    }
    for (final h in state.habits) {
      _syncHabitReminder(h);
    }
  }

  // --- Calendar events ---
  void addUserEvent(UserEvent event) {
    final title = event.title.trim();
    if (title.isEmpty) return;

    final cleaned = event.copyWith(title: title);

    final updated = List<UserEvent>.from(state.userEvents);
    updated.add(cleaned);

    state = state.copyWith(userEvents: updated);
    _saveUserStats();
    _syncUserEventReminder(cleaned);
  }

  void updateUserEvent(UserEvent event) {
    final idx = state.userEvents.indexWhere((e) => e.id == event.id);
    if (idx < 0) return;

    final title = event.title.trim();
    if (title.isEmpty) return;

    final updated = List<UserEvent>.from(state.userEvents);
    updated[idx] = event.copyWith(title: title);
    state = state.copyWith(userEvents: updated);
    _saveUserStats();
    _syncUserEventReminder(updated[idx]);
  }

  void deleteUserEvent(String eventId) {
    final idx = state.userEvents.indexWhere((e) => e.id == eventId);
    if (idx < 0) return;

    final updated = List<UserEvent>.from(state.userEvents)..removeAt(idx);
    state = state.copyWith(userEvents: updated);
    _saveUserStats();
    _safeUnawaited(() => NotificationService.instance.cancelEventReminder(eventId));
    _safeUnawaited(() => NotificationService.instance.cancelEventReminders(eventId: eventId));
  }

  // --- Habits ---
  void addHabit(String title) {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final h = Habit(
      id: _uuid.v4(),
      title: trimmed,
      createdAtMs: now,
      archived: false,
      completions: const [],
    );

    state = state.copyWith(habits: [...state.habits, h]);
    _saveUserStats();

    // Best-effort: auto-tag domain so main analytics can attribute habits to Body/Mind.
    // Never blocks UI and never throws.
      _safeUnawaited(() => _ensureHabitDomainTagged(habitId: h.id));
  }

  /// Bulk-create habits.
  ///
  /// Used by the Habits "Templates" UI to add common habit sets efficiently.
  ///
  /// - Trims and ignores empty titles.
  /// - De-dupes against existing habits by case-insensitive title.
  /// - Optionally applies a shared [tag] to each created habit.
  /// - Persists once.
  void addHabitsBulk(Iterable<String> titles, {String? tag}) {
    String? sanitizeTag(String? raw) {
      if (raw == null) return null;
      final t = raw.trim();
      if (t.isEmpty) return null;
      const maxLen = 28;
      return t.length > maxLen ? t.substring(0, maxLen) : t;
    }

    final cleanedTitles = <String>[];
    for (final t in titles) {
      final s = t.trim();
      if (s.isEmpty) continue;
      cleanedTitles.add(s);
    }
    if (cleanedTitles.isEmpty) return;

    final existingLower = state.habits
        .map((h) => h.title.trim().toLowerCase())
        .toSet();
    final appliedTag = sanitizeTag(tag);
    final tags = appliedTag == null ? const <String>[] : <String>[appliedTag];

    final now = DateTime.now().millisecondsSinceEpoch;
    final created = <Habit>[];
    for (final t in cleanedTitles) {
      final key = t.toLowerCase();
      if (existingLower.contains(key)) continue;
      existingLower.add(key);
      created.add(
        Habit(
          id: _uuid.v4(),
          title: t,
          createdAtMs: now,
          archived: false,
          tags: tags,
          completions: const [],
        ),
      );
    }

    if (created.isEmpty) return;

    state = state.copyWith(habits: [...state.habits, ...created]);
    _saveUserStats();

    // Best-effort tagging for newly created habits.
    for (final h in created) {
      _safeUnawaited(() => _ensureHabitDomainTagged(habitId: h.id));
    }
  }

  void toggleHabitCompletion(String habitId, {DateTime? day}) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final d = _dayStart(day ?? DateTime.now());
    final key = _dayKey(d);

    final habits = List<Habit>.from(state.habits);
    final h = habits[idx];
    if (h.archived) return;

    // Requirement: once marked as done for a date, it cannot be undone.
    if (h.isCompletedForDayKey(key)) return;

    // Ensure habit has a domain tag before it affects analytics.
    _safeUnawaited(() => _ensureHabitDomainTagged(habitId: habitId));

    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = List<HabitCompletion>.from(h.completions);
    updated.add(HabitCompletion(dayKey: key, completedAtMs: now));
    // Keep stable ordering.
    updated.sort((a, b) => a.dayKey.compareTo(b.dayKey));
    habits[idx] = h.copyWith(completions: updated);

    state = state.copyWith(habits: habits);

    if (state.principles.isNotEmpty) {
      final res = DoctrineService.evaluateOnHabitCompletion(
        principles: state.principles,
        habit: habits[idx],
        dayKey: key,
        nowMs: now,
        uuid: _uuid.v4,
      );
      _applyDoctrineEvaluationResult(res, nowMs: now, persist: false);
    }
    _saveUserStats();
    _syncHabitReminder(habits[idx]);
  }

  Future<void> _ensureHabitDomainTagged({required String habitId}) async {
    try {
      final idx = state.habits.indexWhere((h) => h.id == habitId);
      if (idx < 0) return;
      final h = state.habits[idx];
      if (h.archived) return;

      // If already tagged, do nothing.
      final tagsLower = h.tags
          .map((t) => t.trim().toLowerCase())
          .toList(growable: false);
      if (tagsLower.contains('body') || tagsLower.contains('mind')) return;

      final domain = await HabitDomainAiService.classify(
        habitTitle: h.title,
        habitNotes: h.notes,
      );
      if (domain != HabitDomainAiService.domainBody &&
          domain != HabitDomainAiService.domainMind) {
        return;
      }

      // Re-check current state (habit may have changed) and apply tag.
      final idx2 = state.habits.indexWhere((x) => x.id == habitId);
      if (idx2 < 0) return;
      final current = state.habits[idx2];
      final currentLower = current.tags
          .map((t) => t.trim().toLowerCase())
          .toList(growable: false);
      if (currentLower.contains('body') || currentLower.contains('mind')) {
        return;
      }

      setHabitTags(habitId, [...current.tags, domain]);
    } catch (_) {
      // ignore
    }
  }

  /// Undo a habit completion for *today only*, within a short time window.
  ///
  /// This intentionally does **not** change the existing one-way semantics of
  /// [toggleHabitCompletion]. Instead, it provides a separate, explicit escape
  /// hatch (typically surfaced via a SnackBar).
  ///
  /// Returns true if an undo was applied.
  bool undoHabitCompletionToday(
    String habitId, {
    Duration window = const Duration(minutes: 10),
  }) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return false;

    final now = DateTime.now();
    final today = _dayStart(now);
    final todayKey = _dayKey(today);
    final nowMs = now.millisecondsSinceEpoch;
    final windowMs = window.inMilliseconds;

    final habits = List<Habit>.from(state.habits);
    final h = habits[idx];
    if (h.completions.isEmpty) return false;

    // Find a completion for today that is recent enough.
    HabitCompletion? recent;
    for (final c in h.completions) {
      if (c.dayKey != todayKey) continue;
      if ((nowMs - c.completedAtMs) <= windowMs) {
        // If duplicates exist, pick the most recent.
        if (recent == null || c.completedAtMs > recent.completedAtMs) {
          recent = c;
        }
      }
    }
    if (recent == null) return false;

    final nextCompletions = h.completions.where((c) => c != recent).toList();
    habits[idx] = h.copyWith(completions: nextCompletions);

    // Roll back doctrine adherence events for this completion.
    var nextPrinciples = state.principles;
    var nextPrincipleEvents = state.principleEvents;

    if (state.principles.isNotEmpty && state.principleEvents.isNotEmpty) {
      final ctx = 'Completed "${h.title}" for $todayKey.';

      bool matchesPrinciple(Principle p) {
        if (!p.active) return false;
        if (p.rule.kind != DoctrineService.ruleRequireHabitDaily) return false;
        final habitIdRule = p.rule.params['habitId']?.toString();
        final habitTitleRule = p.rule.params['habitTitle']?.toString();
        final byId =
            habitIdRule != null &&
            habitIdRule.isNotEmpty &&
            habitIdRule == h.id;
        final byTitle =
            habitTitleRule != null &&
            habitTitleRule.isNotEmpty &&
            habitTitleRule.toLowerCase() == h.title.toLowerCase();
        return byId || byTitle;
      }

      final affected = state.principles
          .where(matchesPrinciple)
          .map((p) => p.id)
          .toSet();
      if (affected.isNotEmpty) {
        final before = state.principleEvents;
        nextPrincipleEvents = before.where((e) {
          if (!affected.contains(e.principleId)) return true;
          if (e.type != 'adherence') return true;
          if (e.context != ctx) return true;

          // Defensive: only remove the adherence event if it is close to when the
          // completion happened.
          if ((nowMs - e.atMs).abs() > (windowMs * 2)) return true;
          return false;
        }).toList();

        int? lastAtMsForPrinciple(String principleId) {
          int? maxAt;
          for (final e in nextPrincipleEvents) {
            if (e.principleId != principleId) continue;
            if (e.atMs <= 0) continue;
            if (maxAt == null || e.atMs > maxAt) maxAt = e.atMs;
          }
          return maxAt;
        }

        nextPrinciples = state.principles.map((p) {
          if (!affected.contains(p.id)) return p;
          final last = lastAtMsForPrinciple(p.id);
          return p.copyWith(lastTriggeredAtMs: last);
        }).toList();
      }
    }

    state = state.copyWith(
      habits: habits,
      principles: nextPrinciples,
      principleEvents: nextPrincipleEvents,
    );
    _saveUserStats();
    _syncHabitReminder(habits[idx]);
    return true;
  }

  void archiveHabit(String habitId, {required bool archived}) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final habits = List<Habit>.from(state.habits);
    habits[idx] = habits[idx].copyWith(archived: archived);
    state = state.copyWith(habits: habits);
    _saveUserStats();
    _syncHabitReminder(habits[idx]);
  }

  void deleteHabit(String habitId) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final habits = List<Habit>.from(state.habits)..removeAt(idx);
    state = state.copyWith(habits: habits);
    _saveUserStats();
    _safeUnawaited(() => NotificationService.instance.cancelHabitReminder(habitId));
  }

  void setHabitReminder(String habitId, {required bool remind}) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final habits = List<Habit>.from(state.habits);
    final prev = habits[idx];
    if (prev.remind == remind) return;

    habits[idx] = prev.copyWith(remind: remind);
    state = state.copyWith(habits: habits);
    _saveUserStats();
    _syncHabitReminder(habits[idx]);
  }

  void setHabitTags(String habitId, List<String> tags) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    const maxTags = 12;
    const maxLen = 28;

    final cleaned = <String>[];
    final seenLower = <String>{};
    for (final t in tags) {
      final s = t.trim();
      if (s.isEmpty) continue;
      final clipped = s.length > maxLen ? s.substring(0, maxLen) : s;
      final key = clipped.toLowerCase();
      if (seenLower.contains(key)) continue;
      seenLower.add(key);
      cleaned.add(clipped);
      if (cleaned.length >= maxTags) break;
    }

    final habits = List<Habit>.from(state.habits);
    habits[idx] = habits[idx].copyWith(tags: cleaned);
    state = state.copyWith(habits: habits);
    _saveUserStats();
  }

  void addHabitTag(String habitId, String tag) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    setHabitTags(habitId, [...state.habits[idx].tags, tag]);
  }

  void removeHabitTag(String habitId, String tag) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final next = List<String>.from(state.habits[idx].tags);
    next.removeWhere((t) => t.toLowerCase() == tag.trim().toLowerCase());
    setHabitTags(habitId, next);
  }

  void setHabitNotes(String habitId, String? notes) {
    final idx = state.habits.indexWhere((h) => h.id == habitId);
    if (idx < 0) return;

    final cleaned = notes?.trim();
    final normalized = (cleaned == null || cleaned.isEmpty) ? null : cleaned;

    final habits = List<Habit>.from(state.habits);
    final prev = habits[idx];
    if (prev.notes == normalized) return;

    habits[idx] = prev.copyWith(notes: normalized);
    state = state.copyWith(habits: habits);
    _saveUserStats();
  }

  // --- Habit intents (build/break writing) ---
  void addHabitIntent({required String kind, required String text}) {
    final k = kind.trim().toLowerCase();
    final t = text.trim();
    if (t.isEmpty) return;
    if (k != 'build' && k != 'break') return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final intent = HabitIntent(
      id: _uuid.v4(),
      text: t,
      kind: k,
      createdAtMs: now,
      archived: false,
    );

    // Bound list size defensively.
    const maxIntents = 200;
    final next = [...state.habitIntents, intent];
    final bounded = next.length > maxIntents
        ? next.sublist(next.length - maxIntents)
        : next;
    state = state.copyWith(habitIntents: bounded);
    _saveUserStats();
  }

  void archiveHabitIntent(String intentId, {required bool archived}) {
    final idx = state.habitIntents.indexWhere((i) => i.id == intentId);
    if (idx < 0) return;
    final intents = List<HabitIntent>.from(state.habitIntents);
    intents[idx] = intents[idx].copyWith(archived: archived);
    state = state.copyWith(habitIntents: intents);
    _saveUserStats();
  }

  void deleteHabitIntent(String intentId) {
    final idx = state.habitIntents.indexWhere((i) => i.id == intentId);
    if (idx < 0) return;
    final intents = List<HabitIntent>.from(state.habitIntents)..removeAt(idx);
    state = state.copyWith(habitIntents: intents);
    _saveUserStats();
  }

  void convertHabitIntentToHabit(String intentId) {
    final idx = state.habitIntents.indexWhere((i) => i.id == intentId);
    if (idx < 0) return;
    final intent = state.habitIntents[idx];
    if (intent.kind != 'build') return;

    addHabit(intent.text);
    // Archive instead of deleting (keeps history of what you wanted).
    archiveHabitIntent(intentId, archived: true);
  }

  void convertHabitIntentToPrinciple(String intentId, {int strictness = 3}) {
    final idx = state.habitIntents.indexWhere((i) => i.id == intentId);
    if (idx < 0) return;
    final intent = state.habitIntents[idx];
    if (intent.kind != 'break') return;

    // Phrase it as a "don't" statement so the interpreter has a chance to match.
    addPrinciple(title: "Don't ${intent.text}", strictness: strictness);
    archiveHabitIntent(intentId, archived: true);
  }

  // --- Doctrine (Principles) ---
  void addPrinciple({
    required String title,
    String? notes,
    int strictness = 3,
  }) {
    final t = title.trim();
    if (t.isEmpty) return;
    final s = strictness.clamp(1, 5);

    final now = DateTime.now().millisecondsSinceEpoch;
    final interpretation = DoctrineService.interpretPrinciple(
      text: t,
      habits: state.habits,
    );

    final p = Principle(
      id: _uuid.v4(),
      title: t,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      strictness: s,
      active: true,
      createdAtMs: now,
      rule: interpretation.rule,
      lastTriggeredAtMs: null,
      lastNotifiedAtMs: null,
    );

    state = state.copyWith(principles: [...state.principles, p]);

    final entry = AiInboxMessage(
      id: _uuid.v4(),
      text: 'Doctrine added: ${p.title}\n\n${interpretation.summary}',
      createdAtMs: now,
      read: false,
    );
    state = state.copyWith(
      pendingAiMessage: entry.text,
      pendingAiMessageAtMs: now,
      aiInbox: [entry, ...state.aiInbox].take(200).toList(),
    );

    _saveUserStats();
  }

  void setPrincipleActive(String principleId, {required bool active}) {
    final idx = state.principles.indexWhere((p) => p.id == principleId);
    if (idx < 0) return;
    final next = List<Principle>.from(state.principles);
    next[idx] = next[idx].copyWith(active: active);
    state = state.copyWith(principles: next);
    _saveUserStats();
  }

  void deletePrinciple(String principleId) {
    final idx = state.principles.indexWhere((p) => p.id == principleId);
    if (idx < 0) return;
    final principles = List<Principle>.from(state.principles)..removeAt(idx);
    final events = state.principleEvents
        .where((e) => e.principleId != principleId)
        .toList();
    state = state.copyWith(principles: principles, principleEvents: events);
    _saveUserStats();
  }

  // --- Workout ---
  void updateWorkoutProfile({
    double? heightCm,
    double? weightKg,
    double? goalHeightCm,
    double? goalWeightKg,
    WorkoutDisability? disability,
    List<int>? workoutDays,
    List<int>? restDays,
    bool scheduleCoachMessage = true,
  }) {
    final p = state.workout.profile;

    List<int> sanitizeWeekdays(List<int> input) {
      return input.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
    }

    ({List<int> workoutDays, List<int> restDays}) normalizeSchedule({
      required List<int> baseWorkoutDays,
      required List<int> baseRestDays,
    }) {
      // Mirrors the safety + compatibility rules in WorkoutProfile.fromJson.
      var w = sanitizeWeekdays(baseWorkoutDays);
      var r = sanitizeWeekdays(baseRestDays);

      if (w.isEmpty && r.isEmpty) {
        w = const [1, 2, 3, 4, 5, 6];
        r = const [7];
      } else if (w.isEmpty && r.isNotEmpty) {
        final restSet = r.toSet();
        w = [
          for (var i = 1; i <= 7; i++)
            if (!restSet.contains(i)) i,
        ];
      } else if (w.isNotEmpty && r.isEmpty) {
        final wSet = w.toSet();
        r = [
          for (var i = 1; i <= 7; i++)
            if (!wSet.contains(i)) i,
        ];
        if (r.isEmpty) r = const [7];
      }

      // Ensure no overlap (rest wins).
      final restSet = r.toSet();
      w = w.where((d) => !restSet.contains(d)).toSet().toList()..sort();
      r = restSet.toList()..sort();

      // Safety: never allow an empty workout schedule.
      if (w.isEmpty) {
        w = const [1, 3, 5];
        r = [2, 4, 6, 7];
      }

      // Safety: keep at least one rest day.
      if (r.isEmpty) {
        r = const [7];
        w = w.where((d) => d != 7).toSet().toList()..sort();
        if (w.isEmpty) {
          w = const [1, 3, 5];
          r = [2, 4, 6, 7];
        }
      }

      return (workoutDays: w, restDays: r);
    }

    String daysLabel(List<int> days) {
      const names = {
        1: 'Mon',
        2: 'Tue',
        3: 'Wed',
        4: 'Thu',
        5: 'Fri',
        6: 'Sat',
        7: 'Sun',
      };
      final shown = days
          .where((d) => names.containsKey(d))
          .map((d) => names[d]!)
          .toList();
      return shown.isEmpty ? '--' : shown.join(', ');
    }

    final prevWorkoutDays = p.workoutDays;
    final prevRestDays = p.restDays;

    // If schedule is being edited, normalize it so it stays valid.
    final scheduleMaybeChanged = workoutDays != null || restDays != null;
    final baseW = workoutDays ?? p.workoutDays;
    final baseR = restDays ?? p.restDays;
    final normalized = scheduleMaybeChanged
        ? normalizeSchedule(baseWorkoutDays: baseW, baseRestDays: baseR)
        : (workoutDays: p.workoutDays, restDays: p.restDays);

    final nextProfile = p.copyWith(
      heightCm: heightCm,
      weightKg: weightKg,
      goalHeightCm: goalHeightCm,
      goalWeightKg: goalWeightKg,
      disability: disability,
      workoutDays: scheduleMaybeChanged ? normalized.workoutDays : workoutDays,
      restDays: scheduleMaybeChanged ? normalized.restDays : restDays,
    );

    state = state.copyWith(
      workout: state.workout.copyWith(profile: nextProfile),
    );

    // “AI coach” feedback via inbox when schedule changes.
    if (scheduleMaybeChanged && scheduleCoachMessage) {
      final wChanged =
          prevWorkoutDays
              .toSet()
              .difference(nextProfile.workoutDays.toSet())
              .isNotEmpty ||
          nextProfile.workoutDays
              .toSet()
              .difference(prevWorkoutDays.toSet())
              .isNotEmpty;
      final rChanged =
          prevRestDays
              .toSet()
              .difference(nextProfile.restDays.toSet())
              .isNotEmpty ||
          nextProfile.restDays
              .toSet()
              .difference(prevRestDays.toSet())
              .isNotEmpty;

      if (wChanged || rChanged) {
        final now = DateTime.now().millisecondsSinceEpoch;
        final entry = AiInboxMessage(
          id: _uuid.v4(),
          text:
              'Workout schedule updated.\n\nTraining days: ${daysLabel(nextProfile.workoutDays)}\nRest days: ${daysLabel(nextProfile.restDays)}\n\nTip: protect rest days—your next training day will feel stronger.',
          createdAtMs: now,
          read: false,
        );

        state = state.copyWith(
          pendingAiMessage: entry.text,
          pendingAiMessageAtMs: now,
          aiInbox: [entry, ...state.aiInbox].take(200).toList(),
        );
      }
    }
    _saveUserStats();
  }

  /// Quick-toggle a weekday between workout and rest.
  ///
  /// This is intended for lightweight UI toggles (e.g. a weekly schedule row),
  /// so it defaults to *not* spamming the AI inbox with a coach message.
  void toggleWorkoutScheduleDay(
    int weekday, {
    bool scheduleCoachMessage = false,
  }) {
    if (weekday < 1 || weekday > 7) return;

    final p = state.workout.profile;
    final w = p.workoutDays.toSet();
    final r = p.restDays.toSet();

    final isRest = r.contains(weekday);
    if (isRest) {
      // Make it a workout day.
      r.remove(weekday);
      w.add(weekday);
    } else {
      // Make it a rest day.
      w.remove(weekday);
      r.add(weekday);
    }

    // Rest wins if overlap.
    w.removeAll(r);

    // Keep at least 1 rest day: if user removed the last rest day, move rest
    // to a different day (prefer weekend), not the day they just toggled.
    if (r.isEmpty) {
      const fallback = [7, 6, 5, 4, 3, 2, 1];
      final picked = fallback.firstWhere((d) => d != weekday, orElse: () => 7);
      r.add(picked);
      w.remove(picked);
    }

    // Keep at least 1 workout day.
    if (w.isEmpty) {
      const fallback = [1, 3, 5, 2, 4, 6, 7];
      final picked = fallback.firstWhere(
        (d) => !r.contains(d),
        orElse: () => 1,
      );
      w.add(picked);
      r.remove(picked);
    }

    updateWorkoutProfile(
      workoutDays: w.toList()..sort(),
      restDays: r.toList()..sort(),
      scheduleCoachMessage: scheduleCoachMessage,
    );
  }

  void logWorkoutWeight(double weightKg, {DateTime? day}) {
    final w = weightKg;
    if (w <= 0) return;

    final d = _dayStart(day ?? DateTime.now());
    final key = _dayKey(d);
    final now = DateTime.now().millisecondsSinceEpoch;

    final entry = WorkoutWeightEntry(dayKey: key, weightKg: w, atMs: now);

    final existing = List<WorkoutWeightEntry>.from(state.workout.weightLog)
      ..add(entry);
    existing.sort((a, b) => a.atMs.compareTo(b.atMs));

    final nextProfile = state.workout.profile.copyWith(weightKg: w);
    state = state.copyWith(
      workout: state.workout.copyWith(
        profile: nextProfile,
        weightLog: existing,
      ),
    );
    _saveUserStats();
  }

  bool hasCompletedWorkoutForDay({DateTime? day}) {
    final d = _dayStart(day ?? DateTime.now());
    final key = _dayKey(d);
    return state.workout.history.any((h) => h.dayKey == key);
  }

  void setWorkoutExerciseSubstitution(
    String baseExerciseName, {
    required String? substituteExerciseName,
  }) {
    final base = baseExerciseName.trim();
    if (base.isEmpty) return;

    final sub = substituteExerciseName?.trim();

    final next = Map<String, String>.from(state.workout.exerciseSubstitutions);
    if (sub == null || sub.isEmpty || sub == base) {
      next.remove(base);
    } else {
      next[base] = sub;
    }

    state = state.copyWith(
      workout: state.workout.copyWith(exerciseSubstitutions: next),
    );
    _saveUserStats();
  }

  void recordWorkoutCompletion({required int difficultyRating, DateTime? day}) {
    final d = _dayStart(day ?? DateTime.now());
    final key = _dayKey(d);
    if (state.workout.history.any((h) => h.dayKey == key)) return;

    final diff = difficultyRating.clamp(1, 5);
    final workout = state.workout;
    final basePlan = WorkoutPlanService.generateTodayPlan(
      today: d,
      workout: workout,
    );
    final plan = WorkoutPlanService.applyExerciseSubstitutions(
      plan: basePlan,
      substitutions: workout.exerciseSubstitutions,
    );

    final latestWeight = workout.weightLog.isEmpty
        ? null
        : (workout.weightLog.toList()..sort((a, b) => b.atMs.compareTo(a.atMs)))
              .first;
    final weightKg = workout.profile.weightKg ?? latestWeight?.weightKg ?? 70.0;

    final allExercises = [...plan.warmup, ...plan.exercises];
    final calories = WorkoutPlanService.estimateCalories(
      weightKg: weightKg,
      allExercises: allExercises,
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final completion = WorkoutCompletion(
      dayKey: key,
      completedAtMs: now,
      difficultyRating: diff,
      area: plan.area,
      caloriesBurned: calories,
      exercises: allExercises,
    );

    final nextHistory = List<WorkoutCompletion>.from(workout.history)
      ..add(completion);
    nextHistory.sort((a, b) => a.dayKey.compareTo(b.dayKey));

    final nextIntensity = Map<String, int>.from(workout.intensityByArea);
    final curIntensity = workout.intensityForArea(plan.area);

    // --- Progressive overload & recovery (deload) ---
    // Heuristics:
    // - If you are training frequently AND reporting high difficulty, schedule
    //   a short deload (reduced effective intensity for the next 2 sessions).
    // - If you are consistent and things feel easy, add a small bonus bump.
    final recentDesc = nextHistory.toList()
      ..sort((a, b) => b.completedAtMs.compareTo(a.completedAtMs));
    final recent14 = recentDesc.take(14).toList(growable: false);
    final avgDifficulty14 = recent14.isEmpty
        ? 0.0
        : (recent14.fold<int>(0, (s, e) => s + e.difficultyRating) /
              recent14.length);
    final uniqueDays14 = recent14.map((e) => e.dayKey).toSet().length;
    final freq14 = uniqueDays14 / 14.0;

    final nowDayKey = key;
    final start7Key = _dayKey(_dayStart(d.subtract(const Duration(days: 6))));
    final uniqueDays7 = recent14
        .where((e) => e.dayKey >= start7Key && e.dayKey <= nowDayKey)
        .map((e) => e.dayKey)
        .toSet()
        .length;

    var deloadRemaining = workout.deloadRemainingSessions;
    if (deloadRemaining > 0) {
      deloadRemaining = max(0, deloadRemaining - 1);
    }

    // Trigger deload only when we have enough data (avoid first-week surprises).
    if (deloadRemaining == 0 &&
        recent14.length >= 6 &&
        avgDifficulty14 >= 4.0 &&
        freq14 >= 0.5) {
      deloadRemaining = 2;
    }

    var bonus = 0;
    if (deloadRemaining == 0 &&
        recent14.length >= 4 &&
        uniqueDays7 >= 3 &&
        avgDifficulty14 > 0 &&
        avgDifficulty14 <= 2.4 &&
        diff <= 2) {
      bonus = 1;
    }

    final adapted = WorkoutPlanService.nextIntensity(
      current: curIntensity,
      difficultyRating: diff,
    );
    if (plan.area != 'rest') {
      nextIntensity[plan.area] = (adapted + bonus).clamp(1, 5);
    }

    state = state.copyWith(
      workout: workout.copyWith(
        history: nextHistory,
        intensityByArea: nextIntensity,
        deloadRemainingSessions: deloadRemaining,
      ),
    );

    // Workout difficulty increases fatigue.
    final gain = FatigueService.fatigueGainForWorkoutDifficulty(diff);
    if (gain > 0) {
      state = state.copyWith(
        fatigue: FatigueService.clamp(
          state.fatigue + gain,
          maxFatigue: state.maxFatigue,
        ),
      );
    }

    // Deterministic unlocks (jobs/titles), including workout streak milestones.
    // Run before the workout completion summary so the workout summary remains
    // the most recent pending AI message.
    _evaluateAchievementUnlocks(nowMs: now);

    // “AI coach” completion summary.
    final summaryNow = DateTime.now().millisecondsSinceEpoch;
    final areaLabel = plan.area == 'rest' ? 'Rest day' : plan.area;
    final intensityText = plan.area == 'rest'
        ? 'Recovery day — no intensity change.'
        : 'Next ${plan.area} intensity: ${(nextIntensity[plan.area] ?? workout.intensityForArea(plan.area)).clamp(1, 5)}/5';
    final entry = AiInboxMessage(
      id: _uuid.v4(),
      text:
          'Workout complete!\n\n$areaLabel • ${calories.toStringAsFixed(0)} kcal (est.) • difficulty $diff/5\n$intensityText\n\nTip: if difficulty was 4–5, keep tomorrow lighter or stretch extra.',
      createdAtMs: summaryNow,
      read: false,
    );
    state = state.copyWith(
      pendingAiMessage: entry.text,
      pendingAiMessageAtMs: summaryNow,
      aiInbox: [entry, ...state.aiInbox].take(200).toList(),
    );

    if (state.principles.isNotEmpty) {
      final res = DoctrineService.evaluateOnWorkoutCompletion(
        principles: state.principles,
        completion: completion,
        nowMs: summaryNow,
        uuid: _uuid.v4,
      );
      _applyDoctrineEvaluationResult(res, nowMs: summaryNow, persist: false);
    }

    _saveUserStats();
  }

  Future<void> resetAllData() async {
    final preservedName = state.name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('soloLevelUpUserStats');
    await prefs.remove('lastRecoveryTime');

    // Reset progression but keep identity.
    state = UserStats.initial().copyWith(name: preservedName);
    _saveUserStats();
  }

  void _checkOfflineRecovery(SharedPreferences prefs) {
    if (!mounted) return;
    // Basic offline recovery logic matching the web app
    final lastRecoveryTimeStr = prefs.getString('lastRecoveryTime');
    if (lastRecoveryTimeStr != null) {
      final lastTime = int.parse(lastRecoveryTimeStr);
      final now = DateTime.now().millisecondsSinceEpoch;
      final recoveryInterval = 5 * 60 * 1000; // 5 minutes
      final diff = now - lastTime;
      final periods = diff ~/ recoveryInterval;

      if (periods > 0) {
        final hpRecovery = (state.maxHp * 0.1 * periods).floor();
        final mpMult = FatigueService.mpRecoveryMultiplier(
          state.fatigue,
          maxFatigue: state.maxFatigue,
        );
        final mpRecovery = (state.maxMp * 0.1 * periods * mpMult).floor();

        var nextFatigue = state.fatigue;
        if (!_hasRunningFocusSession(state)) {
          nextFatigue = FatigueService.applyOfflineIdleRecovery(
            fatigue: nextFatigue,
            periods: periods,
            maxFatigue: state.maxFatigue,
          );
        }

        state = state.copyWith(
          hp: min(state.maxHp, state.hp + hpRecovery),
          mp: min(state.maxMp, state.mp + mpRecovery),
          fatigue: nextFatigue,
        );
        prefs.setString(
          'lastRecoveryTime',
          (lastTime + periods * recoveryInterval).toString(),
        );

        _didOfflineRecoveryThisRun = true;
      }
    }
    // HP/MP recovery is derived over time; persist locally but don't create Drive conflicts.
    _saveUserStats(markDirtyForSync: false);
  }

  void _startRecoveryTimer() {
    if (!mounted) return;
    if (_isTestEnv) return;
    _recoveryTimer?.cancel();
    _recoveryTimer = Timer.periodic(const Duration(minutes: 5), (timer) async {
      if (!mounted) {
        timer.cancel();
        return;
      }
      // Apply periodic recovery/penalties.
      _applyOverduePenalties();

      // Safety net: re-check unlocks periodically.
      _evaluateAchievementUnlocks();

      final hpRecovery = (state.maxHp * 0.1).floor();
      final mpRecoveryRaw = (state.maxMp * 0.1).floor();
      final mpMult = FatigueService.mpRecoveryMultiplier(
        state.fatigue,
        maxFatigue: state.maxFatigue,
      );
      final mpRecovery = max(0, (mpRecoveryRaw * mpMult).round());

      final hasRunning = _hasRunningFocusSession(state);
      final fatigueRecovery = hasRunning
          ? 0
          : FatigueService.fatigueRecoveryPerIdleTick(
              state.fatigue,
              maxFatigue: state.maxFatigue,
            );

      final nextHp = (state.hp < state.maxHp)
          ? min(state.maxHp, state.hp + hpRecovery)
          : state.hp;
      final nextMp = (state.mp < state.maxMp)
          ? min(state.maxMp, state.mp + mpRecovery)
          : state.mp;
      final nextFatigue = (fatigueRecovery > 0)
          ? FatigueService.clamp(
              state.fatigue - fatigueRecovery,
              maxFatigue: state.maxFatigue,
            )
          : state.fatigue;

      final changed =
          nextHp != state.hp ||
          nextMp != state.mp ||
          nextFatigue != state.fatigue;
      if (changed) {
        state = state.copyWith(hp: nextHp, mp: nextMp, fatigue: nextFatigue);
        final prefs = await SharedPreferences.getInstance();
        prefs.setString(
          'lastRecoveryTime',
          DateTime.now().millisecondsSinceEpoch.toString(),
        );
        // Derived background recovery: persist locally but don't mark sync-dirty.
        _saveUserStats(markDirtyForSync: false);
      }
    });
  }

  void clearPendingAiMessage() {
    if (state.pendingAiMessage == null && state.pendingAiMessageAtMs == null) {
      return;
    }
    state = state.copyWith(pendingAiMessage: null, pendingAiMessageAtMs: null);
    _saveUserStats();
  }

  /// Adds a message to the AI inbox.
  ///
  /// This is intentionally "dumb": it does not call any AI provider.
  /// It's just a safe, bounded write to the inbox + persistence.
  void pushAiInboxMessage(
    String text, {
    int? nowMs,
    bool read = false,
    bool setPending = false,
    bool persist = true,
  }) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;

    final entry = AiInboxMessage(
      id: _uuid.v4(),
      text: trimmed,
      createdAtMs: now,
      read: read,
    );

    var next = state.copyWith(
      aiInbox: [entry, ...state.aiInbox].take(200).toList(growable: false),
    );

    if (setPending) {
      next = next.copyWith(
        pendingAiMessage: entry.text,
        pendingAiMessageAtMs: now,
      );
    }

    state = next;
    if (persist) {
      _saveUserStats();
    }
  }

  void markAiInboxMessageRead(String id) {
    final idx = state.aiInbox.indexWhere((m) => m.id == id);
    if (idx < 0) return;
    final msg = state.aiInbox[idx];
    if (msg.read) return;
    final updated = List<AiInboxMessage>.from(state.aiInbox);
    updated[idx] = msg.copyWith(read: true);
    state = state.copyWith(aiInbox: updated);
    _saveUserStats();
  }

  void markAllAiInboxRead() {
    if (state.aiInbox.isEmpty) return;
    final hasUnread = state.aiInbox.any((m) => !m.read);
    if (!hasUnread) return;
    state = state.copyWith(
      aiInbox: state.aiInbox
          .map((m) => m.read ? m : m.copyWith(read: true))
          .toList(),
    );
    _saveUserStats();
  }

  void clearAiInbox() {
    if (state.aiInbox.isEmpty) return;
    state = state.copyWith(aiInbox: const []);
    _saveUserStats();
  }

  // ---------------------------------------------------------------------------
  // Finance
  // ---------------------------------------------------------------------------

  static String _normalizeCurrency(String currency, {String fallback = 'USD'}) {
    final c = currency.trim().toUpperCase();
    return c.isEmpty ? fallback : c;
  }

  FinanceAccount? _findFinanceAccount(String accountId) {
    for (final a in state.finance.accounts) {
      if (a.id == accountId) return a;
    }
    return null;
  }

  void setFinanceBaseCurrency(String currencyCode) {
    final c = _normalizeCurrency(
      currencyCode,
      fallback: state.finance.baseCurrency,
    );
    if (c == state.finance.baseCurrency) return;
    state = state.copyWith(finance: state.finance.copyWith(baseCurrency: c));
    _saveUserStats();
  }

  void setFinanceFxRates(List<FinanceFxRate> rates) {
    state = state.copyWith(
      finance: state.finance.copyWith(
        fxRates: List<FinanceFxRate>.unmodifiable(rates),
      ),
    );
    _saveUserStats();
  }

  String addFinanceAccount({
    required String name,
    required FinanceAccountType type,
    required String currency,
    int openingBalanceMinor = 0,
    String? institution,
    String? notes,
    int? openedAtMs,
  }) {
    final trimmedName = name.trim();
    if (trimmedName.isEmpty) return '';

    final now = openedAtMs ?? DateTime.now().millisecondsSinceEpoch;
    final c = _normalizeCurrency(currency);
    final id = _uuid.v4();

    final account = FinanceAccount(
      id: id,
      name: trimmedName,
      type: type,
      currency: c,
      // Keep legacy field coherent for older app versions.
      balanceMinor: openingBalanceMinor,
      openingBalanceMinor: openingBalanceMinor,
      openedAtMs: now,
      institution: institution?.trim().isEmpty == true
          ? null
          : institution?.trim(),
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      archivedAtMs: null,
    );

    state = state.copyWith(
      finance: state.finance.copyWith(
        accounts: [...state.finance.accounts, account],
      ),
    );
    _saveUserStats();
    return id;
  }

  void updateFinanceAccount(FinanceAccount updated) {
    final idx = state.finance.accounts.indexWhere((a) => a.id == updated.id);
    if (idx < 0) return;

    final accounts = List<FinanceAccount>.from(state.finance.accounts);
    accounts[idx] = updated;
    state = state.copyWith(finance: state.finance.copyWith(accounts: accounts));
    _saveUserStats();
  }

  void archiveFinanceAccount(
    String accountId, {
    required bool archived,
    int? nowMs,
  }) {
    final idx = state.finance.accounts.indexWhere((a) => a.id == accountId);
    if (idx < 0) return;
    final a = state.finance.accounts[idx];
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final next = a.copyWith(archivedAtMs: archived ? now : null);

    final accounts = List<FinanceAccount>.from(state.finance.accounts);
    accounts[idx] = next;
    state = state.copyWith(finance: state.finance.copyWith(accounts: accounts));
    _saveUserStats();
  }

  String addFinanceIncome({
    required String accountId,
    required int amountMinor,
    String? currency,
    int? atMs,
    String? categoryId,
    String? note,
  }) {
    final acc = _findFinanceAccount(accountId);
    if (acc == null) return '';

    final amt = amountMinor.abs();
    if (amt == 0) return '';
    final c = _normalizeCurrency(currency ?? acc.currency);
    final at = atMs ?? DateTime.now().millisecondsSinceEpoch;
    final id = _uuid.v4();

    final txn = FinanceTransaction(
      id: id,
      kind: FinanceTransactionKind.income,
      amountMinor: amt,
      currency: c,
      atMs: at,
      groupId: null,
      accountId: accountId,
      fromAccountId: null,
      toAccountId: null,
      categoryId: categoryId,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );

    state = state.copyWith(
      finance: state.finance.copyWith(
        transactions: [txn, ...state.finance.transactions],
      ),
    );
    _saveUserStats();
    return id;
  }

  String addFinanceExpense({
    required String accountId,
    required int amountMinor,
    String? currency,
    int? atMs,
    String? categoryId,
    String? note,
  }) {
    final acc = _findFinanceAccount(accountId);
    if (acc == null) return '';

    final amt = amountMinor.abs();
    if (amt == 0) return '';
    final c = _normalizeCurrency(currency ?? acc.currency);
    final at = atMs ?? DateTime.now().millisecondsSinceEpoch;
    final id = _uuid.v4();

    final txn = FinanceTransaction(
      id: id,
      kind: FinanceTransactionKind.expense,
      amountMinor: amt,
      currency: c,
      atMs: at,
      groupId: null,
      accountId: accountId,
      fromAccountId: null,
      toAccountId: null,
      categoryId: categoryId,
      note: note?.trim().isEmpty == true ? null : note?.trim(),
    );

    state = state.copyWith(
      finance: state.finance.copyWith(
        transactions: [txn, ...state.finance.transactions],
      ),
    );
    _saveUserStats();
    return id;
  }

  /// Adds a transfer as two linked transactions: expense leg on [fromAccountId]
  /// and income leg on [toAccountId], both sharing the same [groupId].
  String addFinanceTransfer({
    required String fromAccountId,
    required String toAccountId,
    required int fromAmountMinor,
    required String fromCurrency,
    required int toAmountMinor,
    required String toCurrency,
    int? atMs,
    String? note,
  }) {
    final fromAcc = _findFinanceAccount(fromAccountId);
    final toAcc = _findFinanceAccount(toAccountId);
    if (fromAcc == null || toAcc == null) return '';

    final fromAmt = fromAmountMinor.abs();
    final toAmt = toAmountMinor.abs();
    if (fromAmt == 0 || toAmt == 0) return '';

    final at = atMs ?? DateTime.now().millisecondsSinceEpoch;
    final groupId = _uuid.v4();
    final trimmedNote = note?.trim().isEmpty == true ? null : note?.trim();

    final fromLeg = FinanceTransaction(
      id: _uuid.v4(),
      kind: FinanceTransactionKind.expense,
      amountMinor: fromAmt,
      currency: _normalizeCurrency(fromCurrency, fallback: fromAcc.currency),
      atMs: at,
      groupId: groupId,
      accountId: fromAccountId,
      fromAccountId: null,
      toAccountId: null,
      categoryId: null,
      note: trimmedNote,
    );

    final toLeg = FinanceTransaction(
      id: _uuid.v4(),
      kind: FinanceTransactionKind.income,
      amountMinor: toAmt,
      currency: _normalizeCurrency(toCurrency, fallback: toAcc.currency),
      atMs: at,
      groupId: groupId,
      accountId: toAccountId,
      fromAccountId: null,
      toAccountId: null,
      categoryId: null,
      note: trimmedNote,
    );

    state = state.copyWith(
      finance: state.finance.copyWith(
        transactions: [toLeg, fromLeg, ...state.finance.transactions],
      ),
    );
    _saveUserStats();
    return groupId;
  }

  void deleteFinanceTransaction(String transactionId) {
    final idx = state.finance.transactions.indexWhere(
      (t) => t.id == transactionId,
    );
    if (idx < 0) return;
    final target = state.finance.transactions[idx];

    final group = target.groupId;
    final next = group == null
        ? state.finance.transactions
              .where((t) => t.id != transactionId)
              .toList(growable: false)
        : state.finance.transactions
              .where((t) => t.groupId != group)
              .toList(growable: false);

    state = state.copyWith(finance: state.finance.copyWith(transactions: next));
    _saveUserStats();
  }

  void addExp(int amount) {
    int currentExp = state.exp + amount;
    if (currentExp < 0) currentExp = 0;
    UserStats newState = state.copyWith(exp: currentExp);

    while (newState.exp >= newState.expToNextLevel) {
      newState = _levelUp(newState);
    }
    state = newState;
    _saveUserStats();
  }

  int _baseXpPerMinute(String difficulty) {
    switch (difficulty.toUpperCase()) {
      case 'S':
        return 12;
      case 'A':
        return 10;
      case 'B':
        return 8;
      case 'C':
        return 6;
      case 'D':
        return 4;
      default:
        return 5;
    }
  }

  Map<String, int?> _calculateMissionXpBreakdown({
    required int actualMinutes,
    required Quest quest,
  }) {
    final safeMinutes = actualMinutes <= 0 ? 1 : actualMinutes;
    final base = _baseXpPerMinute(quest.difficulty) * safeMinutes;
    final int? expected =
        (quest.expectedMinutes != null && quest.expectedMinutes! > 0)
        ? quest.expectedMinutes
        : null;
    final int? delta = expected == null ? null : (expected - safeMinutes);

    int bonus = 0;
    int penalty = 0;

    if (delta != null) {
      if (delta > 0) {
        bonus = (base * 0.1).floor();
      } else if (delta < 0) {
        penalty = (base * 0.1).floor();
      }
    }

    final total = (base + bonus - penalty).clamp(0, 1 << 30).toInt();
    return {
      'base': base,
      'bonus': bonus,
      'penalty': penalty,
      'total': total,
      'expected': expected,
      'delta': delta,
    };
  }

  void _migrateLegacySkillMissionsToQuests() {
    // Older versions stored missions inside SkillGoal.missions.
    // New behavior: Skills reference the same Quest objects as the Missions page.
    // This migration converts legacy skill missions into quests linked via quest.skillId.
    bool changed = false;

    final existingQuestIds = state.quests.map((q) => q.id).toSet();
    final newQuests = List<Quest>.from(state.quests);
    final newSkills = <SkillGoal>[];

    for (final skill in state.skills) {
      if (skill.missions.isEmpty) {
        newSkills.add(skill);
        continue;
      }

      for (final m in skill.missions) {
        if (existingQuestIds.contains(m.id)) {
          // Quest already exists; ensure it's linked.
          final idx = newQuests.indexWhere((q) => q.id == m.id);
          if (idx != -1 && newQuests[idx].skillId != skill.id) {
            newQuests[idx] = newQuests[idx].copyWith(skillId: skill.id);
            changed = true;
          }
          continue;
        }

        final now = DateTime.now().millisecondsSinceEpoch;
        const expectedMinutes = 60;
        final expReward = _baseXpPerMinute('B') * expectedMinutes;

        newQuests.add(
          Quest(
            id: m.id,
            title: m.title,
            description: 'Created from skill: ${skill.title}',
            reward: '$expReward pts',
            progress: m.completed ? 100 : 0,
            difficulty: 'B',
            priority: 'B',
            expiry: '',
            expReward: expReward,
            statPointsReward: 0,
            active: false,
            completed: m.completed,
            skillId: skill.id,
            expectedMinutes: expectedMinutes,
            createdAt: now,
            completedAt: m.completed ? now : null,
          ),
        );
        existingQuestIds.add(m.id);
        changed = true;
      }

      // Clear legacy missions now that quests exist.
      newSkills.add(skill.copyWith(missions: const []));
      changed = true;
    }

    if (changed) {
      state = state.copyWith(quests: newQuests, skills: newSkills);
      _saveUserStats();
    }
  }

  int _dateKey(DateTime date) {
    return date.year * 10000 + date.month * 100 + date.day;
  }

  void _applyOverduePenalties() {
    final now = DateTime.now();
    final todayKey = _dateKey(now);
    bool updated = false;
    int totalPenalty = 0;

    final updatedQuests = state.quests.map((quest) {
      if (quest.completed) return quest;
      if (quest.dueDateMs == null) return quest;

      final due = DateTime.fromMillisecondsSinceEpoch(quest.dueDateMs!);
      final isPastDue = now.isAfter(
        DateTime(due.year, due.month, due.day, 23, 59, 59),
      );
      if (!isPastDue) return quest;

      final lastPenalty = quest.lastPenaltyDate ?? 0;
      if (lastPenalty == todayKey) return quest;

      final freq = (quest.frequency ?? '').toLowerCase();
      if (freq == 'daily' || freq == 'weekly') return quest;

      final penalty = _baseXpPerMinute(quest.difficulty) * 5;
      totalPenalty += penalty;
      updated = true;
      return quest.copyWith(lastPenaltyDate: todayKey);
    }).toList();

    if (updated) {
      state = state.copyWith(quests: updatedQuests);
      if (totalPenalty > 0) {
        addExp(-totalPenalty);
      }
      _saveUserStats();
    }
  }

  Stats _defaultTaskWeights() {
    return Stats(str: 1, agi: 1, per: 1, intStat: 1, vit: 1);
  }

  Stats _scoreFromText(String text) {
    final lower = text.toLowerCase();
    int str = 0;
    int agi = 0;
    int per = 0;
    int intStat = 0;
    int vit = 0;

    final strKeywords = [
      'strength',
      'lift',
      'lifting',
      'push',
      'pull',
      'workout',
      'gym',
      'power',
      'weights',
      'bench',
      'squat',
    ];
    final agiKeywords = [
      'run',
      'running',
      'sprint',
      'cardio',
      'speed',
      'dance',
      'mobility',
      'stretch',
      'yoga',
      'agility',
    ];
    final perKeywords = [
      'review',
      'audit',
      'observe',
      'inspect',
      'detail',
      'check',
      'testing',
      'qa',
      'debug',
      'proof',
    ];
    final intKeywords = [
      'study',
      'learn',
      'write',
      'code',
      'program',
      'research',
      'plan',
      'design',
      'math',
      'analysis',
    ];
    final vitKeywords = [
      'sleep',
      'rest',
      'health',
      'diet',
      'meal',
      'hydration',
      'meditate',
      'breath',
      'endurance',
      'recovery',
    ];

    for (final k in strKeywords) {
      if (lower.contains(k)) str += 2;
    }
    for (final k in agiKeywords) {
      if (lower.contains(k)) agi += 2;
    }
    for (final k in perKeywords) {
      if (lower.contains(k)) per += 2;
    }
    for (final k in intKeywords) {
      if (lower.contains(k)) intStat += 2;
    }
    for (final k in vitKeywords) {
      if (lower.contains(k)) vit += 2;
    }

    return Stats(str: str, agi: agi, per: per, intStat: intStat, vit: vit);
  }

  Stats _applyTaskWeighting(Stats current, Quest quest, int totalMinutes) {
    int str = current.str;
    int agi = current.agi;
    int per = current.per;
    int intStat = current.intStat;
    int vit = current.vit;

    final textScore = _scoreFromText('${quest.title} ${quest.description}');
    final timeFactor = max(1, (totalMinutes / 30).ceil());
    str += textScore.str * timeFactor;
    agi += textScore.agi * timeFactor;
    per += textScore.per * timeFactor;
    intStat += textScore.intStat * timeFactor;
    vit += textScore.vit * timeFactor;

    switch (quest.difficulty.toUpperCase()) {
      case 'S':
        str += 3;
        vit += 3;
        break;
      case 'A':
        str += 2;
        per += 2;
        break;
      case 'B':
        str += 1;
        agi += 2;
        break;
      case 'C':
        intStat += 2;
        per += 1;
        break;
      case 'D':
        agi += 1;
        intStat += 1;
        break;
    }

    if ((quest.frequency ?? '').toLowerCase() == 'daily') {
      agi += 3;
      vit += 1;
    }

    if (totalMinutes >= 60) {
      vit += 3;
    } else if (totalMinutes <= 20) {
      intStat += 2;
    }

    if (quest.priority.toUpperCase() == 'S') {
      per += 3;
    } else if (quest.priority.toUpperCase() == 'A') {
      per += 2;
    }

    return Stats(
      str: max(1, str),
      agi: max(1, agi),
      per: max(1, per),
      intStat: max(1, intStat),
      vit: max(1, vit),
    );
  }

  Stats _addWeights(Stats a, Stats b) {
    return Stats(
      str: a.str + b.str,
      agi: a.agi + b.agi,
      per: a.per + b.per,
      intStat: a.intStat + b.intStat,
      vit: a.vit + b.vit,
    );
  }

  Stats _weightsFromRecentFocusHistory(UserStats current) {
    final history = current.focus.history;
    if (history.isEmpty) return _defaultTaskWeights();

    final sinceMs = current.lastLevelUpAt ?? 0;
    final since = history
        .where((h) => h.endedAt >= sinceMs)
        .toList(growable: false);
    final recent = since.isNotEmpty
        ? since
        : history.length <= 12
        ? history
        : history.sublist(history.length - 12);

    var w = Stats(str: 0, agi: 0, per: 0, intStat: 0, vit: 0);
    for (final h in recent) {
      final title = (h.questTitle ?? '').trim();
      final text = title.isNotEmpty ? title : h.questId;
      final textScore = _scoreFromText(text);

      final minutes = max(1, (h.totalMs / 60000).ceil());
      // Roughly: every ~25 minutes counts as one weight "unit".
      final timeFactor = max(1, (minutes / 25).ceil());

      w = _addWeights(
        w,
        Stats(
          str: textScore.str * timeFactor,
          agi: textScore.agi * timeFactor,
          per: textScore.per * timeFactor,
          intStat: textScore.intStat * timeFactor,
          vit: textScore.vit * timeFactor,
        ),
      );

      switch ((h.difficulty ?? '').toUpperCase()) {
        case 'S':
          w = _addWeights(w, Stats(str: 2, agi: 0, per: 1, intStat: 0, vit: 2));
          break;
        case 'A':
          w = _addWeights(w, Stats(str: 1, agi: 0, per: 2, intStat: 0, vit: 1));
          break;
        case 'B':
          w = _addWeights(w, Stats(str: 1, agi: 1, per: 1, intStat: 0, vit: 1));
          break;
        case 'C':
          w = _addWeights(w, Stats(str: 0, agi: 0, per: 1, intStat: 2, vit: 0));
          break;
        case 'D':
          w = _addWeights(w, Stats(str: 0, agi: 1, per: 0, intStat: 1, vit: 0));
          break;
      }
    }

    return Stats(
      str: max(1, w.str),
      agi: max(1, w.agi),
      per: max(1, w.per),
      intStat: max(1, w.intStat),
      vit: max(1, w.vit),
    );
  }

  int _maxFatigueForLevelWithSettings(
    int level, {
    required AiDirectorSettings director,
  }) {
    // Starts at a configurable baseline and grows with progression.
    // Bound it to keep the UI readable and avoid runaway values.
    final l = max(1, level);
    final base = director.fatigueCapBase.clamp(10, 2000);
    final per = director.fatigueCapPerLevel.clamp(0, 100);
    final maxCap = director.fatigueCapMax.clamp(base, 5000);
    final cap = base + (l - 1) * per;
    return cap.clamp(base, maxCap);
  }

  UserStats _autoAllocateStatPoints(UserStats current, int points) {
    if (points <= 0) return current;

    final weights = current.levelTaskWeights;
    final totalWeight =
        weights.str + weights.agi + weights.per + weights.intStat + weights.vit;
    if (totalWeight <= 0) return current;

    int remaining = points;
    int addStr = (points * weights.str / totalWeight).floor();
    int addAgi = (points * weights.agi / totalWeight).floor();
    int addPer = (points * weights.per / totalWeight).floor();
    int addInt = (points * weights.intStat / totalWeight).floor();
    int addVit = (points * weights.vit / totalWeight).floor();

    final allocated = addStr + addAgi + addPer + addInt + addVit;
    remaining -= allocated;

    final order =
        [
          {'stat': 'str', 'weight': weights.str},
          {'stat': 'agi', 'weight': weights.agi},
          {'stat': 'per', 'weight': weights.per},
          {'stat': 'int', 'weight': weights.intStat},
          {'stat': 'vit', 'weight': weights.vit},
        ]..sort((a, b) {
          final byWeight = (b['weight'] as int).compareTo(a['weight'] as int);
          if (byWeight != 0) return byWeight;
          // Deterministic tie-breaker (List.sort is not stable).
          const tie = {'str': 0, 'agi': 1, 'per': 2, 'int': 3, 'vit': 4};
          final sa = a['stat'] as String;
          final sb = b['stat'] as String;
          return (tie[sa] ?? 999).compareTo(tie[sb] ?? 999);
        });

    int idx = 0;
    while (remaining > 0) {
      final stat = order[idx % order.length]['stat'];
      switch (stat) {
        case 'str':
          addStr += 1;
          break;
        case 'agi':
          addAgi += 1;
          break;
        case 'per':
          addPer += 1;
          break;
        case 'int':
          addInt += 1;
          break;
        case 'vit':
          addVit += 1;
          break;
      }
      remaining -= 1;
      idx += 1;
    }

    final newStats = current.stats.copyWith(
      str: current.stats.str + addStr,
      agi: current.stats.agi + addAgi,
      per: current.stats.per + addPer,
      intStat: current.stats.intStat + addInt,
      vit: current.stats.vit + addVit,
    );

    final newMaxHp = (100 + current.level * 10 + newStats.vit * 5).floor();
    final newMaxMp = (10 + current.level * 2 + newStats.intStat * 2).floor();

    return current.copyWith(
      stats: newStats,
      maxHp: newMaxHp,
      hp: newMaxHp,
      maxMp: newMaxMp,
      mp: newMaxMp,
      levelTaskWeights: _defaultTaskWeights(),
    );
  }

  UserStats _levelUp(UserStats currentStats) {
    final newLevel = currentStats.level + 1;
    // Level-up rules:
    // - XP required to reach the next level increases every level.
    // - AI auto-allocates only 2–3 stat points based on tasks completed this level.
    // - Every 5 levels, the user gains +1 allocatable stat point.
    final aiAutoPoints = (newLevel % 2 == 0) ? 2 : 3;
    final userBonusStatPoints = (newLevel % 5 == 0) ? 1 : 0;
    final expNeeded = max(
      currentStats.expToNextLevel + 1,
      (currentStats.expToNextLevel * 1.10).ceil(),
    );

    // "AI director" weights: use in-level quest completion weights, plus
    // focus-history-based weights since the last level-up.
    final historyWeights = _weightsFromRecentFocusHistory(currentStats);
    final combinedWeights = _addWeights(
      currentStats.levelTaskWeights,
      historyWeights,
    );

    final nextMaxFatigue = max(
      currentStats.maxFatigue,
      _maxFatigueForLevelWithSettings(
        newLevel,
        director: currentStats.focus.settings.aiDirector,
      ),
    );

    // If leveling is disabled via feature flag, avoid showing the modal and
    // avoid granting bonus stat points or running the auto-allocation engine.
    final levelingEnabled = ref.read(
      // Importing the provider here would be cyclic if we placed it above;
      // the feature flag lives in shared/providers/feature_flags.dart.
      // Use a string import alias at the top of the file.
      // (See file imports for the actual import line.)
      enableLevelingProvider,
    );

    if (!levelingEnabled) {
      final leveledStats = currentStats.copyWith(
        level: newLevel,
        exp: currentStats.exp - currentStats.expToNextLevel,
        expToNextLevel: expNeeded,
        // Do not add stat points when leveling is disabled.
        statPoints: currentStats.statPoints,
        // Do not update lastLevelUpAt when disabled.
        maxFatigue: nextMaxFatigue,
        levelTaskWeights: combinedWeights,
      );

      return leveledStats;
    }

    // Trigger level-up modal (UI copy uses these fields).
    ref
        .read(levelUpProvider.notifier)
        .triggerLevelUp(
          newLevel,
          aiAllocatedPoints: aiAutoPoints,
          userBonusPoints: userBonusStatPoints,
        );

    final leveledStats = currentStats.copyWith(
      level: newLevel,
      exp: currentStats.exp - currentStats.expToNextLevel,
      expToNextLevel: expNeeded,
      statPoints: currentStats.statPoints + userBonusStatPoints,
      lastLevelUpAt: DateTime.now().millisecondsSinceEpoch,
      maxFatigue: nextMaxFatigue,
      // Feed the allocation engine with combined weights.
      levelTaskWeights: combinedWeights,
    );

    return _autoAllocateStatPoints(leveledStats, aiAutoPoints);
  }

  void allocateStat(String stat) {
    if (state.statPoints <= 0) return;

    var newStats = state.stats;
    int newMaxHp = state.maxHp;
    int newMaxMp = state.maxMp;

    switch (stat) {
      case 'str':
        newStats = newStats.copyWith(str: newStats.str + 1);
        break;
      case 'agi':
        newStats = newStats.copyWith(agi: newStats.agi + 1);
        break;
      case 'per':
        newStats = newStats.copyWith(per: newStats.per + 1);
        break;
      case 'int':
        newStats = newStats.copyWith(intStat: newStats.intStat + 1);
        newMaxMp = (10 + state.level * 2 + (newStats.intStat) * 2).floor();
        break;
      case 'vit':
        newStats = newStats.copyWith(vit: newStats.vit + 1);
        newMaxHp = (100 + state.level * 10 + (newStats.vit) * 5).floor();
        break;
    }

    state = state.copyWith(
      stats: newStats,
      statPoints: state.statPoints - 1,
      maxHp: newMaxHp,
      maxMp: newMaxMp,
    );
    _saveUserStats();
  }

  void addQuest(Quest quest) {
    state = state.copyWith(quests: [...state.quests, quest]);
    _syncQuestDueReminder(quest);
    _saveUserStats();
  }

  bool _hasSubMissions(String questId) {
    return state.quests.any((q) => q.parentQuestId == questId);
  }

  List<Quest> _directSubMissionsOf(String questId) {
    return state.quests
        .where((q) => q.parentQuestId == questId)
        .toList(growable: false);
  }

  Set<String> _descendantQuestIdsOf(String questId) {
    final ids = <String>{questId};
    bool added = true;
    while (added) {
      added = false;
      for (final q in state.quests) {
        final p = q.parentQuestId;
        if (p != null && ids.contains(p) && !ids.contains(q.id)) {
          ids.add(q.id);
          added = true;
        }
      }
    }
    return ids;
  }

  int _focusedMinutesForQuestIds(Iterable<String> questIds) {
    final idSet = questIds.toSet();
    final totalMs = state.focus.history
        .where((h) => idSet.contains(h.questId))
        .fold<int>(0, (sum, h) => sum + h.totalMs);

    if (totalMs <= 0) return 1;
    return max(1, (totalMs / 60000).ceil());
  }

  void _maybeAutoCompleteParentQuest(String parentQuestId) {
    final parentIdx = state.quests.indexWhere((q) => q.id == parentQuestId);
    if (parentIdx == -1) return;

    final parent = state.quests[parentIdx];
    if (parent.completed) return;

    final subs = _directSubMissionsOf(parentQuestId);
    if (subs.isEmpty) return;

    final allDone = subs.every((q) => q.completed);
    if (!allDone) return;

    final minutes = _focusedMinutesForQuestIds(subs.map((q) => q.id));
    completeQuest(parentQuestId, totalMinutes: minutes);
  }

  void updateProfile({String? name, String? job, String? title}) {
    // Name is user-editable; job/title are unlocked via achievements and selectable
    // only from already-unlocked items.
    final nextName = name ?? state.name;

    final updatedJobs = List<String>.from(state.unlockedJobs);
    String? nextJob = state.job;
    if (job != null && job.trim().isNotEmpty) {
      final trimmed = job.trim();
      if (!updatedJobs.contains(trimmed)) {
        updatedJobs.add(trimmed);
      }
      nextJob = trimmed;
    }

    final updatedTitles = List<String>.from(state.unlockedTitles);
    String? nextTitle = state.title;
    if (title != null && title.trim().isNotEmpty) {
      final trimmed = title.trim();
      if (!updatedTitles.contains(trimmed)) {
        updatedTitles.add(trimmed);
      }
      nextTitle = trimmed;
    }

    state = state.copyWith(
      name: nextName,
      unlockedJobs: updatedJobs,
      unlockedTitles: updatedTitles,
      job: nextJob,
      title: nextTitle,
    );

    // Persist onboarding completion immediately so the dashboard doesn't
    // re-prompt on next launch even if stats load is slow.
    if (name != null && name.trim().isNotEmpty) {
      _safeUnawaited(() async {
        final prefs = await _prefsBestEffort();
        if (prefs == null) return;
        await prefs.setBool(prefHasOnboardedName, true);
      });
    }
    _saveUserStats();
  }

  void addSkillGoal(
    String title, {
    String? description,
    int weeklyTargetMinutes = 120,
  }) {
    final newSkill = SkillGoal(
      id: _uuid.v4(),
      title: title,
      description: description,
      missions: [],
      level: 1,
      exp: 0,
      weeklyTargetMinutes: weeklyTargetMinutes.clamp(0, 7 * 24 * 60),
    );
    state = state.copyWith(skills: [...state.skills, newSkill]);
    _saveUserStats();
  }

  void updateSkillGoal(
    String skillId, {
    String? title,
    String? description,
    int? weeklyTargetMinutes,
  }) {
    final idx = state.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return;
    final skill = state.skills[idx];
    final updated = skill.copyWith(
      title: title ?? skill.title,
      description: description ?? skill.description,
      weeklyTargetMinutes: weeklyTargetMinutes?.clamp(0, 7 * 24 * 60),
    );
    final updatedSkills = List<SkillGoal>.from(state.skills);
    updatedSkills[idx] = updated;
    state = state.copyWith(skills: updatedSkills);
    _saveUserStats();
  }

  void deleteSkillGoal(String skillId) {
    final updatedQuests = state.quests
        .map((q) => q.skillId == skillId ? q.copyWith(skillId: null) : q)
        .toList();
    state = state.copyWith(
      quests: updatedQuests,
      skills: state.skills.where((s) => s.id != skillId).toList(),
    );
    _saveUserStats();
  }

  void addSkillMission(String skillId, String title) {
    final idx = state.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return;

    final skill = state.skills[idx];
    final updated = skill.copyWith(
      missions: [
        ...skill.missions,
        SkillMission(id: _uuid.v4(), title: title, completed: false),
      ],
    );

    final updatedSkills = List<SkillGoal>.from(state.skills);
    updatedSkills[idx] = updated;
    state = state.copyWith(skills: updatedSkills);
    _saveUserStats();
  }

  void updateSkillMission(String skillId, String missionId, {String? title}) {
    final idx = state.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return;
    final skill = state.skills[idx];
    final missionIdx = skill.missions.indexWhere((m) => m.id == missionId);
    if (missionIdx == -1) return;

    final updatedMissions = List<SkillMission>.from(skill.missions);
    final current = updatedMissions[missionIdx];
    updatedMissions[missionIdx] = current.copyWith(
      title: title ?? current.title,
    );

    final updated = skill.copyWith(missions: updatedMissions);
    final updatedSkills = List<SkillGoal>.from(state.skills);
    updatedSkills[idx] = updated;
    state = state.copyWith(skills: updatedSkills);
    _saveUserStats();
  }

  void deleteSkillMission(String skillId, String missionId) {
    final idx = state.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return;
    final skill = state.skills[idx];
    final updated = skill.copyWith(
      missions: skill.missions.where((m) => m.id != missionId).toList(),
    );
    final updatedSkills = List<SkillGoal>.from(state.skills);
    updatedSkills[idx] = updated;
    state = state.copyWith(skills: updatedSkills);
    _saveUserStats();
  }

  void toggleSkillMission(String skillId, String missionId) {
    final idx = state.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return;
    final skill = state.skills[idx];
    final missionIdx = skill.missions.indexWhere((m) => m.id == missionId);
    if (missionIdx == -1) return;

    final updatedMissions = List<SkillMission>.from(skill.missions);
    final current = updatedMissions[missionIdx];
    updatedMissions[missionIdx] = current.copyWith(
      completed: !current.completed,
    );

    final updated = skill.copyWith(missions: updatedMissions);
    final updatedSkills = List<SkillGoal>.from(state.skills);
    updatedSkills[idx] = updated;
    state = state.copyWith(skills: updatedSkills);
    _saveUserStats();
  }

  void updateQuest(Quest updatedQuest) {
    final questIndex = state.quests.indexWhere((q) => q.id == updatedQuest.id);
    if (questIndex == -1) return;

    final updatedQuests = List<Quest>.from(state.quests);
    updatedQuests[questIndex] = updatedQuest;

    state = state.copyWith(quests: updatedQuests);
    _syncQuestDueReminder(updatedQuest);
    _saveUserStats();
  }

  /// Update multiple quests in a single state write + persistence save.
  ///
  /// Intended for bulk actions (archive, reassignment, reprioritize) to avoid
  /// repeated disk writes and rebuilds.
  void updateQuests(List<Quest> updated) {
    if (updated.isEmpty) return;

    final byId = <String, Quest>{for (final q in updated) q.id: q};

    bool changed = false;
    final nextQuests = <Quest>[];
    for (final q in state.quests) {
      final replacement = byId[q.id];
      if (replacement != null) {
        nextQuests.add(replacement);
        changed = true;
      } else {
        nextQuests.add(q);
      }
    }

    if (!changed) return;

    state = state.copyWith(quests: nextQuests);
    for (final q in byId.values) {
      _syncQuestDueReminder(q);
    }
    _saveUserStats();
  }

  /// Restore a previously deleted quest.
  ///
  /// If a quest with the same id already exists, it is replaced.
  /// If [index] is provided and valid, inserts at that position.
  /// Also keeps `completedQuests` consistent with `quest.completed`.
  void restoreQuest(Quest quest, {int? index}) {
    final existingIndex = state.quests.indexWhere((q) => q.id == quest.id);
    final updatedQuests = List<Quest>.from(state.quests);

    if (existingIndex != -1) {
      updatedQuests[existingIndex] = quest;
    } else {
      final insertAt =
          (index != null && index >= 0 && index <= updatedQuests.length)
          ? index
          : updatedQuests.length;
      updatedQuests.insert(insertAt, quest);
    }

    final updatedCompleted = List<String>.from(state.completedQuests);
    if (quest.completed) {
      if (!updatedCompleted.contains(quest.id)) updatedCompleted.add(quest.id);
    } else {
      updatedCompleted.removeWhere((id) => id == quest.id);
    }

    state = state.copyWith(
      quests: updatedQuests,
      completedQuests: updatedCompleted,
    );
    _syncQuestDueReminder(quest);
    _saveUserStats();
  }

  void deleteQuest(String questId) {
    final idsToDelete = _descendantQuestIdsOf(questId);

    final focus = state.focus;
    final removedSessionIds = focus.openSessions
        .where((s) => idsToDelete.contains(s.questId))
        .map((s) => s.id)
        .toList(growable: false);

    final updatedQuests = state.quests
        .where((q) => !idsToDelete.contains(q.id))
        .toList();
    final updatedCompleted = state.completedQuests
        .where((id) => !idsToDelete.contains(id))
        .toList();

    // Also remove any focus sessions referencing these quests to avoid dangling state.
    final updatedOpen = focus.openSessions
        .where((s) => !idsToDelete.contains(s.questId))
        .toList();
    final updatedHistory = focus.history
        .where((h) => !idsToDelete.contains(h.questId))
        .toList();

    String? newActiveId = focus.activeSessionId;
    if (newActiveId != null) {
      final activeStillExists = updatedOpen.any((s) => s.id == newActiveId);
      if (!activeStillExists) newActiveId = null;
    }

    state = state.copyWith(
      quests: updatedQuests,
      completedQuests: updatedCompleted,
      focus: FocusState(
        activeSessionId: newActiveId,
        openSessions: updatedOpen,
        history: updatedHistory,
        settings: focus.settings,
      ),
    );

    for (final id in idsToDelete) {
      _safeUnawaited(() => NotificationService.instance.cancelDueDateReminder(id));
    }
    for (final sessionId in removedSessionIds) {
      _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(sessionId));
    }

    _saveUserStats();
  }

  void completeQuest(
    String questId, {
    int? totalMinutes,
    int? earnedExpOverride,
  }) {
    final questIndex = state.quests.indexWhere((q) => q.id == questId);
    if (questIndex == -1) return;

    final quest = state.quests[questIndex];
    if (quest.completed) return;

    // If this is a parent mission with sub-missions, only allow completion when
    // ALL sub-missions are completed.
    final subMissions = _directSubMissionsOf(questId);
    if (subMissions.isNotEmpty) {
      final hasIncomplete = subMissions.any((q) => !q.completed);
      if (hasIncomplete) return;
    }

    // Quest is being completed: ensure any due-date reminder is cleared.
    _safeUnawaited(() => NotificationService.instance.cancelDueDateReminder(questId));

    // Mark quest as completed
    final updatedQuests = List<Quest>.from(state.quests);
    updatedQuests[questIndex] = quest.copyWith(
      progress: 100,
      completed: true,
      active: false,
      completedAt: DateTime.now().millisecondsSinceEpoch,
    );

    // Give rewards
    var newState = state.copyWith(
      quests: updatedQuests,
      completedQuests: [...state.completedQuests, questId],
      statPoints: state.statPoints + quest.statPointsReward,
      gold: state.gold + (quest.goldReward ?? 0),
    );

    // Apply stat rewards directly
    if (quest.statRewards != null) {
      final r = quest.statRewards!;
      newState = newState.copyWith(
        stats: newState.stats.copyWith(
          str: newState.stats.str + (r.str ?? 0),
          agi: newState.stats.agi + (r.agi ?? 0),
          per: newState.stats.per + (r.per ?? 0),
          intStat: newState.stats.intStat + (r.intStat ?? 0),
          vit: newState.stats.vit + (r.vit ?? 0),
        ),
      );
      // Recalc HP/MP
      if ((r.vit ?? 0) > 0) {
        newState = newState.copyWith(
          maxHp: (100 + newState.level * 10 + newState.stats.vit * 5).floor(),
        );
        newState = newState.copyWith(hp: newState.maxHp);
      }
      if ((r.intStat ?? 0) > 0) {
        newState = newState.copyWith(
          maxMp: (10 + newState.level * 2 + newState.stats.intStat * 2).floor(),
        );
        newState = newState.copyWith(mp: newState.maxMp);
      }
    }

    final minutes =
        totalMinutes ??
        (subMissions.isNotEmpty
            ? _focusedMinutesForQuestIds(subMissions.map((q) => q.id))
            : (quest.expectedMinutes ?? 1));
    final weighted = _applyTaskWeighting(
      newState.levelTaskWeights,
      quest,
      minutes,
    );
    newState = newState.copyWith(levelTaskWeights: weighted);

    // Skill XP progression (independent from player XP).
    int rawEarnedXp = 0;
    if (earnedExpOverride != null) {
      rawEarnedXp = earnedExpOverride;
    } else {
      final breakdown = _calculateMissionXpBreakdown(
        actualMinutes: minutes,
        quest: quest,
      );
      rawEarnedXp = breakdown['total'] ?? 0;
    }
    if (quest.skillId != null && rawEarnedXp > 0) {
      // Skill progression is separate from player XP; we do not fatigue-nerf it.
      newState = _addSkillExpInternal(newState, quest.skillId!, rawEarnedXp);
    }

    final earnedXp = _applyFocusXpFatigue(rawEarnedXp);

    final parentId = quest.parentQuestId;
    state = newState;
    addExp(earnedXp);

    // Completing a sub-mission may complete its parent mission.
    if (parentId != null) {
      _maybeAutoCompleteParentQuest(parentId);
    }
  }

  /// Completes a quest without requiring a focus session.
  ///
  /// This is useful when the user wants to mark a mission done without running
  /// the timer, while still recording an entry for analytics.
  ///
  /// Returns `true` if the quest was completed, `false` if it could not be
  /// completed (missing quest, already completed, or currently running/paused).
  bool completeQuestWithoutStarting(String questId) {
    final questIndex = state.quests.indexWhere((q) => q.id == questId);
    if (questIndex == -1) return false;

    final quest = state.quests[questIndex];
    if (quest.completed) return false;

    // Parent missions with sub-missions cannot be manually completed until
    // all sub-missions are done.
    final subs = _directSubMissionsOf(questId);
    if (subs.isNotEmpty && subs.any((q) => !q.completed)) {
      return false;
    }

    final focus = state.focus;
    final sessionsForQuest = focus.openSessions
        .where((s) => s.questId == questId)
        .toList(growable: false);

    // If there is an active/paused session, completing "without starting" would
    // create inconsistent state (quest complete but session still open).
    final hasBlockingSession = sessionsForQuest.any(
      (s) => s.status == 'running' || s.status == 'paused',
    );
    if (hasBlockingSession) return false;

    // Remove any abandoned sessions for this quest to avoid dangling sessions.
    final removedSessionIds = sessionsForQuest
        .map((s) => s.id)
        .toList(growable: false);
    final updatedOpenSessions = focus.openSessions
        .where((s) => s.questId != questId)
        .toList(growable: false);

    String? newActiveId = focus.activeSessionId;
    if (newActiveId != null &&
        !updatedOpenSessions.any((s) => s.id == newActiveId)) {
      newActiveId = null;
    }

    final minutes = quest.expectedMinutes ?? 1;
    final breakdown = _calculateMissionXpBreakdown(
      actualMinutes: minutes,
      quest: quest,
    );
    final earnedXpRaw = breakdown['total'] ?? 0;
    final earnedXp = _applyFocusXpFatigue(earnedXpRaw);

    final now = DateTime.now().millisecondsSinceEpoch;
    final manualLog = FocusSessionLogEntry(
      id: 'manual-${_uuid.v4()}',
      questId: questId,
      startedAt: now,
      endedAt: now,
      segments: const [],
      totalMs: 0,
      earnedExp: earnedXp,
      expectedMinutes: breakdown['expected'],
      deltaMinutes: breakdown['delta'],
      baseXp: breakdown['base'],
      bonusXp: breakdown['bonus'],
      penaltyXp: breakdown['penalty'],
      difficulty: quest.difficulty,
      questTitle: quest.title,
    );

    // Apply focus cleanup + tracking log first so the subsequent `completeQuest`
    // copies this focus state forward.
    state = state.copyWith(
      focus: FocusState(
        activeSessionId: newActiveId,
        openSessions: updatedOpenSessions,
        history: [...focus.history, manualLog],
        settings: focus.settings,
      ),
    );

    for (final sid in removedSessionIds) {
      _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(sid));
    }

    // Complete quest + grant rewards.
    completeQuest(
      questId,
      totalMinutes: minutes,
      earnedExpOverride: earnedXpRaw,
    );

    // If this was a sub-mission, it may complete the parent.
    if (quest.parentQuestId != null) {
      _maybeAutoCompleteParentQuest(quest.parentQuestId!);
    }

    return true;
  }

  UserStats _addSkillExpInternal(
    UserStats currentStats,
    String skillId,
    int amount,
  ) {
    if (amount <= 0) return currentStats;

    final idx = currentStats.skills.indexWhere((s) => s.id == skillId);
    if (idx == -1) return currentStats;

    final updatedSkills = List<SkillGoal>.from(currentStats.skills);
    final skill = updatedSkills[idx];

    int level = max(1, skill.level);
    int exp = max(0, skill.exp + amount);

    while (exp >= SkillGoal.expToNextLevelFor(level)) {
      exp -= SkillGoal.expToNextLevelFor(level);
      level += 1;
    }

    updatedSkills[idx] = skill.copyWith(level: level, exp: exp);
    return currentStats.copyWith(skills: updatedSkills);
  }

  String addNote({required String title, required String body}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = NoteEntry(
      id: _uuid.v4(),
      title: title.trim(),
      body: body,
      createdAtMs: now,
      updatedAtMs: now,
    );
    state = state.copyWith(
      notes: _prependBounded(state.notes, entry, maxLen: 500),
    );
    _saveUserStats();
    return entry.id;
  }

  void updateNote(String id, {String? title, String? body}) {
    final idx = state.notes.indexWhere((n) => n.id == id);
    if (idx == -1) return;
    final now = DateTime.now().millisecondsSinceEpoch;

    final updated = List<NoteEntry>.from(state.notes);
    updated[idx] = updated[idx].copyWith(
      title: title?.trim(),
      body: body,
      updatedAtMs: now,
    );
    state = state.copyWith(notes: updated);
    _saveUserStats();
  }

  void deleteNote(String id) {
    final updated = state.notes
        .where((n) => n.id != id)
        .toList(growable: false);
    if (updated.length == state.notes.length) return;
    state = state.copyWith(notes: updated);
    _saveUserStats();
  }

  /// Upsert a diary entry by [date] (yyyy-mm-dd).
  String upsertDiaryEntry({required String date, required String body}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final normalizedDate = date.trim();
    final existingIdx = state.diary.indexWhere((d) => d.date == normalizedDate);

    final updated = List<DiaryEntry>.from(state.diary);
    if (existingIdx != -1) {
      updated[existingIdx] = updated[existingIdx].copyWith(
        body: body,
        updatedAtMs: now,
      );
      state = state.copyWith(diary: updated);
      _saveUserStats();
      return updated[existingIdx].id;
    }

    final entry = DiaryEntry(
      id: _uuid.v4(),
      date: normalizedDate,
      body: body,
      createdAtMs: now,
      updatedAtMs: now,
    );
    state = state.copyWith(
      diary: _prependBounded(state.diary, entry, maxLen: 1000),
    );
    _saveUserStats();
    return entry.id;
  }

  void deleteDiaryEntry(String id) {
    final updated = state.diary
        .where((d) => d.id != id)
        .toList(growable: false);
    if (updated.length == state.diary.length) return;
    state = state.copyWith(diary: updated);
    _saveUserStats();
  }

  void clearDiaryEntries() {
    if (state.diary.isEmpty) return;
    state = state.copyWith(diary: const []);
    _saveUserStats();
  }

  String createCustomAchievement({
    required String title,
    required String description,
    Reward reward = Reward.none,
  }) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = CustomAchievement(
      id: _uuid.v4(),
      title: title.trim(),
      description: description.trim(),
      reward: reward,
      createdAtMs: now,
      completedAtMs: null,
      rewardClaimedAtMs: null,
    );
    state = state.copyWith(
      customAchievements: _prependBounded(
        state.customAchievements,
        entry,
        maxLen: 500,
      ),
    );
    _saveUserStats();
    return entry.id;
  }

  void completeCustomAchievement(String id) {
    final idx = state.customAchievements.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    final existing = state.customAchievements[idx];
    if (existing.completedAtMs != null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = List<CustomAchievement>.from(state.customAchievements);
    updated[idx] = existing.copyWith(completedAtMs: now);
    state = state.copyWith(customAchievements: updated);
    _saveUserStats();
  }

  void claimCustomAchievementReward(String id) {
    final idx = state.customAchievements.indexWhere((a) => a.id == id);
    if (idx == -1) return;
    final existing = state.customAchievements[idx];
    if (existing.completedAtMs == null) return;
    if (existing.rewardClaimedAtMs != null) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = List<CustomAchievement>.from(state.customAchievements);
    updated[idx] = existing.copyWith(rewardClaimedAtMs: now);

    // Apply reward.
    state = state.copyWith(
      customAchievements: updated,
      gold: state.gold + existing.reward.gold,
    );
    _saveUserStats();

    if (existing.reward.xp > 0) {
      addExp(existing.reward.xp);
    }
  }

  void deleteCustomAchievement(String id) {
    final updated = state.customAchievements
        .where((a) => a.id != id)
        .toList(growable: false);
    if (updated.length == state.customAchievements.length) return;
    state = state.copyWith(customAchievements: updated);
    _saveUserStats();
  }

  void updateDistractionControls(DistractionControlSettings settings) {
    state = state.copyWith(distractionControls: settings);
    _saveUserStats();

    _safeUnawaited(() => FocusShieldService.instance.applyConfig(settings));
    final session = _currentNonAbandonedOpenSession();
    final running =
        session != null &&
        session.status == 'running' &&
        state.focus.activeSessionId != null;
    _safeUnawaited(() => FocusShieldService.instance.setFocusActive(running));
  }

  void updateUiSettings(UiSettings settings) {
    state = state.copyWith(ui: settings);
    _saveUserStats();
  }

  bool startFocus(String questId, {String? heading}) {
    final now = DateTime.now().millisecondsSinceEpoch;
    var focus = state.focus;

    // Device metadata is best-effort; if unavailable we still function.
    final deviceId = _deviceIdentity?.id;
    final deviceLabel = _deviceIdentity?.label;

    // Parent missions that have sub-missions act as containers; focus should
    // be started on sub-missions instead.
    if (!questId.startsWith('custom-') && _hasSubMissions(questId)) {
      return false;
    }

    // Enforce: only one non-abandoned mission can be open at a time.
    // If another mission is paused/running, block starting a different one.
    final blocking = focus.openSessions.cast<FocusOpenSession?>().firstWhere(
      (s) => s != null && s.status != 'abandoned' && s.questId != questId,
      orElse: () => null,
    );
    if (blocking != null) {
      return false;
    }

    // If already running this mission, no-op.
    if (focus.activeSessionId != null) {
      final activeIdx = focus.openSessions.indexWhere(
        (s) => s.id == focus.activeSessionId,
      );
      if (activeIdx != -1) {
        final s = focus.openSessions[activeIdx];
        if (s.questId == questId && s.status == 'running') {
          return true;
        }
      }
    }

    // Pause active session if any
    if (focus.activeSessionId != null) {
      final activeIdx = focus.openSessions.indexWhere(
        (s) => s.id == focus.activeSessionId,
      );
      if (activeIdx != -1) {
        final s = focus.openSessions[activeIdx];
        if (s.questId != questId) {
          // Pause it
          final segments = List<FocusSegment>.from(s.segments);
          if (segments.isNotEmpty && segments.last.endMs == null) {
            segments.last = FocusSegment(
              startMs: segments.last.startMs,
              endMs: now,
            );
          }

          final updatedSessions = List<FocusOpenSession>.from(
            focus.openSessions,
          );
          updatedSessions[activeIdx] = FocusOpenSession(
            id: s.id,
            questId: s.questId,
            heading: s.heading, // Maintain heading
            createdAt: s.createdAt,
            status: 'paused',
            segments: segments,
            distractions: s.distractions,
            deviceId: s.deviceId,
            deviceLabel: s.deviceLabel,
            lastHeartbeatAtMs: now,
            nextBreakAtTotalMinutes: s.nextBreakAtTotalMinutes,
            breakOffers: s.breakOffers,
            breaksTaken: s.breaksTaken,
            breaksSkipped: s.breaksSkipped,
          );
          focus = FocusState(
            activeSessionId: null,
            openSessions: updatedSessions,
            history: focus.history,
            settings: focus.settings,
          );
        }
      }
    }

    // Check if new session exists
    final outputSessions = List<FocusOpenSession>.from(focus.openSessions);
    String newActiveId =
        questId; // Default ID logic from web app seemed to treat questId as sessionId sometimes

    // Simplify logic: check if there is an open session for this quest
    int existingIdx = outputSessions.indexWhere((s) => s.questId == questId);

    if (existingIdx != -1) {
      final existing = outputSessions[existingIdx];
      newActiveId = existing.id;
      final segments = List<FocusSegment>.from(existing.segments);
      segments.add(FocusSegment(startMs: now));

      outputSessions[existingIdx] = FocusOpenSession(
        id: existing.id,
        questId: existing.questId,
        heading: existing.heading, // Maintain heading
        createdAt: existing.createdAt,
        status: 'running',
        segments: segments,
        distractions: existing.distractions,
        deviceId: deviceId ?? existing.deviceId,
        deviceLabel: deviceLabel ?? existing.deviceLabel,
        lastHeartbeatAtMs: now,
        nextBreakAtTotalMinutes: existing.nextBreakAtTotalMinutes,
        breakOffers: existing.breakOffers,
        breaksTaken: existing.breaksTaken,
        breaksSkipped: existing.breaksSkipped,
      );
      _logFocusEvent(
        type: 'focus_resume',
        questId: existing.questId,
        sessionId: existing.id,
        atMs: now,
      );
    } else {
      // Create new
      newActiveId = _uuid
          .v4(); // Or use questId if unique enough? Web app used questId mostly
      if (questId.startsWith('custom-')) newActiveId = questId;

      // Initialize next break threshold.
      final breakSettings = focus.settings.breaks;
      final seed = newActiveId.hashCode ^ questId.hashCode ^ now;
      final rng = Random(seed);
      final minI = breakSettings.minIntervalMinutes.clamp(5, 24 * 60);
      final maxI = breakSettings.maxIntervalMinutes.clamp(minI, 24 * 60);
      final firstThreshold = maxI == minI
          ? minI
          : (minI + rng.nextInt(maxI - minI + 1));

      outputSessions.add(
        FocusOpenSession(
          id: newActiveId,
          questId: questId,
          heading: heading, // Pass the heading
          createdAt: now,
          status: 'running',
          segments: [FocusSegment(startMs: now)],
          deviceId: deviceId,
          deviceLabel: deviceLabel,
          lastHeartbeatAtMs: now,
          nextBreakAtTotalMinutes: firstThreshold,
          breakOffers: 0,
          breaksTaken: 0,
          breaksSkipped: 0,
        ),
      );

      _logFocusEvent(
        type: 'focus_start',
        questId: questId,
        sessionId: newActiveId,
        atMs: now,
      );
    }

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: newActiveId,
        openSessions: outputSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    // Resuming (or starting) should cancel any paused reminder for this session.
    _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(newActiveId));
    // Live-session updates sync via active_session.json; avoid bulk Drive rewrites.
    _saveUserStats(markDirtyForSync: false);
    _scheduleActiveSessionSyncUpdate();

    _safeUnawaited(() => FocusShieldService.instance.applyConfig(state.distractionControls));
    _safeUnawaited(() => FocusShieldService.instance.setFocusActive(true));
    return true;
  }

  /// Continue an existing open session on *this* device.
  ///
  /// This is used when another device is currently running the session.
  /// We preserve continuity by closing any currently-open segment and starting
  /// a new segment at the takeover time.
  Future<bool> continueOpenSessionOnThisDevice(String sessionId) async {
    if (!mounted) return false;

    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return false;

    final session = focus.openSessions[idx];
    if (session.status == 'abandoned') return false;

    // Enforce: only one non-abandoned mission can be open at a time.
    final blocking = focus.openSessions.cast<FocusOpenSession?>().firstWhere(
      (s) => s != null && s.status != 'abandoned' && s.id != sessionId,
      orElse: () => null,
    );
    if (blocking != null) return false;

    final now = DateTime.now().millisecondsSinceEpoch;

    final identity = await _deviceBestEffort();
    final deviceId = identity?.id;
    final deviceLabel = identity?.label;

    final segments = List<FocusSegment>.from(session.segments);
    if (segments.isNotEmpty && segments.last.endMs == null) {
      segments[segments.length - 1] = FocusSegment(
        startMs: segments.last.startMs,
        endMs: now,
      );
    }
    segments.add(FocusSegment(startMs: now));

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: 'running',
      segments: segments,
      distractions: session.distractions,
      deviceId: deviceId ?? session.deviceId,
      deviceLabel: deviceLabel ?? session.deviceLabel,
      lastHeartbeatAtMs: now,
      nextBreakAtTotalMinutes: session.nextBreakAtTotalMinutes,
      breakOffers: session.breakOffers,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: session.id,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    _logFocusEvent(
      type: 'focus_takeover',
      questId: session.questId,
      sessionId: session.id,
      atMs: now,
    );
    // Live-session updates sync via active_session.json; avoid bulk Drive rewrites.
    _saveUserStats(markDirtyForSync: false);
    _scheduleActiveSessionSyncUpdate();

    _safeUnawaited(() => FocusShieldService.instance.applyConfig(state.distractionControls));
    _safeUnawaited(() => FocusShieldService.instance.setFocusActive(true));
    return true;
  }

  void updateFocusSettings(FocusSettings settings) {
    final prevEnabled = state.focus.settings.notifications.enabled;
    state = state.copyWith(
      focus: FocusState(
        activeSessionId: state.focus.activeSessionId,
        openSessions: state.focus.openSessions,
        history: state.focus.history,
        settings: settings,
      ),
    );
    _saveUserStats();

    if (!prevEnabled && settings.notifications.enabled) {
      _safeUnawaited(() => NotificationService.instance.requestPermissions());
    }
    _resyncAllNotifications();
  }

  void pauseFocus() {
    final activeId = state.focus.activeSessionId;
    if (activeId == null) return;

    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == activeId);
    if (idx == -1) return;

    final session = focus.openSessions[idx];
    final now = DateTime.now().millisecondsSinceEpoch;

    // Close last segment
    final segments = List<FocusSegment>.from(session.segments);
    if (segments.isNotEmpty && segments.last.endMs == null) {
      segments.last = FocusSegment(startMs: segments.last.startMs, endMs: now);
    }

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: 'paused',
      segments: segments,
      distractions: session.distractions,
      deviceId: session.deviceId,
      deviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: now,
      nextBreakAtTotalMinutes: session.nextBreakAtTotalMinutes,
      breakOffers: session.breakOffers,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    final pausedSession = updatedSessions[idx];

    state = state.copyWith(
      focus: FocusState(
        activeSessionId:
            null, // No active session matches web behavior usually, or keep it set but paused? Web clears active.
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    // Pausing is a recovery signal.
    final recovered = FatigueService.fatigueRecoveryForPause();
    if (recovered > 0 && state.fatigue > 0) {
      state = state.copyWith(
        fatigue: FatigueService.clamp(
          state.fatigue - recovered,
          maxFatigue: state.maxFatigue,
        ),
      );
    }

    _logFocusEvent(
      type: 'focus_pause',
      questId: pausedSession.questId,
      sessionId: pausedSession.id,
      atMs: now,
    );

    _syncPausedReminderForSession(pausedSession);
    // Live-session updates sync via active_session.json; avoid bulk Drive rewrites.
    _saveUserStats(markDirtyForSync: false);
    _scheduleActiveSessionSyncUpdate();

    _safeUnawaited(() => FocusShieldService.instance.setFocusActive(false));
  }

  void abandonMission(String sessionId) {
    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == sessionId);
    if (idx == -1) return;

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    final session = updatedSessions[idx];

    // If it was active, clear active
    String? newActiveId = focus.activeSessionId;
    if (newActiveId == sessionId) {
      newActiveId = null;
    }

    // Close last segment if still running so UI freezes elapsed time.
    final now = DateTime.now().millisecondsSinceEpoch;
    final segments = List<FocusSegment>.from(session.segments);
    if (segments.isNotEmpty && segments.last.endMs == null) {
      segments.last = FocusSegment(startMs: segments.last.startMs, endMs: now);
    }

    // Update status
    updatedSessions[idx] = FocusOpenSession(
      id: session.id,
      questId: session.questId,
      heading: session.heading,
      createdAt: session.createdAt,
      status: 'abandoned',
      segments: segments,
      distractions: session.distractions,
      deviceId: session.deviceId,
      deviceLabel: session.deviceLabel,
      lastHeartbeatAtMs: session.lastHeartbeatAtMs,
      nextBreakAtTotalMinutes: session.nextBreakAtTotalMinutes,
      breakOffers: session.breakOffers,
      breaksTaken: session.breaksTaken,
      breaksSkipped: session.breaksSkipped,
    );

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: newActiveId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    // Mission is no longer paused/runnable; clear any paused reminder.
    _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(sessionId));

    _logFocusEvent(
      type: 'mission_abandon',
      questId: session.questId,
      sessionId: session.id,
      atMs: now,
    );
    // Live-session updates sync via active_session.json; avoid bulk Drive rewrites.
    _saveUserStats(markDirtyForSync: false);
    _scheduleActiveSessionSyncUpdate();

    if (newActiveId == null) {
      _safeUnawaited(() => FocusShieldService.instance.setFocusActive(false));
    }
  }

  /// Restores an existing open focus session (Undo helper).
  ///
  /// Replaces the session by id; if not found, this no-ops.
  ///
  /// If [activeSessionId] is provided, it becomes the current active session id.
  /// Paused mission notifications are re-synced based on the restored status.
  void restoreOpenSession(FocusOpenSession session, {String? activeSessionId}) {
    final focus = state.focus;
    final idx = focus.openSessions.indexWhere((s) => s.id == session.id);
    if (idx == -1) return;

    final updatedSessions = List<FocusOpenSession>.from(focus.openSessions);
    updatedSessions[idx] = session;

    // Only set active if the id exists in openSessions.
    String? newActiveId = activeSessionId;
    if (newActiveId != null &&
        !updatedSessions.any((s) => s.id == newActiveId)) {
      newActiveId = null;
    }

    state = state.copyWith(
      focus: FocusState(
        activeSessionId: newActiveId,
        openSessions: updatedSessions,
        history: focus.history,
        settings: focus.settings,
      ),
    );

    _syncPausedReminderForSession(session);
    _saveUserStats();
  }

  void rejoinMission(String missionId) {
    // Resume session associated with this mission/id
    // Logic similar to startFocus but specifically targeting an existing abandoned/paused session
    startFocus(missionId);
  }

  FocusSessionLogEntry? completeMission(String questId, int elapsedMs) {
    // 1. Find session and close it
    final focus = state.focus;
    // Note: questId passed here might be the session ID for custom sessions, or quest ID for quests.
    // Logic: find open session
    final sessionIdx = focus.openSessions.indexWhere(
      (s) => s.id == questId || s.questId == questId,
    );
    Quest? quest;
    try {
      quest = state.quests.firstWhere((q) => q.id == questId);
    } catch (_) {}

    FocusSessionLogEntry? completedLog;

    if (sessionIdx != -1) {
      final session = focus.openSessions[sessionIdx];
      final now = DateTime.now().millisecondsSinceEpoch;

      // Session is being closed: clear any notifications linked to it.
      _safeUnawaited(() => NotificationService.instance.cancelPausedMissionReminder(session.id));
      if (!session.questId.startsWith('custom-')) {
        _safeUnawaited(() => NotificationService.instance.cancelDueDateReminder(session.questId));
      }

      // Close segment if running
      final segments = List<FocusSegment>.from(session.segments);
      if (segments.isNotEmpty && segments.last.endMs == null) {
        segments.last = FocusSegment(
          startMs: segments.last.startMs,
          endMs: now,
        );
      }

      // Create log
      final minutes = (elapsedMs / 60000).ceil();
      final isCustomSession =
          session.questId.startsWith('custom-') ||
          questId.startsWith('custom-');
      const customBaseXpPerMinute = 1;

      // Fatigue gain from focus time (applied once, on completion).
      final focusFatigueGain = FatigueService.fatigueGainForFocusMinutes(
        minutes,
        maxFatigue: state.maxFatigue,
      );

      // "AI director" fatigue adjustment based on the mission type.
      // - Hard missions push fatigue up slightly.
      // - Rest/recovery missions can reduce fatigue a bit.
      // Kept conservative + deterministic.
      int directorDelta = 0;
      if (quest != null) {
        final textScore = _scoreFromText('${quest.title} ${quest.description}');

        // Recovery-leaning missions (sleep/rest/health) reduce fatigue a bit.
        final vitDominant =
            textScore.vit >= textScore.str &&
            textScore.vit >= textScore.agi &&
            textScore.vit >= textScore.per &&
            textScore.vit >= textScore.intStat;
        if (vitDominant && minutes <= 45) {
          directorDelta -= min(4, 1 + (textScore.vit / 6).floor());
        }

        // Intense missions add a small bump.
        switch (quest.difficulty.toUpperCase()) {
          case 'S':
            directorDelta += 2;
            break;
          case 'A':
            directorDelta += 1;
            break;
        }

        // Long sessions: small extra if already fatigued.
        final fatiguePct = state.maxFatigue <= 0
            ? 0.0
            : (state.fatigue / state.maxFatigue);
        if (minutes >= 75 && fatiguePct >= 0.65) {
          directorDelta += 1;
        }
      }

      final fatigueAfterGain = FatigueService.clamp(
        state.fatigue + focusFatigueGain + directorDelta,
        maxFatigue: state.maxFatigue,
      );

      final Map<String, int?> breakdown = quest != null
          ? _calculateMissionXpBreakdown(actualMinutes: minutes, quest: quest)
          : <String, int?>{
              'base': max(1, minutes) * customBaseXpPerMinute,
              'bonus': 0,
              'penalty': 0,
              'total': max(1, minutes) * customBaseXpPerMinute,
              'expected': null,
              'delta': null,
            };

      final rawTotalXp = (breakdown['total'] ?? 0);
      final adjustedTotalXp = _applyFocusXpFatigue(
        rawTotalXp,
        fatigueOverride: fatigueAfterGain,
      );

      final log = FocusSessionLogEntry(
        id: session.id,
        questId: session.questId,
        startedAt: session.createdAt,
        endedAt: now,
        segments: segments,
        totalMs: elapsedMs,
        earnedExp: adjustedTotalXp,
        expectedMinutes: quest != null ? breakdown['expected'] : null,
        deltaMinutes: quest != null ? breakdown['delta'] : null,
        baseXp: breakdown['base'],
        bonusXp: breakdown['bonus'],
        penaltyXp: breakdown['penalty'],
        difficulty: quest?.difficulty ?? (isCustomSession ? 'CUSTOM' : null),
        questTitle:
            quest?.title ??
            (isCustomSession
                ? (session.heading?.trim().isNotEmpty == true
                      ? session.heading!.trim()
                      : 'Custom Session')
                : null),
      );

      completedLog = log;

      _logFocusEvent(
        type: 'focus_complete',
        questId: session.questId,
        sessionId: session.id,
        atMs: now,
        value: log.earnedExp,
      );

      // Remove from open sessions, add to history
      final newOpen = List<FocusOpenSession>.from(focus.openSessions)
        ..removeAt(sessionIdx);
      final newHistory = List<FocusSessionLogEntry>.from(focus.history)
        ..add(log);

      // Apply focus state + fatigue gain + MP drain in one commit.
      final mpDrain = FatigueService.mpDrainForFocusCompletion(
        minutes: minutes,
        fatigue: fatigueAfterGain,
        maxFatigue: state.maxFatigue,
      );
      final nextMp = (mpDrain > 0) ? max(0, state.mp - mpDrain) : state.mp;

      state = state.copyWith(
        focus: FocusState(
          activeSessionId: null,
          openSessions: newOpen,
          history: newHistory,
          settings: focus.settings,
        ),
        fatigue: fatigueAfterGain,
        mp: nextMp,
      );

      if (quest == null || questId.startsWith('custom-')) {
        addExp(log.earnedExp);
      }
    }

    // 2. Mark quest complete if it is a quest
    if (!questId.startsWith('custom-')) {
      final minutes = (elapsedMs / 60000).ceil();
      final breakdown = quest != null
          ? _calculateMissionXpBreakdown(actualMinutes: minutes, quest: quest)
          : null;
      completeQuest(
        questId,
        totalMinutes: minutes,
        earnedExpOverride: breakdown != null ? breakdown['total'] : null,
      );
    }
    _saveUserStats();
    _scheduleActiveSessionSyncUpdate();

    _safeUnawaited(() => FocusShieldService.instance.setFocusActive(false));

    return completedLog;
  }
}
