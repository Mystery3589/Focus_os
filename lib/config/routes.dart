import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/quests/quests_screen.dart';
import '../features/quests/mission_analytics_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/analytics/analytics_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/settings/customize_screen.dart';
import '../features/settings/profile_screen.dart';
import '../features/settings/instructions_screen.dart';
import '../features/settings/cloud_sync_screen.dart';
import '../features/settings/audit_log_screen.dart';
import '../features/settings/runtime_env_editor_screen.dart';
import '../features/settings/display_settings_screen.dart';
import '../features/settings/distraction_controls_screen.dart';
import '../features/settings/app_data_screen.dart';
import '../features/settings/diary_privacy_screen.dart';
import '../features/settings/font_picker_screen.dart';
import '../features/skills/skills_screen.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/habits/habits_screen.dart';
import '../features/habits/habit_analytics_screen.dart';
import '../features/ai_inbox/ai_inbox_screen.dart';
import '../features/stats/stat_allocation_screen.dart';
import '../features/doctrine/doctrine_screen.dart';
import '../features/notes/notes_screen.dart';
import '../features/diary/diary_screen.dart';
import '../features/achievements/achievements_screen.dart';
import '../features/finance/finance_screen.dart';
import '../shared/widgets/app_shell.dart';

CustomTransitionPage<void> _fadeSlidePage(GoRouterState state, Widget child) {
  final tween = Tween<Offset>(
    begin: const Offset(0.06, 0.0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeOutCubic));

  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 240),
    reverseTransitionDuration: const Duration(milliseconds: 200),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: animation.drive(tween),
          child: child,
        ),
      );
    },
  );
}

// Placeholder screens for other routes to prevent errors until implemented
class PlaceholderScreen extends StatelessWidget {
  final String title;
  const PlaceholderScreen(this.title, {super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: Center(child: Text("$title Screen")),
    );
  }
}

