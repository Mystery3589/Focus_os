import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../features/analytics/analytics_screen.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';

/// A Missions-first entry point into analytics.
///
/// This screen exists so the Missions page can open analytics and the back
/// button returns to Missions (mirrors Habits -> Habit analytics).
class MissionAnalyticsScreen extends StatelessWidget {
  const MissionAnalyticsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/quests'),
        ),
        title: const Text('Mission analytics', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          IconButton(
            tooltip: 'Open in Analytics hub',
            onPressed: () => context.go('/stats?tab=missions'),
            icon: const Icon(LucideIcons.layoutGrid),
          ),
        ],
      ),
      body: const AnalyticsScreen(embed: true),
    );
  }
}
