import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/screen_header.dart';
import '../habits/habit_analytics_screen.dart';
import '../workout/workout_analytics_screen.dart';
import 'analytics_screen.dart';

enum AnalyticsHubTab {
  missions,
  habits,
  workout,
}

class AnalyticsHubScreen extends ConsumerStatefulWidget {
  /// Optional initial tab, typically coming from the route query param `tab`.
  /// Supported values: missions | habits | workout
  final String? initialTab;

  const AnalyticsHubScreen({super.key, this.initialTab});

  @override
  ConsumerState<AnalyticsHubScreen> createState() => _AnalyticsHubScreenState();
}

class _AnalyticsHubScreenState extends ConsumerState<AnalyticsHubScreen> {
  late AnalyticsHubTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = _parseTab(widget.initialTab) ?? AnalyticsHubTab.missions;
  }

  @override
  void didUpdateWidget(covariant AnalyticsHubScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      final next = _parseTab(widget.initialTab);
      if (next != null && next != _tab) {
        setState(() => _tab = next);
      }
    }
  }

  AnalyticsHubTab? _parseTab(String? raw) {
    final v = raw?.trim().toLowerCase();
    switch (v) {
      case 'missions':
      case 'mission':
      case 'focus':
        return AnalyticsHubTab.missions;
      case 'habits':
      case 'habit':
        return AnalyticsHubTab.habits;
      case 'workout':
      case 'workouts':
      case 'gym':
        return AnalyticsHubTab.workout;
    }
    return null;
  }

  String _tabToQuery(AnalyticsHubTab tab) {
    switch (tab) {
      case AnalyticsHubTab.missions:
        return 'missions';
      case AnalyticsHubTab.habits:
        return 'habits';
      case AnalyticsHubTab.workout:
        return 'workout';
    }
  }

  Widget _segmentedSwitch() {
    Widget chip({
      required String label,
      required IconData icon,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: active ? AppTheme.primary.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: active ? AppTheme.primary.withValues(alpha: 0.35) : AppTheme.borderColor.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: active ? AppTheme.primary : AppTheme.textSecondary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: active ? AppTheme.primary : AppTheme.textSecondary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    void pick(AnalyticsHubTab t) {
      if (t == _tab) return;
      setState(() => _tab = t);
      // Keep URL in sync so you can deep-link from other pages.
      context.go('/stats?tab=${_tabToQuery(t)}');
    }

    return CyberCard(
      padding: AppTheme.cardPaddingDense,
      child: Row(
        children: [
          chip(
            label: 'Missions',
            icon: LucideIcons.target,
            active: _tab == AnalyticsHubTab.missions,
            onTap: () => pick(AnalyticsHubTab.missions),
          ),
          const SizedBox(width: 10),
          chip(
            label: 'Habits',
            icon: LucideIcons.checkSquare,
            active: _tab == AnalyticsHubTab.habits,
            onTap: () => pick(AnalyticsHubTab.habits),
          ),
          const SizedBox(width: 10),
          chip(
            label: 'Workout',
            icon: LucideIcons.flame,
            active: _tab == AnalyticsHubTab.workout,
            onTap: () => pick(AnalyticsHubTab.workout),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    switch (_tab) {
      case AnalyticsHubTab.missions:
        return const AnalyticsScreen(embed: true);
      case AnalyticsHubTab.habits:
        return const HabitAnalyticsScreen(embed: true);
      case AnalyticsHubTab.workout:
        return const WorkoutAnalyticsScreen(embed: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = switch (_tab) {
      AnalyticsHubTab.missions => 'Missions',
      AnalyticsHubTab.habits => 'Habits',
      AnalyticsHubTab.workout => 'Workout',
    };

    return Scaffold(
      appBar: PremiumAppBar(
        icon: LucideIcons.lineChart,
        title: 'Analytics',
        subtitle: subtitle,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        actions: const [AiInboxBellAction()],
      ),
      body: PageEntrance(
        child: PageContainer(
          padding: AppTheme.cardPaddingStandard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _segmentedSwitch(),
              const SizedBox(height: 14),
              Expanded(child: _content()),
            ],
          ),
        ),
      ),
    );
  }
}
