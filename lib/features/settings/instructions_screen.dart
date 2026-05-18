import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';

class InstructionsScreen extends StatelessWidget {
  const InstructionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/settings');
            }
          },
        ),
        title: const Text('Instructions', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: const [
          AiInboxBellAction(),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingStandard,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('How to use Disciplo', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                SizedBox(height: 12),
                Text(
                  'Core loop:\n'
                  '• Missions (Quests): Create missions and track progress.\n'
                  '• Focus: Start a mission focus session. Only one mission can be active at a time.\n'
                  '• Pause/Resume: You can pause a mission and continue later.\n'
                  '• Abandon/Rejoin: Abandoned missions can be rejoined (when no other mission is open).\n'
                  '• Custom sessions: Focus without a mission.\n'
                  '• Analytics: Review recent focus sessions and trends.\n\n'
                  'Habits (writing-first):\n'
                  '• Habits → Build tab: write what you want to convert into a habit, then convert it into a tracked Habit.\n'
                  '• Habits → Break tab: write what you want to remove from your life, then convert it into Doctrine.\n'
                  '• Habits → Tracker tab: mark daily completions (once done for a day, it can’t be undone).\n\n'
                  'Doctrine (Principles):\n'
                  '• Settings → Doctrine: add principles (rules) you want to live by.\n'
                  '• The app interprets some rules automatically (offline MVP) and logs adherence/violations.\n'
                  '• Current MVP detections include: “no breaks during focus” and “don\'t abandon missions”.\n\n'
                  'Cloud + multi-device notes:\n'
                  '• If you use Google Drive sync, the app may show a focus session as running on another device and allow takeover.\n'
                  '• Settings → Cloud storage includes a destructive “Reset cloud data” action (use with care).\n\n'
                  'Wellbeing (Body / Mind):\n'
                  '• Your headline scores are Body% and Mind% (0–100).\n'
                  '• These scores reflect your consistency across missions and habits over time.\n'
                  '• If AI scoring isn’t configured, your scores won’t update (you can configure it in Settings → Runtime env).\n',
                  style: TextStyle(color: AppTheme.textPrimary, height: 1.5),
                ),
                SizedBox(height: 8),
                Text(
                  'Tip: If you feel stuck, make missions smaller and time-box them with Pomodoro.',
                  style: TextStyle(color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
