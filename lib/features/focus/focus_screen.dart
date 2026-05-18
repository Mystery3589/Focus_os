import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/models/focus_session.dart';
import '../../shared/models/quest.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/screen_header.dart';
import '../../shared/services/white_noise_library_service.dart';
import '../../shared/services/flip_clock_sound_service.dart';
import '../../shared/services/mission_description_ai_service.dart';
import '../../shared/providers/device_identity_provider.dart';
import '../../shared/providers/active_focus_session_sync_provider.dart';
import '../../shared/models/active_focus_session_sync.dart';
import '../../shared/services/haptics_service.dart';
import 'widgets/focus_ambient_background.dart';

class FocusScreen extends ConsumerStatefulWidget {
  final String? initialMissionId;
  final String? initialCustomHeading;
  final bool autoStartCustom;

  const FocusScreen({
    super.key,
    this.initialMissionId,
    this.initialCustomHeading,
    this.autoStartCustom = false,
  });

  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  Timer? _timer;
  int _now = DateTime.now().millisecondsSinceEpoch;
  int _lastAutoBreakCheckAtMs = 0;
  bool _breakDialogOpen = false;
  String _selectedMissionId = "";
  // Quest/custom id chosen in the UI.
  // NOTE: Focus sessions themselves are keyed by a session id (often a UUID).
  // Keep them separate so we never pass a session id into startFocus(), which
  // expects a quest/custom id.
  String _selectedSessionId = "";
  bool _setupOpen = true;
  bool _toolsOpen = false;
  final TextEditingController _customSessionController =
      TextEditingController();
  final TextEditingController _pomoFocusController = TextEditingController();
  final TextEditingController _pomoBreakController = TextEditingController();
  final TextEditingController _breakMinIntervalController =
      TextEditingController();
  final TextEditingController _breakMaxIntervalController =
      TextEditingController();
  final TextEditingController _breakMinutesController = TextEditingController();
  final TextEditingController _breakSkipBonusXpController =
      TextEditingController();
  ProviderSubscription<WhiteNoiseSettings>? _whiteNoiseSub;

