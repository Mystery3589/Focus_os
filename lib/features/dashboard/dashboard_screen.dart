import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/backup_crypto_service.dart';
import '../../shared/services/drive_sync_service.dart';
import '../../shared/services/progress_report_service.dart';
import '../../shared/services/haptics_service.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/cyber_progress.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/models/quest.dart';
import '../../shared/models/focus_session.dart';
import '../../shared/widgets/cyber_toast_banner.dart';
import '../../shared/widgets/stat_chip.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_icon_button.dart';
import '../../shared/widgets/screen_header.dart';
import '../../shared/widgets/sync_status_format.dart';
import '../../shared/widgets/mission_list_tile.dart';

class _DashboardOrderResult {
  final List<String> narrow;
  final List<String> wideLeft;
  final List<String> wideRight;

  const _DashboardOrderResult({
    required this.narrow,
    required this.wideLeft,
    required this.wideRight,
  });
}

class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> with SingleTickerProviderStateMixin {
  bool _didPromptForName = false;
  bool _didShowAiMessage = false;
  ProviderSubscription<UserStats>? _aiMessageSubscription;
  late final AnimationController _aiInboxPulseController;
  int _aiBannerNonce = 0;

  // Best-effort system status used for the dashboard micro indicators.
  DriveSyncStatus? _driveStatus;
  bool _driveConflictPending = false;
  bool? _backupEncryptEnabled;
  bool? _backupHasPassphrase;

  static const _prefDashboardOrderNarrow = 'dashboard_order_narrow_v1';
  static const _prefDashboardOrderWideLeft = 'dashboard_order_wide_left_v1';
  static const _prefDashboardOrderWideRight = 'dashboard_order_wide_right_v1';
  static const _prefDashboardCompactDesktop = 'dashboard_compact_desktop_v1';

  static const _sectionToday = 'today';
  static const _sectionWeeklyTrend = 'weekly_trend';
  static const _sectionCoach = 'coach';
  static const _sectionFocusStatus = 'focus_status';
  static const _sectionNextUp = 'next_up';
  static const _sectionAiInbox = 'ai_inbox';
  static const _sectionMissions = 'missions';
  static const _sectionBodyMissions = 'body_missions';
  static const _sectionQuickActions = 'quick_actions';

  static const List<String> _defaultOrderNarrow = [
    _sectionToday,
    _sectionWeeklyTrend,
    _sectionCoach,
    _sectionFocusStatus,
    _sectionNextUp,
    _sectionAiInbox,
    _sectionMissions,
    _sectionBodyMissions,
    _sectionQuickActions,
  ];

  static const List<String> _defaultOrderWideLeft = [
    _sectionFocusStatus,
    _sectionNextUp,
    _sectionMissions,
    _sectionBodyMissions,
    _sectionAiInbox,
  ];

  static const List<String> _defaultOrderWideRight = [
    _sectionCoach,
    _sectionWeeklyTrend,
    _sectionQuickActions,
  ];

  List<String>? _dashboardOrderNarrow;
  List<String>? _dashboardOrderWideLeft;
  List<String>? _dashboardOrderWideRight;

  bool _compactDashboardDesktop = false;

  bool get _isTestEnv {
    // Avoid importing flutter_test into lib/ code.
    final name = WidgetsBinding.instance.runtimeType.toString();
    return name.contains('TestWidgetsFlutterBinding') || name.contains('AutomatedTestWidgetsFlutterBinding');
  }

  @override
  void initState() {
    super.initState();

    unawaited(_loadDashboardOrderBestEffort());

    _aiInboxPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    // Avoid infinite animations in widget tests (pumpAndSettle would never settle).
    if (!_isTestEnv) {
      _aiInboxPulseController.repeat(reverse: true);
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _maybePromptForName();
      if (!_isTestEnv) {
        _refreshSystemIndicatorsBestEffort();
      }
    });