final router = GoRouter(
  initialLocation: '/',
  routes: [
    ShellRoute(
      builder: (context, state, child) {
        return AppShell(
          currentRoute: state.uri.path,
          child: child,
        );
      },
      routes: [
        GoRoute(
          path: '/',
          pageBuilder: (context, state) => const NoTransitionPage(child: DashboardScreen()),
        ),
        GoRoute(
          path: '/quests',
          pageBuilder: (context, state) {
            final domain = state.uri.queryParameters['domain'];
            // Accept only known values; anything else falls back to default behavior.
            final normalized = domain?.trim().toLowerCase();
            final allowed = normalized == null || normalized == 'all' || normalized == 'body' || normalized == 'mind';
            return _fadeSlidePage(
              state,
              QuestsScreen(initialDomain: allowed ? normalized : null),
            );
          },
        ),
        GoRoute(
          path: '/quests/analytics',
          pageBuilder: (context, state) => _fadeSlidePage(state, const MissionAnalyticsScreen()),
        ),
        GoRoute(
          path: '/equipment',
          redirect: (context, state) => '/',
        ),
        GoRoute(
          path: '/inventory',
          redirect: (context, state) => '/',
        ),
        GoRoute(
          path: '/focus',
          pageBuilder: (context, state) {
            final missionId = state.uri.queryParameters['missionId'];
            final heading = state.uri.queryParameters['heading'];
            final autoStart = state.uri.queryParameters['autostart'];
            final extraId = state.extra is String ? state.extra as String : null;
            return _fadeSlidePage(
              state,
              FocusScreen(
              initialMissionId: missionId ?? extraId,
              initialCustomHeading: heading,
              autoStartCustom: autoStart == '1' || autoStart == 'true',
              ),
            );
          },
        ),
        GoRoute(
          path: '/stats',
          pageBuilder: (context, state) {
            // Analytics is a single page; ignore any legacy tab query param.
            return _fadeSlidePage(state, const AnalyticsScreen(embed: false));
          },
        ),
        GoRoute(
          path: '/calendar',
          pageBuilder: (context, state) => _fadeSlidePage(state, const CalendarScreen()),
        ),
        GoRoute(
          path: '/finance',
          pageBuilder: (context, state) => _fadeSlidePage(state, const FinanceScreen()),
        ),
        GoRoute(
          path: '/habits',
          pageBuilder: (context, state) => _fadeSlidePage(state, const HabitsScreen()),
        ),
        GoRoute(
          path: '/habits/analytics',
          pageBuilder: (context, state) => _fadeSlidePage(state, const HabitAnalyticsScreen()),
        ),
        // Workout pages removed: keep legacy deep-links alive by redirecting.
        GoRoute(
          path: '/workout',
          redirect: (context, state) => '/quests?domain=body',
        ),
        GoRoute(
          path: '/workout/analytics',
          redirect: (context, state) => '/stats',
        ),
        // Legacy RPG pages removed: keep deep-links alive by redirecting.
        GoRoute(
          path: '/combat',
          redirect: (context, state) => '/',
        ),
        GoRoute(
          path: '/skills',
          pageBuilder: (context, state) => _fadeSlidePage(state, const SkillsScreen()),
        ),
        GoRoute(
          path: '/settings',
          pageBuilder: (context, state) => _fadeSlidePage(state, const SettingsScreen()),
        ),
        GoRoute(
          path: '/settings/customize',
          pageBuilder: (context, state) => _fadeSlidePage(state, const CustomizeScreen()),
        ),
        GoRoute(
          path: '/settings/profile',
          pageBuilder: (context, state) => _fadeSlidePage(state, const ProfileScreen()),
        ),
        GoRoute(
          path: '/settings/instructions',
          pageBuilder: (context, state) => _fadeSlidePage(state, const InstructionsScreen()),
        ),
        GoRoute(
          path: '/settings/sync',
          pageBuilder: (context, state) => _fadeSlidePage(state, const CloudSyncScreen()),
        ),
        GoRoute(
          path: '/settings/audit-log',
          pageBuilder: (context, state) => _fadeSlidePage(state, const AuditLogScreen()),
        ),
        GoRoute(
          path: '/settings/env',
          pageBuilder: (context, state) => _fadeSlidePage(state, const RuntimeEnvEditorScreen()),
        ),
        GoRoute(
          path: '/settings/display',
          pageBuilder: (context, state) => _fadeSlidePage(state, const DisplaySettingsScreen()),
        ),
        GoRoute(
          path: '/settings/distractions',
          pageBuilder: (context, state) => _fadeSlidePage(state, const DistractionControlsScreen()),
        ),
        GoRoute(
          path: '/settings/app-data',
          pageBuilder: (context, state) => _fadeSlidePage(state, const AppDataScreen()),
        ),
        GoRoute(
          path: '/settings/fonts',
          pageBuilder: (context, state) => _fadeSlidePage(state, const FontPickerScreen()),
        ),
        GoRoute(
          path: '/settings/diary-privacy',
          pageBuilder: (context, state) => _fadeSlidePage(state, const DiaryPrivacyScreen()),
        ),
        GoRoute(
          path: '/notes',
          pageBuilder: (context, state) => _fadeSlidePage(state, const NotesScreen()),
        ),
        GoRoute(
          path: '/diary',
          pageBuilder: (context, state) => _fadeSlidePage(state, const DiaryScreen()),
        ),
        GoRoute(
          path: '/achievements',
          pageBuilder: (context, state) => _fadeSlidePage(state, const AchievementsScreen()),
        ),
        GoRoute(
          path: '/fight-log',
          redirect: (context, state) => '/',
        ),
        GoRoute(
          path: '/ai-inbox',
          pageBuilder: (context, state) => _fadeSlidePage(state, const AiInboxScreen()),
        ),
        GoRoute(
          path: '/doctrine',
          pageBuilder: (context, state) => _fadeSlidePage(state, const DoctrineScreen()),
        ),
        GoRoute(
          path: '/allocate-stats',
          pageBuilder: (context, state) => _fadeSlidePage(state, const StatAllocationScreen()),
        ),
      ],
    ),
  ],
);