  @override
  void initState() {
    super.initState();
    _startTimer();

    // Keep the local UI state in sync with settings changes.
    // (Playback is controlled globally by the app shell in main.dart.)
    _whiteNoiseSub = ref.listenManual<WhiteNoiseSettings>(
      userProvider.select((s) => s.focus.settings.whiteNoise),
      (previous, next) {
        // no-op: we just want rebuilds when settings change
      },
    );

    // Auto-select mission if provided or active
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final userStats = ref.read(userProvider);

      final initialHeading = widget.initialCustomHeading?.trim();
      final hasInitialHeading =
          initialHeading != null && initialHeading.isNotEmpty;

      // Optional: quick-start a custom session (used by app icon quick actions).
      if (widget.initialMissionId == null && hasInitialHeading) {
        if (_customSessionController.text != initialHeading) {
          _customSessionController.text = initialHeading;
        }

        if (widget.autoStartCustom) {
          final customId = 'custom-${const Uuid().v4()}';
          final ok = ref
              .read(userProvider.notifier)
              .startFocus(customId, heading: initialHeading);
          if (ok) {
            if (!mounted) return;
            _selectedMissionId = customId;
            setState(() {});
            return;
          }
        }
      }

      if (widget.initialMissionId != null &&
          widget.initialMissionId!.isNotEmpty) {
        _selectedMissionId = widget.initialMissionId!;
        _selectedSessionId = '';
        // Auto-start logic could go here if desired, replicating web app behavior
        _checkAutoStart(userStats);
      } else if (userStats.focus.activeSessionId != null) {
        final activeId = userStats.focus.activeSessionId!;
        final activeSession = userStats.focus.openSessions
            .cast<FocusOpenSession?>()
            .firstWhere((s) => s?.id == activeId, orElse: () => null);
        _selectedSessionId = activeId;
        _selectedMissionId =
            activeSession?.questId ??
            (activeId.startsWith('custom-') ? activeId : '');
      } else if (userStats.quests.isNotEmpty) {
        // Optional: default to first quest or empty
        // _selectedMissionId = userStats.quests.first.id;
      }
      if (!mounted) return;
      setState(() {});
    });
  }

  void _checkAutoStart(UserStats userStats) {
    // If no session exists for this mission, auto start
    // Logic can be complex, simplifying for now: user clicks start manually or we auto-trigger provider
    final existingSession = userStats.focus.openSessions
        .cast<FocusOpenSession?>()
        .firstWhere(
          (s) => s?.questId == widget.initialMissionId,
          orElse: () => null,
        );

    if (existingSession == null) {
      final ok = ref
          .read(userProvider.notifier)
          .startFocus(widget.initialMissionId!);
      if (!ok) return;
      if (!mounted) return;
      final activeId = ref.read(userProvider).focus.activeSessionId;
      setState(() {
        _selectedMissionId = widget.initialMissionId!;
        _selectedSessionId = activeId ?? '';
        _setupOpen = false;
      });
    } else {
      _selectedMissionId = existingSession.questId;
      _selectedSessionId = existingSession.id;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _whiteNoiseSub?.close();
    _whiteNoiseSub = null;
    _customSessionController.dispose();
    _pomoFocusController.dispose();
    _pomoBreakController.dispose();
    _breakMinIntervalController.dispose();
    _breakMaxIntervalController.dispose();
    _breakMinutesController.dispose();
    _breakSkipBonusXpController.dispose();
    super.dispose();
  }

  void _startTimer() {
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        final now = DateTime.now().millisecondsSinceEpoch;
        setState(() {
          _now = now;
        });

        // Auto-suggest breaks during running sessions (deterministic scheduling
        // is handled in the provider; we just poll at a safe cadence).
        if (!_breakDialogOpen && (now - _lastAutoBreakCheckAtMs) >= 15000) {
          _lastAutoBreakCheckAtMs = now;
          unawaited(_maybeOfferBreakWhileRunning());
        }
      }
    });
  }

  String _formatHm(int atMs) {
    final d = DateTime.fromMillisecondsSinceEpoch(atMs);
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Future<void> _showDistractionLogDialog(
    WidgetRef ref,
    FocusOpenSession session,
  ) async {
    if (!mounted) return;

    final controller = TextEditingController();
    const suggestions = <String>[
      'Phone',
      'Chat',
      'Email',
      'Noise',
      'Snack',
      'Other',
    ];

    String? note;
    try {
      note = await showDialog<String>(
        context: context,
        barrierDismissible: true,
        builder: (context) {
          final t = Theme.of(context).textTheme;
          return AlertDialog(
            backgroundColor: AppTheme.background,
            title: Text(
              'Log distraction',
              style: (t.titleMedium ?? const TextStyle()).copyWith(
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Capture a quick note so you can come back to it later.',
                  style: (t.bodySmall ?? const TextStyle()).copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final s in suggestions)
                      ActionChip(
                        label: Text(s),
                        onPressed: () {
                          if (s == 'Other') return;
                          controller.text = s;
                          controller.selection = TextSelection.collapsed(
                            offset: controller.text.length,
                          );
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    hintText: 'e.g. “Phone: reply to Alex”',
                  ),
                  style: const TextStyle(color: AppTheme.textPrimary),
                  onSubmitted: (_) {
                    final v = controller.text.trim();
                    if (v.isEmpty) return;
                    Navigator.of(context).pop(v);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  final v = controller.text.trim();
                  if (v.isEmpty) {
                    Navigator.of(context).pop();
                    return;
                  }
                  Navigator.of(context).pop(v);
                },
                icon: const Icon(LucideIcons.plus, size: 16),
                label: const Text('Log'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.black,
                ),
              ),
            ],
          );
        },
      );
    } finally {
      controller.dispose();
    }

    final cleaned = (note ?? '').trim();
    if (cleaned.isEmpty) return;

    ref
        .read(userProvider.notifier)
        .addDistractionNote(session.id, text: cleaned);
    if (!mounted) return;
    AppToast.show(
      context,
      message: 'Distraction logged.',
      icon: LucideIcons.bookmark,
      duration: const Duration(seconds: 2),
    );
  }

  Future<void> _maybeOfferBreakWhileRunning() async {
    if (!mounted) return;

    final user = ref.read(userProvider);
    if (!user.focus.settings.aiDirector.allowBreakOffersDuringRunning) return;
    final activeId = user.focus.activeSessionId;
    if (activeId == null) return;

    FocusOpenSession? session;
    try {
      session = user.focus.openSessions.firstWhere((s) => s.id == activeId);
    } catch (_) {
      session = null;
    }
    if (session == null) return;
    if (session.status != 'running') return;

    await _maybeOfferBreak(ref, session, allowDuringRunning: true);
  }

  String _formatDuration(int ms) {
    if (ms < 0) ms = 0;
    final totalSeconds = (ms / 1000).floor();
    final hours = (totalSeconds / 3600).floor();
    final minutes = ((totalSeconds % 3600) / 60).floor();
    final seconds = totalSeconds % 60;

    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return "$hh:$mm:$ss";
  }

  Future<void> _showSessionSummarySheet(FocusSessionLogEntry log) async {
    if (!mounted) return;

    final rootContext = context;
    final title = (log.questTitle ?? '').trim().isNotEmpty
        ? log.questTitle!.trim()
        : 'Focus session';
    final actualMinutes = math.max(0, (log.totalMs / 60000).ceil());
    final expected = log.expectedMinutes;
    final delta = log.deltaMinutes;

    String? deltaLabel;
    if (expected != null && expected > 0 && delta != null) {
      if (delta == 0) {
        deltaLabel = 'On target';
      } else if (delta > 0) {
        deltaLabel = '${delta}m under target';
      } else {
        deltaLabel = '${(-delta)}m over target';
      }
    }

    await showModalBottomSheet<void>(
      context: rootContext,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.cardBg,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(18),
              ),
              border: Border.all(color: AppTheme.borderColor),
            ),
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: AppTheme.borderColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.checkCircle2,
                      color: AppTheme.primary,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'Session complete',
                        style: TextStyle(
                          color: AppTheme.primary,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(sheetContext).pop(),
                      icon: const Icon(
                        LucideIcons.x,
                        color: AppTheme.textSecondary,
                      ),
                      visualDensity: VisualDensity.compact,
                      tooltip: 'Close',
                    ),
                  ],
                ),
                Text(
                  title,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _SummaryKpi(
                              label: 'Duration',
                              value: _formatDuration(log.totalMs),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _SummaryKpi(
                              label: 'Progress',
                              value: '+${log.earnedExp}',
                            ),
                          ),
                        ],
                      ),
                      if (expected != null && expected > 0) ...[
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Expected: ${expected}m',
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            if (deltaLabel != null)
                              Text(
                                deltaLabel,
                                style: TextStyle(
                                  color: (delta ?? 0) < 0
                                      ? Colors.redAccent
                                      : AppTheme.primary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                          ],
                        ),
                      ],
                      const SizedBox(height: 10),
                      Text(
                        'Logged $actualMinutes minute${actualMinutes == 1 ? '' : 's'}',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: CyberButton(
                        text: 'Back',
                        variant: CyberButtonVariant.outline,
                        icon: LucideIcons.chevronLeft,
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (!rootContext.mounted) return;
                          if (rootContext.canPop()) {
                            rootContext.pop();
                          } else {
                            rootContext.go('/');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: CyberButton(
                        text: 'Analytics',
                        variant: CyberButtonVariant.primary,
                        icon: LucideIcons.lineChart,
                        onPressed: () {
                          Navigator.of(sheetContext).pop();
                          if (!rootContext.mounted) return;
                          rootContext.go('/stats');
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CyberButton(
                  text: 'Start another focus',
                  fullWidth: true,
                  variant: CyberButtonVariant.outline,
                  icon: LucideIcons.play,
                  onPressed: () => Navigator.of(sheetContext).pop(),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  ({String hh, String mm, String ss}) _durationParts(int ms) {
    if (ms < 0) ms = 0;
    final totalSeconds = (ms / 1000).floor();
    final hours = (totalSeconds / 3600).floor();
    final minutes = ((totalSeconds % 3600) / 60).floor();
    final seconds = totalSeconds % 60;
    final hh = hours.toString().padLeft(2, '0');
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    return (hh: hh, mm: mm, ss: ss);
  }

  TextStyle _timerTextStyle(BuildContext context, {double fontSize = 64}) {
    final t = Theme.of(context).textTheme;
    final base = (t.displayLarge ?? const TextStyle()).copyWith(
      fontSize: fontSize,
      height: 0.95,
      fontWeight: FontWeight.w800,
      letterSpacing: 1.0,
      color: AppTheme.textPrimary,
    );

    return AppTheme.tabularFigures(base);
  }

  int _calculateElapsed(FocusOpenSession? session) {
    if (session == null) return 0;

    final nowMs = _now;
    final status = session.status;
    // When paused/abandoned, segments *should* be fully closed. If we ever
    // encounter an open-ended segment while not running (e.g. due to a sync or
    // persistence hiccup), never use `_now` as it would keep the timer ticking.
    // Instead cap at a stable "last known" timestamp.
    int pausedCapMs = nowMs;
    if (status != 'running') {
      final hb = session.lastHeartbeatAtMs;
      if (hb != null && hb > 0) {
        pausedCapMs = hb;
      } else {
        var maxEnd = 0;
        for (final seg in session.segments) {
          final end = seg.endMs;
          if (end != null && end > maxEnd) maxEnd = end;
        }
        pausedCapMs = maxEnd > 0 ? maxEnd : session.createdAt;
      }
    }

    int total = 0;
    for (final segment in session.segments) {
      final end = segment.endMs ?? (status == 'running' ? nowMs : pausedCapMs);
      final effectiveEnd = end < segment.startMs ? segment.startMs : end;
      final delta = effectiveEnd - segment.startMs;
      if (delta > 0) total += delta;
    }
    return total;
  }

  Future<void> _maybeOfferBreak(
    WidgetRef ref,
    FocusOpenSession session, {
    bool force = false,
    bool issued = false,
    bool allowDuringRunning = false,
  }) async {
    if (_breakDialogOpen) return;
    final offer = ref
        .read(userProvider.notifier)
        .offerBreakForSession(
          session.id,
          force: force,
          issued: issued,
          allowDuringRunning: allowDuringRunning,
        );
    if (offer == null) return;
    if (!mounted) return;
    _breakDialogOpen = true;

    final breakMinutes = offer.breakMinutes;
    final bonusXp = offer.skipBonusXp;
    final why = offer.reason;

    bool? take;
    try {
      take = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (context) {
          final t = Theme.of(context).textTheme;
          return AlertDialog(
            backgroundColor: AppTheme.background,
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    'Break time?',
                    style: (t.titleMedium ?? const TextStyle()).copyWith(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (why != null && why.trim().isNotEmpty)
                  Tooltip(
                    message: why.trim(),
                    triggerMode: TooltipTriggerMode.tap,
                    child: IconButton(
                      onPressed: () {},
                      icon: const Icon(
                        LucideIcons.info,
                        size: 18,
                        color: AppTheme.textSecondary,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bonusXp > 0
                      ? 'Take a $breakMinutes minute break, or skip for a bonus.'
                      : 'Take a $breakMinutes minute break?',
                  style: (t.bodyMedium ?? const TextStyle()).copyWith(
                    color: AppTheme.textSecondary,
                  ),
                ),
                if (why != null && why.trim().isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Why: ${why.trim()}',
                    style: (t.bodySmall ?? const TextStyle()).copyWith(
                      color: AppTheme.textSecondary.withValues(alpha: 0.9),
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(null),
                child: const Text('Later'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(bonusXp > 0 ? 'Skip (bonus)' : 'Skip'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(context).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.black,
                ),
                child: const Text('Take break'),
              ),
            ],
          );
        },
      );
    } finally {
      _breakDialogOpen = false;
    }

    if (take == null) return;
    final notifier = ref.read(userProvider.notifier);
    if (take) {
      notifier.recordBreakTaken(session.id);
      if (mounted) {
        AppToast.show(context, message: 'Break started ($breakMinutes min).');
      }
    } else {
      notifier.recordBreakSkipped(session.id);
      if (mounted && bonusXp > 0) {
        AppToast.show(context, message: 'Break skipped.');
      }
    }
  }

  Future<void> _showAiPreflightForQuest(Quest quest) async {
    if (!mounted) return;

    // Show a simple blocking loader to keep the UI feeling responsive.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return const AlertDialog(
          backgroundColor: AppTheme.background,
          content: Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppTheme.primary,
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Generating preflight…',
                  style: TextStyle(color: AppTheme.textPrimary),
                ),
              ),
            ],
          ),
        );
      },
    );

    String text;
    try {
      text = await MissionDescriptionAiService.enhance(
        title: quest.title,
        description: quest.description,
        expectedMinutes: quest.expectedMinutes,
      );
    } catch (_) {
      text = '';
    }

    if (!mounted) return;
    Navigator.of(context).pop();

    final cleaned = text.trim();
    if (cleaned.isEmpty) {
      AppToast.show(
        context,
        message: 'Could not generate a preflight right now.',
      );
      return;
    }

    final send = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        final t = Theme.of(context).textTheme;
        return AlertDialog(
          backgroundColor: AppTheme.background,
          title: Text(
            'AI Preflight',
            style: (t.titleMedium ?? const TextStyle()).copyWith(
              color: AppTheme.textPrimary,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SingleChildScrollView(
            child: Text(
              cleaned,
              style: (t.bodyMedium ?? const TextStyle()).copyWith(
                color: AppTheme.textSecondary,
                height: 1.35,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Close'),
            ),
            ElevatedButton.icon(
              onPressed: () => Navigator.of(context).pop(true),
              icon: const Icon(LucideIcons.inbox, size: 16),
              label: const Text('Send to Inbox'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        );
      },
    );

    if (send == true) {
      final msg = 'AI Preflight — ${quest.title}\n\n$cleaned';
      ref
          .read(userProvider.notifier)
          .pushAiInboxMessage(msg, read: false, setPending: false);
      if (!mounted) return;
      AppToast.show(context, message: 'Preflight sent to AI Inbox.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final userStats = ref.watch(userProvider);
    final identity = ref.watch(deviceIdentityProvider).valueOrNull;
    final myDeviceId = identity?.id;
    final focusState = userStats.focus;
    final missions = userStats.quests.where((q) => !q.completed).toList();
    final remoteActive = ref.watch(activeFocusSessionSyncProvider);

    // Determine active/selected session
    // Logic: Look for open session matching selectedMissionId (which could be a questId OR a sessionId for custom)
    // The web app sometimes uses questId as sessionId for quests, but here we generate UUIDs?
    // Let's check provider logic. Provider: startFocus(missionId) -> assigns id=missionId if not custom?
    // Checking `startFocus` in UserProvider:
    // It creates `id: isCustom ? "custom-..." : missionId`.
    // So `_selectedMissionId` usually equals the session ID for quests.

    FocusOpenSession? selectedSession;
    // Prefer explicit session id when we have one.
    if (_selectedSessionId.isNotEmpty) {
      try {
        selectedSession = focusState.openSessions.firstWhere(
          (s) => s.id == _selectedSessionId,
        );
      } catch (_) {
        selectedSession = null;
      }
    }

    // Fallback: custom sessions may use the same id as questId.
    if (selectedSession == null && _selectedMissionId.isNotEmpty) {
      try {
        selectedSession = focusState.openSessions.firstWhere(
          (s) => s.id == _selectedMissionId,
        );
      } catch (_) {
        selectedSession = null;
      }
    }

    // Fallback: find by quest id.
    if (selectedSession == null && _selectedMissionId.isNotEmpty) {
      try {
        selectedSession = focusState.openSessions.firstWhere(
          (s) => s.questId == _selectedMissionId,
        );
      } catch (_) {
        selectedSession = null;
      }
    }

    final ActiveFocusSessionSyncState? remoteForSelected =
        (selectedSession != null &&
            remoteActive != null &&
            remoteActive.sessionId == selectedSession.id)
        ? remoteActive
        : null;

    final effectiveSessionDeviceId =
        remoteForSelected?.controlledByDeviceId ?? selectedSession?.deviceId;
    final effectiveStatus =
        remoteForSelected?.status ?? selectedSession?.status;

    final isOwnedHere = (myDeviceId == null || effectiveSessionDeviceId == null)
        ? true
        : effectiveSessionDeviceId == myDeviceId;

    final isRunning = effectiveStatus == 'running' && isOwnedHere;
    final isRunningRemote = effectiveStatus == 'running' && !isOwnedHere;
    final isPaused = effectiveStatus == 'paused';
    final isAbandoned = selectedSession?.status == 'abandoned';

    final ambientMode = isRunningRemote
        ? FocusAmbientMode.runningRemote
        : (isRunning
              ? FocusAmbientMode.running
              : (isPaused ? FocusAmbientMode.paused : FocusAmbientMode.idle));

    final showSetupSection = !isRunning && !isPaused && !isRunningRemote;

    final timerAccent = isPaused
        ? AppTheme.secondary
        : (isRunning ? Colors.greenAccent : AppTheme.primary);

    // Timer values
    final elapsedMs = (remoteForSelected != null && remoteForSelected.isRunning)
        ? remoteForSelected.elapsedMsAt(_now)
        : _calculateElapsed(selectedSession);
    final settings = focusState.settings;
    final controlsLocked = settings.lockControls;
    final focusGoalMs = settings.pomodoro.focusMinutes * 60 * 1000;
    // Pomo logic: countdown. Stopwatch: count up.
    final displayMs = settings.mode == 'pomodoro'
        ? (focusGoalMs - elapsedMs).clamp(0, double.infinity).toInt()
        : elapsedMs;

    // Keep text fields in sync (without recreating controllers every build)
    if (!isRunning && !isPaused && !isRunningRemote) {
      final focusText = settings.pomodoro.focusMinutes.toString();
      if (_pomoFocusController.text != focusText) {
        _pomoFocusController.text = focusText;
      }
      final breakText = settings.pomodoro.breakMinutes.toString();
      if (_pomoBreakController.text != breakText) {
        _pomoBreakController.text = breakText;
      }

      final b = settings.breaks;
      final minI = b.minIntervalMinutes.toString();
      if (_breakMinIntervalController.text != minI) {
        _breakMinIntervalController.text = minI;
      }
      final maxI = b.maxIntervalMinutes.toString();
      if (_breakMaxIntervalController.text != maxI) {
        _breakMaxIntervalController.text = maxI;
      }
      final breakM = b.breakMinutes.toString();
      if (_breakMinutesController.text != breakM) {
        _breakMinutesController.text = breakM;
      }
      final bonus = b.skipBonusXp.toString();
      if (_breakSkipBonusXpController.text != bonus) {
        _breakSkipBonusXpController.text = bonus;
      }
    }

    final titleText = _resolveSessionTitle(
      missions: missions,
      selectedSession: selectedSession,
      selectedMissionId: _selectedMissionId,
      customHeading: _customSessionController.text,
    );

    final focusShieldSupported =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.windows);
    final distractionControls = userStats.distractionControls;

    return Scaffold(
      appBar: PremiumAppBar(
        icon: LucideIcons.timer,
        title: 'Focus',
        subtitle: titleText.isNotEmpty ? titleText : 'One mission at a time',
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        actions: const [AiInboxBellAction()],
      ),
      body: Stack(
        children: [
          Positioned.fill(child: FocusAmbientBackground(mode: ambientMode)),
          PageEntrance(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(bottom: 96),
              child: PageContainer(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Timer hero: the only primary surface in this screen.
                    CyberCard(
                      padding: AppTheme.cardPaddingStandard,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Builder(
                            builder: (context) {
                              final t = Theme.of(context).textTheme;
                              final status = isRunningRemote
                                  ? 'Running on another device'
                                  : isRunning
                                  ? 'Running'
                                  : isPaused
                                  ? 'Paused'
                                  : 'Ready';
                              return Row(
                                children: [
                                  const Icon(
                                    LucideIcons.timer,
                                    size: 16,
                                    color: AppTheme.primary,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Focus timer',
                                      style: (t.labelLarge ?? const TextStyle())
                                          .copyWith(
                                            color: AppTheme.primary,
                                            fontWeight: FontWeight.w900,
                                            letterSpacing: 0.6,
                                          ),
                                    ),
                                  ),
                                  Text(
                                    status,
                                    style: (t.bodySmall ?? const TextStyle())
                                        .copyWith(
                                          color: AppTheme.textSecondary,
                                        ),
                                  ),
                                  if (controlsLocked &&
                                      (isRunning || isPaused)) ...[
                                    const SizedBox(width: 8),
                                    const Icon(
                                      LucideIcons.lock,
                                      size: 14,
                                      color: AppTheme.textSecondary,
                                    ),
                                  ],
                                ],
                              );
                            },
                          ),
                          if (titleText.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              titleText,
                              style: const TextStyle(
                                fontSize: 16,
                                color: AppTheme.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                            ),
                          ],
                          if (isPaused) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.secondary.withValues(
                                  alpha: 0.10,
                                ),
                                border: Border.all(
                                  color: AppTheme.secondary.withValues(
                                    alpha: 0.35,
                                  ),
                                ),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    LucideIcons.pauseCircle,
                                    size: 18,
                                    color: AppTheme.secondary,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Paused',
                                          style: Theme.of(context)
                                              .textTheme
                                              .labelLarge
                                              ?.copyWith(
                                                color: AppTheme.secondary,
                                                fontWeight: FontWeight.w900,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        const Text(
                                          'Timer is frozen. Resume when ready.',
                                          style: TextStyle(
                                            color: AppTheme.textSecondary,
                                            fontSize: 12,
                                            height: 1.2,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Center(
                            child: Builder(
                              builder: (context) {
                                if (settings.clockStyle == 'flip') {
                                  final p = _durationParts(displayMs);
                                  return _FlipClock(
                                    hh: p.hh,
                                    mm: p.mm,
                                    ss: p.ss,
                                    soundEnabled:
                                        settings.flipClockSoundEnabled,
                                  );
                                }

                                return Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 14,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppTheme.cardBg.withValues(
                                      alpha: 0.55,
                                    ),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                      color: timerAccent.withValues(
                                        alpha: 0.22,
                                      ),
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(
                                          alpha: 0.35,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 8),
                                      ),
                                      BoxShadow(
                                        color: timerAccent.withValues(
                                          alpha: 0.08,
                                        ),
                                        blurRadius: 18,
                                        offset: const Offset(0, 8),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                    _formatDuration(displayMs),
                                    style: _timerTextStyle(
                                      context,
                                      fontSize: 64,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                          if (settings.mode == 'pomodoro')
                            Padding(
                              padding: const EdgeInsets.only(top: 6.0),
                              child: Text(
                                selectedSession == null
                                    ? 'Goal: ${settings.pomodoro.focusMinutes}m'
                                    : "Elapsed: ${_formatDuration(elapsedMs)}  •  Goal: ${settings.pomodoro.focusMinutes}m",
                                textAlign: TextAlign.center,
                                style: AppTheme.tabularFigures(
                                  (Theme.of(context).textTheme.bodySmall ??
                                          const TextStyle())
                                      .copyWith(
                                        color: AppTheme.textSecondary,
                                        fontSize: 12,
                                      ),
                                ),
                              ),
                            ),
                          const SizedBox(height: 16),
                          _buildControls(
                            ref,
                            selectedSession,
                            remoteForSelected,
                            isRunning,
                            isRunningRemote,
                            isPaused,
                            isAbandoned,
                            settings,
                          ),
                        ],
                      ),
                    ),

                    if (showSetupSection) ...[
                      const SizedBox(height: 12),
                      _buildCollapsibleSection(
                        title: 'Setup',
                        icon: LucideIcons.slidersHorizontal,
                        isOpen: _setupOpen,
                        onToggle: () =>
                            setState(() => _setupOpen = !_setupOpen),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Mission selector
                            _buildMissionSelector(missions, false),
                            const SizedBox(height: 14),

                            if (settings.mode == 'pomodoro') ...[
                              const Text(
                                'Intent preset',
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                alignment: WrapAlignment.center,
                                children: [
                                  ChoiceChip(
                                    label: const Text('Deep work'),
                                    selected:
                                        settings.intentPreset == 'deep_work',
                                    onSelected: (_) {
                                      if (settings.intentPreset ==
                                              'deep_work' &&
                                          settings.pomodoro.focusMinutes ==
                                              50 &&
                                          settings.pomodoro.breakMinutes ==
                                              10) {
                                        return;
                                      }
                                      ref
                                          .read(userProvider.notifier)
                                          .updateFocusSettings(
                                            focusState.settings.copyWith(
                                              mode: 'pomodoro',
                                              intentPreset: 'deep_work',
                                              pomodoro: focusState
                                                  .settings
                                                  .pomodoro
                                                  .copyWith(
                                                    focusMinutes: 50,
                                                    breakMinutes: 10,
                                                  ),
                                            ),
                                          );
                                    },
                                    selectedColor: AppTheme.primary,
                                    labelStyle: TextStyle(
                                      color:
                                          settings.intentPreset == 'deep_work'
                                          ? Colors.black
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  ChoiceChip(
                                    label: const Text('Study'),
                                    selected: settings.intentPreset == 'study',
                                    onSelected: (_) {
                                      if (settings.intentPreset == 'study' &&
                                          settings.pomodoro.focusMinutes ==
                                              25 &&
                                          settings.pomodoro.breakMinutes == 5) {
                                        return;
                                      }
                                      ref
                                          .read(userProvider.notifier)
                                          .updateFocusSettings(
                                            focusState.settings.copyWith(
                                              mode: 'pomodoro',
                                              intentPreset: 'study',
                                              pomodoro: focusState
                                                  .settings
                                                  .pomodoro
                                                  .copyWith(
                                                    focusMinutes: 25,
                                                    breakMinutes: 5,
                                                  ),
                                            ),
                                          );
                                    },
                                    selectedColor: AppTheme.primary,
                                    labelStyle: TextStyle(
                                      color: settings.intentPreset == 'study'
                                          ? Colors.black
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  ChoiceChip(
                                    label: const Text('Custom'),
                                    selected: settings.intentPreset == 'custom',
                                    onSelected: (_) {
                                      if (settings.intentPreset == 'custom') {
                                        return;
                                      }
                                      ref
                                          .read(userProvider.notifier)
                                          .updateFocusSettings(
                                            focusState.settings.copyWith(
                                              mode: 'pomodoro',
                                              intentPreset: 'custom',
                                            ),
                                          );
                                    },
                                    selectedColor: AppTheme.primary,
                                    labelStyle: TextStyle(
                                      color: settings.intentPreset == 'custom'
                                          ? Colors.black
                                          : AppTheme.textSecondary,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                            ],

                            // Mode + Pomodoro inputs row
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final wide = constraints.maxWidth >= 900;
                                final showInputs = settings.mode == 'pomodoro';
                                final modeRow = Row(
                                  children: [
                                    _buildModeButton(
                                      settings.mode == 'pomodoro',
                                      "Pomodoro",
                                      () {
                                        ref
                                            .read(userProvider.notifier)
                                            .updateFocusSettings(
                                              focusState.settings.copyWith(
                                                mode: 'pomodoro',
                                              ),
                                            );
                                      },
                                    ),
                                    const SizedBox(width: 10),
                                    _buildModeButton(
                                      settings.mode == 'stopwatch',
                                      "Stopwatch",
                                      () {
                                        ref
                                            .read(userProvider.notifier)
                                            .updateFocusSettings(
                                              focusState.settings.copyWith(
                                                mode: 'stopwatch',
                                              ),
                                            );
                                      },
                                    ),
                                  ],
                                );

                                final inputs = showInputs
                                    ? _buildPomodoroInputs(ref, settings)
                                    : const SizedBox.shrink();

                                if (!wide) {
                                  return Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      modeRow,
                                      if (showInputs) ...[
                                        const SizedBox(height: 12),
                                        inputs,
                                      ],
                                    ],
                                  );
                                }

                                return Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: modeRow),
                                    const SizedBox(width: 16),
                                    if (showInputs)
                                      SizedBox(width: 520, child: inputs),
                                  ],
                                );
                              },
                            ),

                            const SizedBox(height: 14),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              alignment: WrapAlignment.center,
                              children: [
                                ChoiceChip(
                                  label: const Text('Normal'),
                                  selected: settings.clockStyle == 'normal',
                                  onSelected: (_) {
                                    if (settings.clockStyle == 'normal') return;
                                    ref
                                        .read(userProvider.notifier)
                                        .updateFocusSettings(
                                          focusState.settings.copyWith(
                                            clockStyle: 'normal',
                                          ),
                                        );
                                  },
                                  selectedColor: AppTheme.primary,
                                  labelStyle: TextStyle(
                                    color: settings.clockStyle == 'normal'
                                        ? Colors.black
                                        : AppTheme.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                ChoiceChip(
                                  label: const Text('Flip'),
                                  selected: settings.clockStyle == 'flip',
                                  onSelected: (_) {
                                    if (settings.clockStyle == 'flip') return;
                                    ref
                                        .read(userProvider.notifier)
                                        .updateFocusSettings(
                                          focusState.settings.copyWith(
                                            clockStyle: 'flip',
                                          ),
                                        );
                                  },
                                  selectedColor: AppTheme.primary,
                                  labelStyle: TextStyle(
                                    color: settings.clockStyle == 'flip'
                                        ? Colors.black
                                        : AppTheme.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            if (settings.clockStyle == 'flip') ...[
                              const SizedBox(height: 8),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.volume2,
                                    size: 16,
                                    color: AppTheme.textSecondary,
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Flip tick sound',
                                    style: TextStyle(
                                      color: AppTheme.textSecondary,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Switch.adaptive(
                                    value: settings.flipClockSoundEnabled,
                                    onChanged: (v) {
                                      ref
                                          .read(userProvider.notifier)
                                          .updateFocusSettings(
                                            focusState.settings.copyWith(
                                              flipClockSoundEnabled: v,
                                            ),
                                          );
                                    },
                                    activeThumbColor: AppTheme.primary,
                                  ),
                                ],
                              ),
                            ],

                            const SizedBox(height: 14),
                            _buildBreakControls(ref, settings),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),
                    _buildCollapsibleSection(
                      title: 'Session tools',
                      icon: LucideIcons.wrench,
                      isOpen: _toolsOpen,
                      onToggle: () => setState(() => _toolsOpen = !_toolsOpen),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          CyberButton(
                            text: controlsLocked
                                ? 'Unlock controls'
                                : 'Lock controls',
                            fullWidth: true,
                            variant: controlsLocked
                                ? CyberButtonVariant.primary
                                : CyberButtonVariant.outline,
                            icon: controlsLocked
                                ? LucideIcons.unlock
                                : LucideIcons.lock,
                            onPressed: () {
                              ref
                                  .read(userProvider.notifier)
                                  .updateFocusSettings(
                                    settings.copyWith(
                                      lockControls: !controlsLocked,
                                    ),
                                  );
                              if (!mounted) return;
                              AppToast.show(
                                context,
                                message: controlsLocked
                                    ? 'Controls unlocked.'
                                    : 'Controls locked (tap Unlock to re-enable).',
                                icon: controlsLocked
                                    ? LucideIcons.unlock
                                    : LucideIcons.lock,
                                duration: const Duration(seconds: 3),
                              );
                            },
                          ),
                          const SizedBox(height: 12),
                          if (focusShieldSupported) ...[
                            Row(
                              children: [
                                Expanded(
                                  child: CyberButton(
                                    text: distractionControls.enabled
                                        ? 'Focus Shield: ON'
                                        : 'Focus Shield: OFF',
                                    variant: distractionControls.enabled
                                        ? CyberButtonVariant.primary
                                        : CyberButtonVariant.outline,
                                    icon: LucideIcons.shield,
                                    onPressed: () {
                                      ref
                                          .read(userProvider.notifier)
                                          .updateDistractionControls(
                                            distractionControls.copyWith(
                                              enabled:
                                                  !distractionControls.enabled,
                                            ),
                                          );
                                    },
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: CyberButton(
                                    text: 'Configure',
                                    variant: CyberButtonVariant.outline,
                                    icon: LucideIcons.settings,
                                    onPressed: () =>
                                        context.push('/settings/distractions'),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                          ],

                          if (selectedSession != null &&
                              selectedSession.status != 'abandoned' &&
                              !isRunningRemote) ...[
                            CyberButton(
                              text: 'Log distraction',
                              fullWidth: true,
                              variant: CyberButtonVariant.outline,
                              icon: LucideIcons.bookmark,
                              onPressed: () => _showDistractionLogDialog(
                                ref,
                                selectedSession!,
                              ),
                            ),
                            const SizedBox(height: 10),
                            if (selectedSession.distractions.isNotEmpty) ...[
                              Text(
                                'This session: ${selectedSession.distractions.length} note(s)',
                                style: const TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 6),
                              ...selectedSession.distractions.reversed
                                  .take(3)
                                  .map(
                                    (d) => Padding(
                                      padding: const EdgeInsets.only(bottom: 6),
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _formatHm(d.atMs),
                                            style: const TextStyle(
                                              color: AppTheme.textSecondary,
                                              fontSize: 11,
                                              fontFeatures: [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Text(
                                              d.text,
                                              style: const TextStyle(
                                                color: AppTheme.textPrimary,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                              const SizedBox(height: 12),
                            ],
                          ],
                          _buildWhiteNoiseControls(ref, settings),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),
                    _buildRecentSessions(userStats, missions),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsibleSection({
    required String title,
    required IconData icon,
    required bool isOpen,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    final header = InkWell(
      onTap: onToggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Icon(icon, size: 16, color: AppTheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Icon(
              isOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 18,
              color: AppTheme.textSecondary,
            ),
          ],
        ),
      ),
    );

    return CyberCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: child,
            ),
            crossFadeState: isOpen
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 180),
          ),
        ],
      ),
    );
  }

  Widget _buildModeButton(bool isActive, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppTheme.primary : Colors.transparent,
          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isActive ? Colors.black : AppTheme.primary,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  String _basename(String path) {
    final p = path.replaceAll('\\', '/');
    final idx = p.lastIndexOf('/');
    if (idx == -1) return p;
    return p.substring(idx + 1);
  }

  Widget _buildWhiteNoiseControls(WidgetRef ref, FocusSettings settings) {
    final wn = settings.whiteNoise;
    final enabled = wn.enabled && wn.preset != 'off';
    String whiteNoiseNowPlayingLabel(WhiteNoiseSettings w) {
      final p = w.preset;
      if (p == 'rain') return 'Now playing: Rain';
      if (p == 'thunder' || p == 'thunderstorm') {
        return 'Now playing: Thunderstorm';
      }
      if (p == 'custom') {
        final name = (w.customPath == null || w.customPath!.trim().isEmpty)
            ? 'Custom (no file)'
            : _basename(w.customPath!);
        return 'Now playing: Custom — $name';
      }
      return 'Now playing: $p';
    }

    final thunderSelected =
        wn.preset == 'thunder' || wn.preset == 'thunderstorm';

    void setWhiteNoise(WhiteNoiseSettings next) {
      final updated = settings.copyWith(whiteNoise: next);
      ref.read(userProvider.notifier).updateFocusSettings(updated);
    }

    Future<void> pickCustom() async {
      try {
        final res = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: const ['mp3', 'wav', 'm4a', 'aac', 'ogg', 'flac'],
          withData: false,
        );
        final path = res?.files.single.path;
        if (path == null || path.trim().isEmpty) return;
        setWhiteNoise(
          wn.copyWith(enabled: true, preset: 'custom', customPath: path),
        );
      } catch (_) {
        // Non-fatal; picking audio is optional.
      }
    }

    Future<void> saveCustomCopy() async {
      final path = wn.customPath;
      if (path == null || path.trim().isEmpty) return;
      try {
        final saved = await WhiteNoiseLibraryService.instance.saveCustomCopy(
          path,
        );
        if (saved == null || saved.trim().isEmpty) return;
        setWhiteNoise(wn.copyWith(customPath: saved));
        if (!mounted) return;
        AppToast.show(
          context,
          message: 'Custom white noise saved to app storage.',
        );
      } catch (_) {
        // Non-fatal.
      }
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                LucideIcons.cloudRain,
                size: 16,
                color: AppTheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'White noise',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: Icon(
                  enabled ? LucideIcons.pauseCircle : LucideIcons.playCircle,
                  color: AppTheme.primary,
                ),
                tooltip: enabled ? 'Pause white noise' : 'Play white noise',
                onPressed: () {
                  // Make play/pause persistent so it keeps working across pages.
                  setWhiteNoise(
                    wn.copyWith(
                      enabled: !enabled,
                      preset: !enabled
                          ? (wn.preset == 'off' ? 'rain' : wn.preset)
                          : wn.preset,
                    ),
                  );
                },
              ),
              Switch(
                value: enabled,
                onChanged: (v) {
                  setWhiteNoise(
                    wn.copyWith(
                      enabled: v,
                      preset: v
                          ? (wn.preset == 'off' ? 'rain' : wn.preset)
                          : wn.preset,
                    ),
                  );
                },
                activeThumbColor: AppTheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Rain / Thunderstorm are generated offline. Custom lets you pick your own file.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Rain'),
                selected: wn.preset == 'rain',
                onSelected: enabled
                    ? (_) => setWhiteNoise(wn.copyWith(preset: 'rain'))
                    : null,
                selectedColor: AppTheme.primary,
                labelStyle: TextStyle(
                  color: wn.preset == 'rain'
                      ? Colors.black
                      : AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: const Text('Thunderstorm'),
                selected: thunderSelected,
                onSelected: enabled
                    ? (_) => setWhiteNoise(wn.copyWith(preset: 'thunderstorm'))
                    : null,
                selectedColor: AppTheme.primary,
                labelStyle: TextStyle(
                  color: thunderSelected
                      ? Colors.black
                      : AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
              ),
              ChoiceChip(
                label: const Text('Custom'),
                selected: wn.preset == 'custom',
                onSelected: enabled
                    ? (_) {
                        setWhiteNoise(wn.copyWith(preset: 'custom'));
                        if (wn.customPath == null ||
                            wn.customPath!.trim().isEmpty) {
                          pickCustom();
                        }
                      }
                    : null,
                selectedColor: AppTheme.primary,
                labelStyle: TextStyle(
                  color: wn.preset == 'custom'
                      ? Colors.black
                      : AppTheme.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          if (enabled) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  LucideIcons.volume2,
                  size: 16,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 8),
                const Text(
                  'Volume',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Slider(
                    value: wn.volume.clamp(0.0, 1.0),
                    onChanged: (v) => setWhiteNoise(wn.copyWith(volume: v)),
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    activeColor: AppTheme.primary,
                    inactiveColor: AppTheme.borderColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            // Now playing indicator
            Row(
              children: [
                const Icon(
                  LucideIcons.playCircle,
                  size: 14,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    whiteNoiseNowPlayingLabel(wn),
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (enabled && wn.preset == 'custom') ...[
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    wn.customPath == null || wn.customPath!.trim().isEmpty
                        ? 'No file selected'
                        : _basename(wn.customPath!),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton.icon(
                  onPressed: enabled ? pickCustom : null,
                  icon: const Icon(LucideIcons.folderOpen, size: 16),
                  label: const Text('Pick'),
                ),
                const SizedBox(width: 6),
                TextButton.icon(
                  onPressed: enabled ? saveCustomCopy : null,
                  icon: const Icon(LucideIcons.save, size: 16),
                  label: const Text('Save'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBreakControls(WidgetRef ref, FocusSettings settings) {
    final b = settings.breaks;

    void setBreaks(BreakSettings next) {
      ref
          .read(userProvider.notifier)
          .updateFocusSettings(settings.copyWith(breaks: next));
    }

    int? parse(String v) => int.tryParse(v.trim());

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.background.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.coffee, size: 16, color: AppTheme.primary),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Breaks',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Switch(
                value: b.enabled,
                onChanged: (v) => setBreaks(b.copyWith(enabled: v)),
                activeThumbColor: AppTheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Breaks may be offered randomly when you pause (after long intervals).',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Min interval',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: _buildNumInput(
                  controller: _breakMinIntervalController,
                  onSubmitted: (v) {
                    final n = parse(v);
                    if (n == null) return;
                    setBreaks(b.copyWith(minIntervalMinutes: n));
                  },
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Max interval',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: _buildNumInput(
                  controller: _breakMaxIntervalController,
                  onSubmitted: (v) {
                    final n = parse(v);
                    if (n == null) return;
                    setBreaks(b.copyWith(maxIntervalMinutes: n));
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Break minutes',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: _buildNumInput(
                  controller: _breakMinutesController,
                  onSubmitted: (v) {
                    final n = parse(v);
                    if (n == null) return;
                    setBreaks(b.copyWith(breakMinutes: n));
                  },
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Skip bonus',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 90,
                child: _buildNumInput(
                  controller: _breakSkipBonusXpController,
                  onSubmitted: (v) {
                    final n = parse(v);
                    if (n == null) return;
                    setBreaks(b.copyWith(skipBonusXp: n));
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPomodoroInputs(WidgetRef ref, FocusSettings settings) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Pomodoro focus (minutes)",
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
              ),
              const SizedBox(height: 6),
              _buildNumInput(
                controller: _pomoFocusController,
                onSubmitted: (val) {
                  final mins = (int.tryParse(val) ?? 25).clamp(1, 999);
                  ref
                      .read(userProvider.notifier)
                      .updateFocusSettings(
                        settings.copyWith(
                          intentPreset: 'custom',
                          pomodoro: settings.pomodoro.copyWith(
                            focusMinutes: mins,
                          ),
                        ),
                      );
                },
              ),
              const SizedBox(height: 8),
              Text(
                "Max is high (999). We clamp for safety.",
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                "Break (minutes)",
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 10),
              ),
              const SizedBox(height: 6),
              _buildNumInput(
                controller: _pomoBreakController,
                onSubmitted: (val) {
                  final mins = (int.tryParse(val) ?? 5).clamp(1, 999);
                  ref
                      .read(userProvider.notifier)
                      .updateFocusSettings(
                        settings.copyWith(
                          intentPreset: 'custom',
                          pomodoro: settings.pomodoro.copyWith(
                            breakMinutes: mins,
                          ),
                        ),
                      );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildNumInput({
    required TextEditingController controller,
    required void Function(String) onSubmitted,
  }) {
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppTheme.background,
        border: Border.all(color: AppTheme.borderColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Center(
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: AppTheme.textPrimary, fontSize: 14),
          decoration: const InputDecoration(
            border: InputBorder.none,
            isDense: true,
          ),
          onSubmitted: onSubmitted,
        ),
      ),
    );
  }

  Widget _buildMissionSelector(List<Quest> missions, bool disabled) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          "Select Mission",
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.background,
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(4),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: missions.any((m) => m.id == _selectedMissionId)
                  ? _selectedMissionId
                  : (_selectedMissionId.isEmpty ? "" : null),
              dropdownColor: AppTheme.background,
              style: const TextStyle(color: AppTheme.textPrimary),
              hint: const Text(
                "Custom Session",
                style: TextStyle(color: AppTheme.textSecondary),
              ),
              items: [
                const DropdownMenuItem(
                  value: "",
                  child: Text("-- Custom Session --"),
                ),
                ...missions.map(
                  (m) => DropdownMenuItem(
                    value: m.id,
                    child: Text(m.title, overflow: TextOverflow.ellipsis),
                  ),
                ),
              ],
              onChanged: disabled
                  ? null
                  : (val) {
                      setState(() {
                        _selectedMissionId = val ?? "";
                        _selectedSessionId = '';
                      });
                    },
            ),
          ),
        ),
        if (_selectedMissionId.isEmpty) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _customSessionController,
            enabled: !disabled,
            style: const TextStyle(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: "Enter custom session heading...",
              hintStyle: const TextStyle(color: AppTheme.textSecondary),
              filled: true,
              fillColor: AppTheme.background,
              border: OutlineInputBorder(
                borderSide: const BorderSide(color: AppTheme.borderColor),
                borderRadius: BorderRadius.circular(4),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 12,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildControls(
    WidgetRef ref,
    FocusOpenSession? session,
    ActiveFocusSessionSyncState? remoteSync,
    bool isRunning,
    bool isRunningRemote,
    bool isPaused,
    bool isAbandoned,
    FocusSettings settings,
  ) {
    final hapticsEnabled = ref.watch(
      userProvider.select((u) => u.ui.hapticsEnabled),
    );

    void showControlsLockedToast() {
      AppToast.show(
        context,
        message: 'Controls are locked.',
        icon: LucideIcons.lock,
        actionLabel: 'Unlock',
        onAction: () {
          ref
              .read(userProvider.notifier)
              .updateFocusSettings(settings.copyWith(lockControls: false));
        },
        duration: const Duration(seconds: 5),
      );
    }

    if (isAbandoned) {
      return CyberButton(
        text: "Rejoin Mission",
        fullWidth: true,
        icon: LucideIcons.play,
        onPressed: () {
          ref.read(userProvider.notifier).rejoinMission(_selectedMissionId);
        },
      );
    }

    if (isRunningRemote) {
      final deviceLabel =
          (remoteSync?.controlledByDeviceLabel ?? session?.deviceLabel)?.trim();
      final who = (deviceLabel != null && deviceLabel.isNotEmpty)
          ? deviceLabel
          : 'another device';
      final heartbeatAgeMs = (remoteSync != null)
          ? (_now - remoteSync.lastHeartbeatAtMs)
          : null;
      final isStale = heartbeatAgeMs != null && heartbeatAgeMs > 45 * 1000;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CyberCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Running on $who',
                  style: const TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  isStale
                      ? 'Last heartbeat was ${(heartbeatAgeMs / 1000).floor()}s ago. The session may be stale — takeover is likely safe.'
                      : 'You can take over this session here. Time will continue (not restart).',
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          CyberButton(
            text: 'Continue on this device',
            fullWidth: true,
            icon: LucideIcons.arrowRight,
            onPressed: session == null
                ? null
                : () async {
                    if (remoteSync != null && !isStale) {
                      final ok = await showDialog<bool>(
                        context: context,
                        barrierDismissible: true,
                        builder: (context) {
                          return AlertDialog(
                            backgroundColor: AppTheme.background,
                            title: const Text(
                              'Take over session?',
                              style: TextStyle(color: AppTheme.textPrimary),
                            ),
                            content: Text(
                              'This session is still active on $who. Taking over may cause a brief mismatch across devices until the other device stops or times out.',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                height: 1.35,
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(false),
                                child: const Text('Cancel'),
                              ),
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.of(context).pop(true),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.primary,
                                  foregroundColor: Colors.black,
                                ),
                                child: const Text('Take over'),
                              ),
                            ],
                          );
                        },
                      );
                      if (ok != true) return;
                    }
                    unawaited(
                      ref
                          .read(userProvider.notifier)
                          .continueOpenSessionOnThisDevice(session.id),
                    );
                  },
          ),
        ],
      );
    }

    if (isRunning) {
      final locked = settings.lockControls;
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: "Pause",
                  variant: CyberButtonVariant.outline,
                  icon: LucideIcons.pause,
                  onPressed: () async {
                    if (locked) {
                      showControlsLockedToast();
                      return;
                    }
                    if (session == null) return;
                    unawaited(
                      HapticsService.playPause(enabled: hapticsEnabled),
                    );
                    ref.read(userProvider.notifier).pauseFocus();
                    await _maybeOfferBreak(ref, session);
                  },
                ),
              ),
              if (!(_selectedMissionId.startsWith("custom-"))) ...[
                const SizedBox(width: 16),
                Expanded(
                  child: CyberButton(
                    text: "Complete",
                    variant: CyberButtonVariant.primary, // Green usually
                    icon: LucideIcons.check,
                    onPressed: () {
                      if (locked) {
                        showControlsLockedToast();
                        return;
                      }
                      unawaited(
                        HapticsService.playComplete(enabled: hapticsEnabled),
                      );
                      final elapsed = _calculateElapsed(session);
                      // Need to pass questId. If active session is custom, questId might be null or session Id.
                      // Check model.
                      final questId = session!.questId;
                      final log = ref
                          .read(userProvider.notifier)
                          .completeMission(questId, elapsed);
                      if (!mounted) return;
                      if (log != null) {
                        unawaited(_showSessionSummarySheet(log));
                      }
                    },
                  ),
                ),
              ],
              if (_selectedMissionId.startsWith("custom-")) ...[
                const SizedBox(width: 16),
                Expanded(
                  child: CyberButton(
                    text: "End",
                    variant: CyberButtonVariant.outline,
                    icon: LucideIcons.square,
                    onPressed: () {
                      if (locked) {
                        showControlsLockedToast();
                        return;
                      }
                      unawaited(
                        HapticsService.playComplete(enabled: hapticsEnabled),
                      );
                      final elapsed = _calculateElapsed(session);
                      final log = ref
                          .read(userProvider.notifier)
                          .completeMission(session!.id, elapsed);
                      setState(() {
                        _selectedMissionId = "";
                        _selectedSessionId = "";
                        _customSessionController.clear();
                      });
                      if (log != null) {
                        unawaited(_showSessionSummarySheet(log));
                      }
                    },
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          if (!(_selectedMissionId.startsWith("custom-")))
            Row(
              children: [
                Expanded(
                  child: CyberButton(
                    text: "Abandon",
                    variant: CyberButtonVariant.outline,
                    icon: LucideIcons.xCircle,
                    onPressed: session == null
                        ? null
                        : () {
                            if (locked) {
                              showControlsLockedToast();
                              return;
                            }
                            unawaited(_abandonMissionWithUndo(session));
                          },
                  ),
                ),
              ],
            ),
        ],
      );
    }

    if (isPaused) {
      final locked = settings.lockControls;
      return Column(
        children: [
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: "Resume",
                  variant: CyberButtonVariant.primary,
                  icon: LucideIcons.play,
                  onPressed: () {
                    if (locked) {
                      showControlsLockedToast();
                      return;
                    }
                    unawaited(
                      HapticsService.playStart(enabled: hapticsEnabled),
                    );
                    ref
                        .read(userProvider.notifier)
                        .startFocus(_selectedMissionId);
                  },
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: CyberButton(
                  text: _selectedMissionId.startsWith("custom-")
                      ? "End"
                      : "Abandon",
                  variant: CyberButtonVariant.outline,
                  icon: _selectedMissionId.startsWith("custom-")
                      ? LucideIcons.square
                      : LucideIcons.xCircle,
                  onPressed: () {
                    if (locked) {
                      showControlsLockedToast();
                      return;
                    }
                    if (session != null) {
                      if (_selectedMissionId.startsWith("custom-")) {
                        unawaited(
                          HapticsService.playComplete(enabled: hapticsEnabled),
                        );
                        final elapsed = _calculateElapsed(session);
                        final log = ref
                            .read(userProvider.notifier)
                            .completeMission(session.id, elapsed);
                        if (log != null) {
                          unawaited(_showSessionSummarySheet(log));
                        }
                      } else {
                        unawaited(_abandonMissionWithUndo(session));
                        return;
                      }
                    }
                    setState(() {
                      _selectedMissionId = "";
                      _selectedSessionId = "";
                      _customSessionController.clear();
                    });
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CyberButton(
            text: "Issue break",
            fullWidth: true,
            variant: CyberButtonVariant.outline,
            icon: LucideIcons.coffee,
            onPressed: session == null
                ? null
                : () async {
                    if (locked) {
                      showControlsLockedToast();
                      return;
                    }
                    await _maybeOfferBreak(
                      ref,
                      session,
                      force: true,
                      issued: true,
                    );
                  },
          ),
        ],
      );
    }

    // Not running, not paused -> Start
    final isQuestSelected =
        _selectedMissionId.isNotEmpty &&
        !_selectedMissionId.startsWith('custom-');

    Future<bool> confirmCompleteWithoutStarting() async {
      if (!isQuestSelected) return false;

      Quest? quest;
      try {
        quest = ref
            .read(userProvider)
            .quests
            .firstWhere((q) => q.id == _selectedMissionId);
      } catch (_) {}
      if (quest == null) return false;

      final res = await showDialog<bool>(
        context: context,
        barrierDismissible: true,
        builder: (context) {
          return AlertDialog(
            backgroundColor: AppTheme.cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.borderColor),
            ),
            title: Row(
              children: [
                const Expanded(
                  child: Text(
                    'Complete mission? ',
                    style: TextStyle(
                      color: AppTheme.primary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(
                    LucideIcons.x,
                    color: AppTheme.textSecondary,
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            content: Text(
              'This will mark "${quest!.title}" as completed without starting a focus session.\n\nRewards will still be granted and it will be tracked in your history.',
              style: const TextStyle(color: AppTheme.textPrimary),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                onPressed: () => Navigator.of(context).pop(true),
                icon: const Icon(LucideIcons.check, size: 16),
                label: const Text('Complete'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: Colors.black,
                ),
              ),
            ],
          );
        },
      );
      return res ?? false;
    }

    void startSelectedOrCustom() {
      if (_selectedMissionId.isNotEmpty) {
        unawaited(HapticsService.playStart(enabled: hapticsEnabled));
        final ok = ref
            .read(userProvider.notifier)
            .startFocus(_selectedMissionId);
        if (!ok) return;
        final activeId = ref.read(userProvider).focus.activeSessionId;
        setState(() {
          _selectedSessionId = activeId ?? '';
          _setupOpen = false;
        });
        return;
      }
      if (_customSessionController.text.isNotEmpty) {
        final customId = "custom-${const Uuid().v4()}";
        unawaited(HapticsService.playStart(enabled: hapticsEnabled));
        final ok = ref
            .read(userProvider.notifier)
            .startFocus(customId, heading: _customSessionController.text);
        if (!ok) return;
        final activeId = ref.read(userProvider).focus.activeSessionId;
        setState(() {
          _selectedMissionId = customId;
          _selectedSessionId = (activeId != null && activeId.isNotEmpty)
              ? activeId
              : customId;
          _setupOpen = false;
        });
      }
    }

    if (!isQuestSelected) {
      return CyberButton(
        text: "Start Focus",
        fullWidth: true,
        icon: LucideIcons.play,
        onPressed: startSelectedOrCustom,
      );
    }

    Quest? selectedQuest;
    try {
      selectedQuest = ref
          .read(userProvider)
          .quests
          .firstWhere((q) => q.id == _selectedMissionId);
    } catch (_) {}

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: CyberButton(
                text: "Start Focus",
                variant: CyberButtonVariant.primary,
                icon: LucideIcons.play,
                onPressed: startSelectedOrCustom,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: CyberButton(
                text: "Complete",
                variant: CyberButtonVariant.outline,
                icon: LucideIcons.check,
                onPressed: () async {
                  final ok = await confirmCompleteWithoutStarting();
                  if (!ok) return;

                  unawaited(
                    HapticsService.playComplete(enabled: hapticsEnabled),
                  );
                  final success = ref
                      .read(userProvider.notifier)
                      .completeQuestWithoutStarting(_selectedMissionId);
                  if (!success) {
                    if (!mounted) return;
                    AppToast.show(
                      context,
                      message:
                          'Can\'t complete while this mission is running/paused.',
                    );
                    return;
                  }

                  setState(() {
                    _selectedMissionId = "";
                    _selectedSessionId = "";
                    _customSessionController.clear();
                  });
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        CyberButton(
          text: 'AI Preflight',
          fullWidth: true,
          variant: CyberButtonVariant.outline,
          icon: LucideIcons.sparkles,
          onPressed: selectedQuest == null
              ? null
              : () => _showAiPreflightForQuest(selectedQuest!),
        ),
      ],
    );
  }

  String _resolveSessionTitle({
    required List<Quest> missions,
    required FocusOpenSession? selectedSession,
    required String selectedMissionId,
    required String customHeading,
  }) {
    if (selectedSession?.heading != null &&
        (selectedSession!.heading!.trim().isNotEmpty)) {
      return selectedSession.heading!.trim();
    }
    if (selectedMissionId.isEmpty) {
      return customHeading.trim().isEmpty ? "" : customHeading.trim();
    }
    try {
      return missions.firstWhere((m) => m.id == selectedMissionId).title;
    } catch (_) {
      return "Custom Session";
    }
  }

  Widget _buildRecentSessions(UserStats userStats, List<Quest> missions) {
    final history = List<FocusSessionLogEntry>.from(userStats.focus.history)
      ..sort((a, b) => b.endedAt.compareTo(a.endedAt));

    final wellbeingLabel =
        'Body ${userStats.wellbeing.bodyPct}% • Mind ${userStats.wellbeing.mindPct}%';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          "Recent focus sessions",
          style: TextStyle(
            color: AppTheme.primary,
            letterSpacing: 0.6,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 8),
        if (history.isEmpty)
          CyberCard(
            padding: const EdgeInsets.all(18),
            child: Center(
              child: Text(
                "No sessions yet",
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ),
          )
        else
          Column(
            children: history.take(5).map((h) {
              final title =
                  (h.questTitle != null && h.questTitle!.trim().isNotEmpty)
                  ? h.questTitle!.trim()
                  : () {
                      try {
                        return missions
                            .firstWhere((m) => m.id == h.questId)
                            .title;
                      } catch (_) {
                        return "Unknown mission";
                      }
                    }();

              final duration = _formatDuration(h.totalMs);
              final started = DateTime.fromMillisecondsSinceEpoch(h.startedAt);
              final ended = DateTime.fromMillisecondsSinceEpoch(h.endedAt);
              final when =
                  "${started.day}/${started.month}/${started.year}, ${_timeOfDay(started)} – ${_timeOfDay(ended)}";

              return Padding(
                padding: const EdgeInsets.only(bottom: 10.0),
                child: CyberCard(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              when,
                              style: TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            duration,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            wellbeingLabel,
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
      ],
    );
  }

  String _missionTitleForSession(FocusOpenSession session) {
    final heading = (session.heading ?? '').trim();
    if (heading.isNotEmpty) return heading;

    try {
      return ref
          .read(userProvider)
          .quests
          .firstWhere((q) => q.id == session.questId)
          .title;
    } catch (_) {
      return 'Mission';
    }
  }

  Future<bool> _confirmAbandonMission(
    BuildContext context, {
    required String missionTitle,
    String? ownedByDeviceLabel,
  }) async {
    final who = (ownedByDeviceLabel ?? '').trim();
    final hasWho = who.isNotEmpty;

    final res = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text(
            'Abandon mission?',
            style: TextStyle(
              color: AppTheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: Text(
            'End the current focus session for “$missionTitle”.\n\n'
            'You can undo this for a short time.'
            '${hasWho ? "\n\nNote: this session is running on $who." : ""}',
            style: const TextStyle(color: AppTheme.textPrimary, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppTheme.textSecondary),
              ),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
              ),
              child: const Text('Abandon'),
            ),
          ],
        );
      },
    );

    return res ?? false;
  }

  Future<void> _abandonMissionWithUndo(FocusOpenSession session) async {
    final title = _missionTitleForSession(session);
    final ok = await _confirmAbandonMission(
      context,
      missionTitle: title,
      ownedByDeviceLabel: session.deviceLabel,
    );
    if (!mounted) return;
    if (!ok) return;

    final before = session;
    final beforeActiveId = ref.read(userProvider).focus.activeSessionId;
    ref.read(userProvider.notifier).abandonMission(before.id);

    setState(() {
      _selectedMissionId = "";
      _selectedSessionId = "";
      _customSessionController.clear();
    });

    AppToast.show(
      context,
      message: 'Mission abandoned.',
      actionLabel: 'Undo',
      onAction: () {
        ref
            .read(userProvider.notifier)
            .restoreOpenSession(before, activeSessionId: beforeActiveId);
        setState(() {
          _selectedMissionId = before.questId;
          _selectedSessionId = before.id;
        });
      },
      duration: const Duration(seconds: 8),
    );
  }

  String _timeOfDay(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final suffix = dt.hour >= 12 ? 'pm' : 'am';
    return "$h:$m $suffix";
  }
}

class _SummaryKpi extends StatelessWidget {
  final String label;
  final String value;

  const _SummaryKpi({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppTheme.textSecondary,
            fontSize: 11,
            letterSpacing: 0.6,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          value,
          style: const TextStyle(
            color: AppTheme.textPrimary,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );
  }
}

class _FlipClock extends StatefulWidget {
  final String hh;
  final String mm;
  final String ss;
  final bool soundEnabled;

  const _FlipClock({
    required this.hh,
    required this.mm,
    required this.ss,
    required this.soundEnabled,
  });

  @override
  State<_FlipClock> createState() => _FlipClockState();
}

class _FlipClockState extends State<_FlipClock> {
  @override
  void didUpdateWidget(covariant _FlipClock oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Only tick when the displayed seconds actually change.
    if (!widget.soundEnabled) return;
    if (widget.ss == oldWidget.ss) return;

    FlipClockSoundService.instance.tick();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        // Keep it big, but responsive for smaller layouts.
        final maxW = c.maxWidth.isFinite ? c.maxWidth : 640.0;
        final digitW = (maxW / 12).clamp(34.0, 64.0);
        final digitH = (digitW * 1.35).clamp(48.0, 88.0);
        final gap = (digitW * 0.12).clamp(4.0, 10.0);

        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            _FlipNumber(
              value: widget.hh,
              digitWidth: digitW,
              digitHeight: digitH,
              gap: gap,
            ),
            SizedBox(width: gap),
            _FlipColon(height: digitH),
            SizedBox(width: gap),
            _FlipNumber(
              value: widget.mm,
              digitWidth: digitW,
              digitHeight: digitH,
              gap: gap,
            ),
            SizedBox(width: gap),
            _FlipColon(height: digitH),
            SizedBox(width: gap),
            _FlipNumber(
              value: widget.ss,
              digitWidth: digitW,
              digitHeight: digitH,
              gap: gap,
            ),
          ],
        );
      },
    );
  }
}

class _FlipColon extends StatelessWidget {
  final double height;
  const _FlipColon({required this.height});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return SizedBox(
      height: height,
      child: Center(
        child: Text(
          ':',
          style: TextStyle(
            color: AppTheme.textSecondary.withValues(alpha: 0.95),
            fontSize: height * 0.55,
            fontWeight: FontWeight.w800,
            fontFamily: (t.displayMedium ?? const TextStyle()).fontFamily,
            fontFamilyFallback:
                (t.displayMedium ?? const TextStyle()).fontFamilyFallback,
            fontFeatures: AppTheme.tabularFigures(
              const TextStyle(),
            ).fontFeatures,
          ),
        ),
      ),
    );
  }
}

class _FlipNumber extends StatelessWidget {
  final String value;
  final double digitWidth;
  final double digitHeight;
  final double gap;

  const _FlipNumber({
    required this.value,
    required this.digitWidth,
    required this.digitHeight,
    required this.gap,
  });

  @override
  Widget build(BuildContext context) {
    final s = value.padLeft(2, '0');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _FlipDigit(digit: s[0], width: digitWidth, height: digitHeight),
        SizedBox(width: gap),
        _FlipDigit(digit: s[1], width: digitWidth, height: digitHeight),
      ],
    );
  }
}

class _FlipDigit extends StatelessWidget {
  final String digit;
  final double width;
  final double height;

  const _FlipDigit({
    required this.digit,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 240),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) {
          return AnimatedBuilder(
            animation: anim,
            child: child,
            builder: (context, child) {
              // Make the switch feel like a flip (rotateX with subtle perspective).
              final t = anim.value;
              final angle = (1.0 - t) * (math.pi / 2);
              final m = Matrix4.identity()..setEntry(3, 2, 0.002);
              m.rotateX(angle);
              return Transform(
                alignment: Alignment.center,
                transform: m,
                child: Opacity(
                  opacity: (0.25 + 0.75 * t).clamp(0.0, 1.0),
                  child: child,
                ),
              );
            },
          );
        },
        child: _FlipDigitFace(
          key: ValueKey<String>(digit),
          digit: digit,
          width: width,
          height: height,
        ),
      ),
    );
  }
}

class _FlipDigitFace extends StatelessWidget {
  final String digit;
  final double width;
  final double height;

  const _FlipDigitFace({
    super.key,
    required this.digit,
    required this.width,
    required this.height,
  });

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final bg = AppTheme.cardBg;
    final border = AppTheme.primary.withValues(alpha: 0.35);
    final divider = AppTheme.borderColor.withValues(alpha: 0.35);

    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Split line.
          Positioned(
            left: 8,
            right: 8,
            top: height / 2,
            child: Container(height: 1, color: divider),
          ),
          // Digit.
          Center(
            child: Text(
              digit,
              style: TextStyle(
                fontSize: height * 0.75,
                height: 1.0,
                fontWeight: FontWeight.w900,
                color: AppTheme.textPrimary,
                fontFamily: (t.displayLarge ?? const TextStyle()).fontFamily,
                fontFamilyFallback:
                    (t.displayLarge ?? const TextStyle()).fontFamilyFallback,
                fontFeatures: AppTheme.tabularFigures(
                  const TextStyle(),
                ).fontFeatures,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