    // Show AI mentor unlock messages (jobs/titles) as a one-time toast.
    _aiMessageSubscription = ref.listenManual<UserStats>(userProvider, (previous, next) {
      if (!mounted) return;
      if (_isTestEnv) return;

      final msg = next.pendingAiMessage;
      if (msg == null || msg.trim().isEmpty) return;

      if (_didShowAiMessage && previous?.pendingAiMessage == msg) return;

      _didShowAiMessage = true;

      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;

        final int nonce = ++_aiBannerNonce;

        final messenger = ScaffoldMessenger.of(context);

        messenger.clearMaterialBanners();
        messenger.showMaterialBanner(
          MaterialBanner(
            backgroundColor: Colors.transparent,
            elevation: 0,
            padding: EdgeInsets.zero,
            content: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: CyberToastBanner(
                title: 'AI Mentor',
                message: msg,
                onPrimary: () {
                  messenger.hideCurrentMaterialBanner();
                  context.go('/ai-inbox');
                },
                primaryLabel: 'Inbox',
                onSecondary: () {
                  messenger.hideCurrentMaterialBanner();
                  context.go('/settings/profile');
                },
                secondaryLabel: 'Profile',
                onDismiss: () => messenger.hideCurrentMaterialBanner(),
              ),
            ),
            actions: const [SizedBox.shrink()],
          ),
        );

        // Auto-dismiss after a bit (MaterialBanner doesn't have a duration).
        Future.delayed(const Duration(seconds: 7), () {
          if (!mounted) return;
          if (nonce != _aiBannerNonce) return;
          ScaffoldMessenger.of(context).hideCurrentMaterialBanner();
        });

        // Clear so it won't show again on rebuilds/restarts.
        ref.read(userProvider.notifier).clearPendingAiMessage();
      });
    });
  }

  @override
  void dispose() {
    _aiMessageSubscription?.close();
    _aiInboxPulseController.dispose();
    super.dispose();
  }

  Future<void> _refreshSystemIndicatorsBestEffort() async {
    if (!mounted) return;
    if (_isTestEnv) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final drive = await DriveSyncService.instance.getStatus();
      final conflictPending = prefs.getBool(DriveSyncService.prefConflictPending) ?? false;
      final encEnabled = await BackupCryptoService.instance.isEncryptionEnabled();
      final hasPass = await BackupCryptoService.instance.hasPassphrase();
      if (!mounted) return;
      setState(() {
        _driveStatus = drive;
        _driveConflictPending = conflictPending;
        _backupEncryptEnabled = encEnabled;
        _backupHasPassphrase = hasPass;
      });
    } catch (_) {
      // Best-effort: indicators are optional.
    }
  }

  Map<String, String> _dashboardSectionLabels() {
    return const {
      _sectionToday: 'Today summary',
      _sectionWeeklyTrend: 'Weekly trend',
      _sectionCoach: 'Coach suggestion',
      _sectionFocusStatus: 'Focus status',
      _sectionNextUp: 'Next up',
      _sectionAiInbox: 'AI Inbox',
      _sectionMissions: 'Active missions',
      _sectionBodyMissions: 'Body missions',
      _sectionQuickActions: 'Quick actions',
    };
  }

  List<String> _normalizeDashboardOrder(List<String>? stored, List<String> defaults) {
    final set = <String>{...defaults};
    final result = <String>[];
    if (stored != null) {
      for (final id in stored) {
        if (!set.contains(id)) continue;
        if (result.contains(id)) continue;
        result.add(id);
      }
    }
    for (final id in defaults) {
      if (!result.contains(id)) result.add(id);
    }
    return result;
  }

  List<String> _effectiveOrderNarrow() =>
      _normalizeDashboardOrder(_dashboardOrderNarrow, _defaultOrderNarrow);

  List<String> _effectiveOrderWideLeft() =>
      _normalizeDashboardOrder(_dashboardOrderWideLeft, _defaultOrderWideLeft);

  List<String> _effectiveOrderWideRight() =>
      _normalizeDashboardOrder(_dashboardOrderWideRight, _defaultOrderWideRight);

  Future<void> _loadDashboardOrderBestEffort() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _dashboardOrderNarrow = prefs.getStringList(_prefDashboardOrderNarrow);
        _dashboardOrderWideLeft = prefs.getStringList(_prefDashboardOrderWideLeft);
        _dashboardOrderWideRight = prefs.getStringList(_prefDashboardOrderWideRight);
        _compactDashboardDesktop = prefs.getBool(_prefDashboardCompactDesktop) ?? false;
      });
    } catch (_) {
      // Best-effort: dashboard uses defaults if prefs unavailable.
    }
  }

  Future<void> _toggleCompactDashboard() async {
    final next = !_compactDashboardDesktop;
    setState(() => _compactDashboardDesktop = next);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDashboardCompactDesktop, next);
    } catch (_) {
      // Best-effort.
    }
  }

  Future<void> _saveDashboardOrder({
    List<String>? narrow,
    List<String>? wideLeft,
    List<String>? wideRight,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (narrow != null) {
        await prefs.setStringList(_prefDashboardOrderNarrow, narrow);
      }
      if (wideLeft != null) {
        await prefs.setStringList(_prefDashboardOrderWideLeft, wideLeft);
      }
      if (wideRight != null) {
        await prefs.setStringList(_prefDashboardOrderWideRight, wideRight);
      }
    } catch (_) {
      // Best-effort.
    }
  }

  Future<void> _openDashboardReorderDialog() async {
    if (!mounted) return;

    final labels = _dashboardSectionLabels();
    final w = MediaQuery.of(context).size.width;
    final isWide = w >= 980;

    final result = await showDialog<_DashboardOrderResult>(
      context: context,
      builder: (dialogContext) {
        List<String> narrow = List<String>.from(_effectiveOrderNarrow());
        List<String> left = List<String>.from(_effectiveOrderWideLeft());
        List<String> right = List<String>.from(_effectiveOrderWideRight());

        void move(List<String> list, int index, int delta) {
          final next = index + delta;
          if (next < 0 || next >= list.length) return;
          final id = list.removeAt(index);
          list.insert(next, id);
        }

        Widget orderEditor(String title, List<String> order, void Function(void Function()) setStateDialog) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(dialogContext).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              ...List<Widget>.generate(order.length, (i) {
                final id = order[i];
                final label = labels[id] ?? id;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          label,
                          style: Theme.of(dialogContext).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Move up',
                        onPressed: i == 0
                            ? null
                            : () => setStateDialog(() {
                                  move(order, i, -1);
                                }),
                        icon: const Icon(Icons.keyboard_arrow_up),
                      ),
                      IconButton(
                        tooltip: 'Move down',
                        onPressed: i == order.length - 1
                            ? null
                            : () => setStateDialog(() {
                                  move(order, i, 1);
                                }),
                        icon: const Icon(Icons.keyboard_arrow_down),
                      ),
                    ],
                  ),
                );
              }),
            ],
          );
        }

        return StatefulBuilder(
          builder: (dialogContext, setStateDialog) {
            final canShowTwoCols = MediaQuery.of(dialogContext).size.width >= 720;

            return AlertDialog(
              title: const Text('Reorder dashboard'),
              content: SizedBox(
                width: 760,
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Use the arrows to move sections up or down. Changes are saved immediately when you press Done.',
                        style: Theme.of(dialogContext)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: AppTheme.textSecondary, height: 1.25),
                      ),
                      const SizedBox(height: 14),
                      if (!isWide) ...[
                        orderEditor('Layout (single column)', narrow, setStateDialog),
                      ] else ...[
                        if (canShowTwoCols)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: orderEditor('Left column', left, setStateDialog)),
                              const SizedBox(width: 18),
                              Expanded(child: orderEditor('Right column', right, setStateDialog)),
                            ],
                          )
                        else ...[
                          orderEditor('Left column', left, setStateDialog),
                          const SizedBox(height: 18),
                          orderEditor('Right column', right, setStateDialog),
                        ],
                        const SizedBox(height: 14),
                        const Divider(height: 1),
                        const SizedBox(height: 14),
                        orderEditor('Layout (single column)', narrow, setStateDialog),
                      ],
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                TextButton(
                  onPressed: () {
                    setStateDialog(() {
                      narrow = List<String>.from(_defaultOrderNarrow);
                      left = List<String>.from(_defaultOrderWideLeft);
                      right = List<String>.from(_defaultOrderWideRight);
                    });
                  },
                  child: const Text('Reset'),
                ),
                FilledButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop(
                      _DashboardOrderResult(
                        narrow: narrow,
                        wideLeft: left,
                        wideRight: right,
                      ),
                    );
                  },
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );

    if (!mounted) return;
    if (result == null) return;

    setState(() {
      _dashboardOrderNarrow = result.narrow;
      _dashboardOrderWideLeft = result.wideLeft;
      _dashboardOrderWideRight = result.wideRight;
    });

    unawaited(
      _saveDashboardOrder(
        narrow: result.narrow,
        wideLeft: result.wideLeft,
        wideRight: result.wideRight,
      ),
    );
  }

  Future<void> _maybePromptForName() async {
    if (!mounted) return;
    if (_didPromptForName) return;

    // Avoid blocking widget tests with a modal dialog.
    if (_isTestEnv) return;

    // If the user has already completed onboarding (picked a name), never
    // show the dialog again—even if user stats haven't loaded yet.
    // This avoids an Android startup race where the provider is still on
    // initial state (empty name) for the first frame.
    try {
      final prefs = await SharedPreferences.getInstance();
      final onboarded = prefs.getBool(prefHasOnboardedName) ?? false;
      if (onboarded) return;
    } catch (_) {
      // Best-effort: fall back to provider value.
    }

    final name = ref.read(userProvider).name.trim();
    if (name.isNotEmpty) return;

    _didPromptForName = true;

    if (!mounted) return;

    final pickedName = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _NamePromptDialog(),
    );

    if (!mounted) return;
    final nameTrimmed = pickedName?.trim() ?? '';
    if (nameTrimmed.isNotEmpty) {
      // Update state only after the dialog has been dismissed to avoid lifecycle edge-cases.
      ref.read(userProvider.notifier).updateProfile(name: nameTrimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final userStats = ref.watch(userProvider);
    final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    final today = DateTime.now();
    final dayStart = DateTime(today.year, today.month, today.day);
    final dayEndExclusive = dayStart.add(const Duration(days: 1));

    // Get active quests (not completed)
    final activeMissions = userStats.quests.where((q) => !q.completed).toList();

    return Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 96.0),
        child: PageContainer(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 980;
              final gap = (wide && _compactDashboardDesktop) ? 10.0 : 12.0;

              Widget entrance(Widget child, {required int delayMs, double slideBegin = 0.02}) {
              if (reduceMotion) return child;
              return child
                .animate()
                .fadeIn(delay: delayMs.ms, duration: 500.ms)
                .slideY(begin: slideBegin, end: 0, duration: 500.ms);
              }

              Widget fadeOnly(Widget child, {required int delayMs}) {
              if (reduceMotion) return child;
              return child.animate().fadeIn(delay: delayMs.ms);
              }

              final today = _buildTodaySummary(
                userStats,
                dayStart: dayStart,
                dayEndExclusive: dayEndExclusive,
              );
              final todayAnimated = entrance(today, delayMs: 140);

              final header = _buildDashboardHeader(context, userStats, showCompactToggle: wide);
              final headerAnimated = entrance(header, delayMs: 60, slideBegin: 0.01);

              final wellbeing = _buildWellbeingHeroCard(context, userStats);
              final wellbeingAnimated = entrance(wellbeing, delayMs: 100, slideBegin: 0.015);

              final nextUp = _buildNextUpCard(context, userStats, activeMissions);
              final nextUpAnimated = entrance(nextUp, delayMs: 260);

              final weeklyTrend = _buildWeeklyTrendCard(context, userStats, reduceMotion: reduceMotion);
              final weeklyTrendAnimated = fadeOnly(weeklyTrend, delayMs: 320);

              final coach = _buildCoachSuggestionCard(context, userStats);
              final coachAnimated = fadeOnly(coach, delayMs: 360);

              final focusStatus = _buildFocusStatusCard(context, userStats);
              final focusStatusAnimated = entrance(focusStatus, delayMs: 220);

              final ai = _buildAiInboxPanel(userStats);
              final aiAnimated = entrance(ai, delayMs: 520, slideBegin: 0.03);

              final quick = _buildQuickActions(context);
              final quickAnimated = fadeOnly(quick, delayMs: 620);

              final missionsHeader = _buildSectionHeader(context, "ACTIVE MISSIONS", () => context.go('/quests'));
              final missionsHeaderAnimated = fadeOnly(missionsHeader, delayMs: 400);
              final missions = _buildActiveMissions(activeMissions);
              final missionsAnimated = fadeOnly(missions, delayMs: 460);

                final bodyMissions = activeMissions
                  .where((q) => (q.domain ?? '').trim().toLowerCase() == 'body')
                  .toList(growable: false);
                final bodyHeader = _buildSectionHeader(context, 'BODY MISSIONS', () => context.go('/quests?domain=body'));
                final bodyHeaderAnimated = fadeOnly(bodyHeader, delayMs: 520);
                final bodyPreview = _buildActiveMissions(bodyMissions);
                final bodyPreviewAnimated = fadeOnly(bodyPreview, delayMs: 560);

              final missionsSectionAnimated = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  missionsHeaderAnimated,
                  const SizedBox(height: 8),
                  missionsAnimated,
                ],
              );

              final bodyMissionsSectionAnimated = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  bodyHeaderAnimated,
                  const SizedBox(height: 8),
                  bodyPreviewAnimated,
                ],
              );

              final sectionWidgets = <String, Widget>{
                _sectionToday: todayAnimated,
                _sectionWeeklyTrend: weeklyTrendAnimated,
                _sectionCoach: coachAnimated,
                _sectionFocusStatus: focusStatusAnimated,
                _sectionNextUp: nextUpAnimated,
                _sectionAiInbox: aiAnimated,
                _sectionMissions: missionsSectionAnimated,
                _sectionBodyMissions: bodyMissionsSectionAnimated,
                _sectionQuickActions: quickAnimated,
              };

              List<Widget> interleaveWithGap(List<Widget> widgets, {required double gap}) {
                final out = <Widget>[];
                for (int i = 0; i < widgets.length; i++) {
                  if (i != 0) out.add(SizedBox(height: gap));
                  out.add(widgets[i]);
                }
                return out;
              }

              if (!wide) {
                final order = _effectiveOrderNarrow();
                final ordered = <Widget>[];
                for (final id in order) {
                  final w = sectionWidgets[id];
                  if (w != null) ordered.add(w);
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    headerAnimated,
                    SizedBox(height: gap),
                    wellbeingAnimated,
                    SizedBox(height: gap),
                    ...interleaveWithGap(ordered, gap: gap),
                  ],
                );
              }

              final leftOrder = _effectiveOrderWideLeft();
              final rightOrder = _effectiveOrderWideRight();

              final leftWidgets = <Widget>[];
              for (final id in leftOrder) {
                final w = sectionWidgets[id];
                if (w != null) leftWidgets.add(w);
              }

              final rightWidgets = <Widget>[];
              for (final id in rightOrder) {
                final w = sectionWidgets[id];
                if (w != null) rightWidgets.add(w);
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  headerAnimated,
                  SizedBox(height: gap),
                  wellbeingAnimated,
                  SizedBox(height: gap),
                  todayAnimated,
                  SizedBox(height: gap),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: interleaveWithGap(leftWidgets, gap: gap),
                        ),
                      ),
                      SizedBox(width: gap),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: interleaveWithGap(rightWidgets, gap: gap),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  String _shortDate(DateTime d) {
    const months = <String>['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final m = months[(d.month - 1).clamp(0, 11)];
    return '$m ${d.day}';
  }

  String _weekdayShort(DateTime d) {
    // DateTime.weekday: Mon=1..Sun=7
    const w = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return w[(d.weekday - 1).clamp(0, 6)];
  }

  List<_DailyFocusPoint> _last7DaysFocus(UserStats stats, {DateTime? now}) {
    final anchor = now ?? DateTime.now();
    final dayStart = DateTime(anchor.year, anchor.month, anchor.day);
    final start = dayStart.subtract(const Duration(days: 6));

    final totalsMs = List<int>.filled(7, 0);

    for (final log in stats.focus.history) {
      if (log.totalMs <= 0) continue;
      final ended = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
      final endedDay = DateTime(ended.year, ended.month, ended.day);
      if (endedDay.isBefore(start) || endedDay.isAfter(dayStart)) continue;
      final idx = endedDay.difference(start).inDays;
      if (idx < 0 || idx >= totalsMs.length) continue;
      totalsMs[idx] += log.totalMs;
    }

    return List<_DailyFocusPoint>.generate(7, (i) {
      final day = start.add(Duration(days: i));
      final minutes = (totalsMs[i] / 60000).floor().clamp(0, 1 << 30);
      return _DailyFocusPoint(day: day, focusMinutes: minutes);
    }, growable: false);
  }

  Widget _buildWeeklyTrendCard(BuildContext context, UserStats stats, {required bool reduceMotion}) {
    final points = _last7DaysFocus(stats);
    final total = points.fold<int>(0, (sum, p) => sum + p.focusMinutes);
    final maxY = points.fold<int>(0, (m, p) => p.focusMinutes > m ? p.focusMinutes : m);

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.activity, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Weekly trend',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${total}m',
                style: AppTheme.tabularFigures(
                  Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: AppTheme.textSecondary, fontWeight: FontWeight.w800) ??
                      const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (total <= 0)
            const Text(
              'No focus sessions in the last 7 days yet. Start one and you’ll see a trend here.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
            )
          else
            SizedBox(
              height: 64,
              child: LineChart(
                LineChartData(
                  minX: 0,
                  maxX: 6,
                  minY: 0,
                  maxY: (maxY <= 0 ? 1 : (maxY * 1.2).ceil()).toDouble(),
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: const FlTitlesData(
                    show: true,
                    topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                    bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  ),
                  lineTouchData: LineTouchData(
                    handleBuiltInTouches: true,
                    touchTooltipData: LineTouchTooltipData(
                      tooltipRoundedRadius: 10,
                      tooltipPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      getTooltipItems: (touchedSpots) {
                        return touchedSpots.map((s) {
                          final idx = s.x.round().clamp(0, points.length - 1);
                          final p = points[idx];
                          final label = '${_weekdayShort(p.day)} • ${p.focusMinutes}m';
                          return LineTooltipItem(
                            label,
                            const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 12),
                          );
                        }).toList(growable: false);
                      },
                    ),
                  ),
                  lineBarsData: [
                    LineChartBarData(
                      isCurved: true,
                      curveSmoothness: 0.25,
                      barWidth: 3,
                      color: AppTheme.primary,
                      dotData: const FlDotData(show: false),
                      belowBarData: BarAreaData(
                        show: true,
                        gradient: LinearGradient(
                          colors: [
                            AppTheme.primary.withValues(alpha: 0.25),
                            AppTheme.primary.withValues(alpha: 0.02),
                          ],
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                        ),
                      ),
                      spots: [
                        for (int i = 0; i < points.length; i++)
                          FlSpot(i.toDouble(), points[i].focusMinutes.toDouble()),
                      ],
                    ),
                  ],
                ),
                duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 250),
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Last 7 days • Avg ${(total / 7).floor()}m/day',
                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                ),
              ),
              TextButton(
                onPressed: () => context.go('/stats'),
                child: const Text('Open'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCoachSuggestionCard(BuildContext context, UserStats stats) {
    final report = ProgressReportService.generate(
      history: stats.focus.history,
      events: stats.focusEvents,
      period: ReportPeriod.week,
    );

    final raw = report.insights.isNotEmpty ? report.insights.first.trim() : '';
    final message = raw.isEmpty
        ? 'Build momentum: schedule one 25-minute focus block today.'
        : raw.replaceFirst(RegExp(r'^(Nice|Heads up):\s*'), '');

    final lower = message.toLowerCase();
    final bool focusCta = lower.contains('break') || lower.contains('pause') || lower.contains('burn out');
    final String ctaLabel = focusCta ? 'Start Focus' : 'Open Insights';
    final String route = focusCta ? '/focus' : '/stats';

    final weekMinutes = report.current.focusMinutes;
    final weekSessions = report.current.sessions;

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.sparkles, size: 18, color: AppTheme.secondary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Coach suggestion',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Text(
                '${weekMinutes}m',
                style: AppTheme.tabularFigures(
                  Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: AppTheme.textSecondary, fontWeight: FontWeight.w800) ??
                      const TextStyle(color: AppTheme.textSecondary, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: const TextStyle(fontSize: 13, height: 1.25, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 8),
          Text(
            'This week: $weekSessions sessions • ${report.previous.focusMinutes}m last week',
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: ctaLabel,
                  variant: CyberButtonVariant.primary,
                  onPressed: () => context.go(route),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CyberButton(
                  text: 'Details',
                  variant: CyberButtonVariant.outline,
                  onPressed: () => context.go('/stats'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardHeader(BuildContext context, UserStats stats, {required bool showCompactToggle}) {
    final name = stats.name.trim();
    final greet = name.isEmpty ? 'Welcome back.' : 'Welcome back, $name.';
    final date = _shortDate(DateTime.now());

    final drive = _driveStatus;
    final desktopMissing = DriveSyncService.instance.isDesktopConfigMissing;
    final driveLabel = SyncStatusFormat.dashboardLabel(
      drive,
      conflictPending: _driveConflictPending,
      desktopConfigMissing: desktopMissing,
    );
    final driveHasError = drive != null && (drive.lastError?.trim().isNotEmpty ?? false);
    final driveColor = desktopMissing
        ? Colors.orangeAccent
        : (_driveConflictPending || driveHasError)
            ? Colors.redAccent
            : ((drive?.isSignedIn ?? false) ? Colors.greenAccent : AppTheme.textSecondary);

    final encEnabled = _backupEncryptEnabled ?? false;
    final hasPass = _backupHasPassphrase ?? false;
    final encOk = encEnabled && hasPass;
    final encColor = encOk ? Colors.greenAccent : AppTheme.textSecondary;
    final encLabel = (encEnabled && hasPass)
        ? 'Backup: Encrypted'
        : (encEnabled ? 'Backup: Passphrase?' : 'Backup: Plain');

    return ScreenHeader(
      icon: LucideIcons.layoutGrid,
      title: 'Dashboard',
      subtitle: '$greet • $date',
      actions: [
        if (showCompactToggle)
          CyberIconButton.icon(
            iconData: _compactDashboardDesktop ? Icons.unfold_more : Icons.unfold_less,
            tooltip: _compactDashboardDesktop ? 'Comfortable spacing' : 'Compact dashboard',
            onPressed: _toggleCompactDashboard,
          ),
        CyberIconButton.icon(
          iconData: LucideIcons.cloud,
          iconColor: driveColor,
          tooltip: driveLabel,
          onPressed: () {
            _refreshSystemIndicatorsBestEffort();
            context.go('/settings/sync');
          },
        ),
        CyberIconButton.icon(
          iconData: LucideIcons.lock,
          iconColor: encColor,
          tooltip: encLabel,
          onPressed: () {
            _refreshSystemIndicatorsBestEffort();
            context.go('/settings/sync');
          },
        ),
        CyberIconButton.icon(
          iconData: Icons.reorder,
          tooltip: 'Reorder dashboard',
          onPressed: _openDashboardReorderDialog,
        ),
        const AiInboxBellAction(),
        CyberIconButton.icon(
          iconData: LucideIcons.settings,
          tooltip: 'Settings',
          onPressed: () => context.go('/settings'),
        ),
      ],
    );
  }

  Widget _buildWellbeingHeroCard(BuildContext context, UserStats userStats) {
    final name = userStats.name.trim().isEmpty ? 'Unnamed' : userStats.name.trim();
    final job = (userStats.job ?? 'None').trim();
    final title = (userStats.title ?? 'None').trim();
    final w = userStats.wellbeing;

    final lastError = (w.lastAiError ?? '').trim();
    final hasError = lastError.isNotEmpty;
    final lastAt = w.lastScoredAtMs;
    final updatedLabel = (lastAt == null || lastAt <= 0) ? 'Not scored yet' : 'Updated ${_timeAgo(lastAt)}';

    final statusColor = hasError ? Colors.orangeAccent : Colors.greenAccent;
    final statusLabel = hasError ? 'AI: Needs setup' : 'AI: Ready';

    Widget statusPill() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: 0.10),
          border: Border.all(color: statusColor.withValues(alpha: 0.35)),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          statusLabel,
          style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 11),
        ),
      );
    }

    return CyberCard(
      variant: CyberCardVariant.hero,
      padding: const EdgeInsets.all(14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.heartPulse, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Wellbeing',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              statusPill(),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            updatedLabel,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 10),
          Text(
            name,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            '$job • $title',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 14),
          _buildPctBar('BODY', w.bodyPct, AppTheme.secondary, icon: LucideIcons.dumbbell),
          const SizedBox(height: 10),
          _buildPctBar('MIND', w.mindPct, AppTheme.primary, icon: LucideIcons.brain),
          const SizedBox(height: 10),
          _buildBar('FATIGUE', userStats.fatigue, userStats.maxFatigue, const Color(0xFFff4c4c)),
          if (hasError) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orangeAccent.withValues(alpha: 0.08),
                border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.35)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(LucideIcons.alertTriangle, size: 18, color: Colors.orangeAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'AI scoring paused',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          lastError,
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: CyberButton(
                            text: 'Configure AI',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => context.go('/settings/env'),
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
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: 'Profile',
                  variant: CyberButtonVariant.outline,
                  onPressed: () => context.go('/settings/profile'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CyberButton(
                  text: 'Insights',
                  variant: CyberButtonVariant.primary,
                  onPressed: () => context.go('/stats'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPctBar(String label, int pct, Color color, {required IconData icon}) {
    final safePct = pct.clamp(0, 100);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6.0),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12, letterSpacing: 0.9)),
              const Spacer(),
              Text(
                '$safePct%',
                style: AppTheme.tabularFigures(
                  const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        CyberProgress(
          value: safePct.toDouble(),
          height: 9,
          progressColor: color,
        ),
      ],
    );
  }

  Widget _buildNextUpCard(BuildContext context, UserStats stats, List<Quest> activeMissions) {
    Quest? pickNext() {
      if (activeMissions.isEmpty) return null;
      int priScore(String p) {
        switch (p.trim().toUpperCase()) {
          case 'S':
            return 0;
          case 'A':
            return 1;
          case 'B':
            return 2;
          case 'C':
            return 3;
          default:
            return 4;
        }
      }

      final list = List<Quest>.from(activeMissions);
      list.sort((a, b) {
        final pa = priScore(a.priority);
        final pb = priScore(b.priority);
        if (pa != pb) return pa.compareTo(pb);

        final da = a.dueDateMs;
        final db = b.dueDateMs;
        if (da != null && db != null) return da.compareTo(db);
        if (da != null) return -1;
        if (db != null) return 1;
        return (a.createdAt ?? 0).compareTo(b.createdAt ?? 0);
      });
      return list.first;
    }

    final next = pickNext();

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.playCircle, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Text(
                'Next up',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              TextButton(
                onPressed: () => context.go('/quests'),
                child: const Text('All missions'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (next == null)
            const Text(
              'No active missions. Create one and start your next run.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            )
          else ...[
            Text(
              next.title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Text(
              next.description,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: CyberButton(
                    text: 'Start Focus',
                    variant: CyberButtonVariant.primary,
                    onPressed: () {
                      unawaited(HapticsService.playStart(enabled: ref.read(userProvider).ui.hapticsEnabled));
                      ref.read(userProvider.notifier).startFocus(next.id);
                      context.go('/focus?missionId=${Uri.encodeComponent(next.id)}');
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: CyberButton(
                    text: 'Details',
                    variant: CyberButtonVariant.outline,
                    onPressed: () => context.go('/quests'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFocusStatusCard(BuildContext context, UserStats stats) {
    final focus = stats.focus;

    FocusOpenSession? running;
    FocusOpenSession? paused;
    for (final s in focus.openSessions) {
      if (s.status == 'running') {
        running = s;
        break;
      }
    }
    if (running == null) {
      for (final s in focus.openSessions) {
        if (s.status == 'paused') {
          paused = s;
          break;
        }
      }
    }

    Quest? questFor(String questId) {
      for (final q in stats.quests) {
        if (q.id == questId) return q;
      }
      return null;
    }

    int totalMs(FocusOpenSession s) {
      var sum = 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final seg in s.segments) {
        final end = seg.endMs ?? now;
        sum += (end - seg.startMs).clamp(0, 1 << 62);
      }
      return sum;
    }

    String fmt(int ms) {
      final totalSec = (ms / 1000).floor().clamp(0, 1 << 30);
      final m = (totalSec / 60).floor();
      final h = (m / 60).floor();
      final mm = (m % 60).toString().padLeft(2, '0');
      return h > 0 ? '${h}h ${mm}m' : '${m}m';
    }

    final active = running ?? paused;
    final isRunning = running != null;
    final statusLabel = isRunning ? 'Running' : (paused != null ? 'Paused' : 'Idle');
    final statusColor = isRunning ? Colors.greenAccent : (paused != null ? AppTheme.secondary : AppTheme.textSecondary);

    final title = (active == null)
        ? 'No session'
        : (questFor(active.questId)?.title ?? active.heading ?? 'Session');

    final subtitle = (active == null)
        ? 'Start a mission to begin focus tracking.'
        : '$statusLabel • ${fmt(totalMs(active))}';

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.timer, size: 18, color: statusColor),
              const SizedBox(width: 10),
              Text(
                'Focus status',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.10),
                  border: Border.all(color: statusColor.withValues(alpha: 0.35)),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(color: statusColor, fontWeight: FontWeight.w800, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: active == null ? 'Start' : 'Open',
                  variant: CyberButtonVariant.primary,
                  onPressed: () {
                    if (active == null) {
                      context.go('/quests');
                      return;
                    }
                    context.go('/focus?missionId=${Uri.encodeComponent(active.questId)}');
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CyberButton(
                  text: isRunning ? 'Pause' : (paused != null ? 'Resume' : 'Quick focus'),
                  variant: CyberButtonVariant.outline,
                  onPressed: () {
                    if (isRunning) {
                      unawaited(HapticsService.playPause(enabled: ref.read(userProvider).ui.hapticsEnabled));
                      ref.read(userProvider.notifier).pauseFocus();
                      return;
                    }
                    if (paused != null) {
                      unawaited(HapticsService.playStart(enabled: ref.read(userProvider).ui.hapticsEnabled));
                      ref.read(userProvider.notifier).startFocus(paused.questId);
                      context.go('/focus?missionId=${Uri.encodeComponent(paused.questId)}');
                      return;
                    }
                    context.go('/focus');
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTodaySummary(UserStats stats, {required DateTime dayStart, required DateTime dayEndExclusive}) {
    int focusMsToday = 0;
    final activeDayKeys = <int>{};

    int dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

    for (final log in stats.focus.history) {
      if (log.totalMs > 0) {
        final ended = DateTime.fromMillisecondsSinceEpoch(log.endedAt);
        activeDayKeys.add(dayKey(DateTime(ended.year, ended.month, ended.day)));

        if (!ended.isBefore(dayStart) && ended.isBefore(dayEndExclusive)) {
          focusMsToday += log.totalMs;
        }
      }
    }

    // Current streak from all focus history.
    int streakCurrent = 0;
    var cursor = dayStart;
    while (activeDayKeys.contains(dayKey(cursor))) {
      streakCurrent += 1;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    int missionsCompletedToday = 0;
    for (final q in stats.quests) {
      if (!q.completed) continue;
      final at = q.completedAt;
      if (at == null) continue;
      final t = DateTime.fromMillisecondsSinceEpoch(at);
      if (!t.isBefore(dayStart) && t.isBefore(dayEndExclusive)) {
        missionsCompletedToday += 1;
      }
    }

    final focusMinToday = (focusMsToday / 60000).floor().clamp(0, 1 << 30);
    final w = stats.wellbeing;

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.sun, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Text(
                'Today',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const Spacer(),
              Text(
                '${dayStart.month}/${dayStart.day}',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: AppTheme.textSecondary.withValues(alpha: 0.95),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              StatChip(
                icon: LucideIcons.timer,
                label: 'Focus',
                value: '${focusMinToday}m',
              ),
              StatChip(
                icon: LucideIcons.flame,
                label: 'Streak',
                value: '${streakCurrent}d',
                accentColor: AppTheme.secondary,
              ),
              StatChip(
                icon: LucideIcons.dumbbell,
                label: 'Body',
                value: '${w.bodyPct}%',
                accentColor: AppTheme.secondary,
              ),
              StatChip(
                icon: LucideIcons.brain,
                label: 'Mind',
                value: '${w.mindPct}%',
              ),
              StatChip(
                icon: LucideIcons.checkCircle2,
                label: 'Missions',
                value: '$missionsCompletedToday',
              ),
            ],
          ),
        ],
      ),
    );
  }



  Widget _buildAiInboxPanel(UserStats userStats) {
    final inbox = userStats.aiInbox;
    final unreadCount = inbox.where((m) => !m.read).length;
    final recent = inbox.take(3).toList();

    final card = CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.bot, color: AppTheme.primary, size: 18),
              const SizedBox(width: 10),
              const Expanded(
                child: Text(
                  'AI Inbox',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              if (unreadCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.primary.withValues(alpha: 0.15),
                    border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$unreadCount unread',
                    style: const TextStyle(color: AppTheme.primary, fontSize: 12),
                  ),
                ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => context.push('/ai-inbox'),
                child: const Text('View'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (recent.isEmpty)
            const Text(
              'No messages yet. Your AI mentor will send updates when you unlock new Jobs/Titles.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            )
          else
            ...recent.map((m) => _buildAiInboxRow(m)),
        ],
      ),
    );

    if (unreadCount <= 0 || _isTestEnv) {
      return card;
    }

    // Subtle pulsing glow wrapper to draw attention to unread messages.
    return AnimatedBuilder(
      animation: _aiInboxPulseController,
      builder: (context, child) {
        final t = _aiInboxPulseController.value;
        final glowOpacity = 0.10 + (0.16 * t);
        final blur = 12.0 + (10.0 * t);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            boxShadow: [
              BoxShadow(
                color: AppTheme.primary.withValues(alpha: glowOpacity),
                blurRadius: blur,
                spreadRadius: 0,
              ),
            ],
          ),
          child: child,
        );
      },
      child: card,
    );
  }

  Widget _buildAiInboxRow(AiInboxMessage message) {
    final dim = message.read;
    void onOpen() {
      ref.read(userProvider.notifier).markAiInboxMessageRead(message.id);
      context.push('/ai-inbox');
    }

    final decoration = BoxDecoration(
      color: AppTheme.background.withValues(alpha: (dim ? 0.25 : 0.40)),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.7)),
    );

    return Semantics(
      button: true,
      label: 'Open AI inbox',
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: decoration,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onOpen,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.only(top: 5),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: dim ? AppTheme.borderColor : AppTheme.primary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            message.text,
                            style: TextStyle(
                              color: dim ? AppTheme.textSecondary : AppTheme.textPrimary,
                              fontSize: 13,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _timeAgo(message.createdAtMs),
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    const Icon(LucideIcons.chevronRight, color: AppTheme.textSecondary, size: 16),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _timeAgo(int createdAtMs) {
    if (createdAtMs <= 0) return 'Just now';
    final now = DateTime.now().millisecondsSinceEpoch;
    final deltaMs = (now - createdAtMs).clamp(0, 1 << 62);
    final seconds = (deltaMs / 1000).floor();
    if (seconds < 30) return 'Just now';
    if (seconds < 60) return '${seconds}s ago';
    final minutes = (seconds / 60).floor();
    if (minutes < 60) return '${minutes}m ago';
    final hours = (minutes / 60).floor();
    if (hours < 48) return '${hours}h ago';
    final days = (hours / 24).floor();
    return '${days}d ago';
  }

  Widget _buildBar(String label, int current, int max, Color color) {
    double percentage = 0.0;
    if (max > 0) {
      percentage = (current / max) * 100;
    }
    
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12)),
              Text("$current/$max", style: const TextStyle(fontSize: 12)),
            ],
          ),
        ),
        CyberProgress(
          value: percentage,
          height: 8,
          progressColor: color,
        ),
      ],
    );
  }

  Widget _buildSectionHeader(BuildContext context, String title, VoidCallback onViewAll) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 20,
            color: AppTheme.primary,
            letterSpacing: 0.2,
          ),
        ),
        CyberButton(
          text: "View All",
          variant: CyberButtonVariant.outline,
          onPressed: onViewAll,
        ),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return CyberCard(
      padding: const EdgeInsets.all(14.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.zap, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Quick navigation',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: 'Missions',
                  variant: CyberButtonVariant.primary,
                  onPressed: () => context.go('/quests'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CyberButton(
                  text: 'Body missions',
                  variant: CyberButtonVariant.outline,
                  onPressed: () => context.go('/quests?domain=body'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: CyberButton(
                  text: 'Analytics',
                  variant: CyberButtonVariant.outline,
                  onPressed: () => context.go('/stats'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: CyberButton(
                  text: 'Notes',
                  variant: CyberButtonVariant.outline,
                  onPressed: () => context.go('/notes'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveMissions(List<Quest> missions) {
    if (missions.isEmpty) {
      return CyberCard(
        padding: AppTheme.cardPaddingStandard,
        child: Center(
          child: Text(
            "No active missions",
            style: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
      );
    }
    
    return Column(
      children: missions.take(3).map((mission) {
        bool showOverdue = false;
        final dueMs = mission.dueDateMs;
        if (dueMs != null) {
          final due = DateTime.fromMillisecondsSinceEpoch(dueMs);
          final isPastDue = DateTime.now().isAfter(DateTime(due.year, due.month, due.day, 23, 59, 59));
          showOverdue = isPastDue && (mission.frequency ?? '').toLowerCase() != 'daily';
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: MissionListTile(
            card: true,
            title: mission.title,
            subtitle: mission.description,
            completed: mission.completed,
            difficulty: mission.difficulty,
            showOverdue: showOverdue,
            onTap: () => context.go('/quests'),
          ),
        );
      }).toList(),
    );
  }
}

class _DailyFocusPoint {
  final DateTime day;
  final int focusMinutes;

  const _DailyFocusPoint({required this.day, required this.focusMinutes});
}

class _NamePromptDialog extends StatefulWidget {
  const _NamePromptDialog();

  @override
  State<_NamePromptDialog> createState() => _NamePromptDialogState();
}

class _NamePromptDialogState extends State<_NamePromptDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) return;
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxDialogWidth = constraints.maxWidth.clamp(0, 420.0).toDouble();
        return AlertDialog(
          scrollable: true,
          title: const Text('Welcome, Hunter'),
          content: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: maxDialogWidth),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final trimmed = value.text.trim();
                final canContinue = trimmed.isNotEmpty;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('What should we call you?'),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _controller,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) {
                        if (!canContinue) return;
                        _submit();
                      },
                      decoration: const InputDecoration(
                        hintText: 'Enter your name',
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          actions: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: _controller,
              builder: (context, value, _) {
                final canContinue = value.text.trim().isNotEmpty;
                return ElevatedButton(
                  onPressed: canContinue ? _submit : null,
                  child: const Text('Continue'),
                );
              },
            ),
          ],
        );
      },
    );
  }
}
