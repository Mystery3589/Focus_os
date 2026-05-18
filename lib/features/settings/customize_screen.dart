import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/premium_list_tile.dart';

class CustomizationTemplate {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final List<String> changes;
  final Future<void> Function(WidgetRef ref) apply;

  const CustomizationTemplate({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.changes,
    required this.apply,
  });
}

Future<void> _applyBalancedTemplate(WidgetRef ref) async {
  final notifier = ref.read(userProvider.notifier);
  final user = ref.read(userProvider);

  notifier.updateUiSettings(
    user.ui.copyWith(
      fullscreen: false,
      reduceMotion: false,
      highContrast: false,
      hapticsEnabled: true,
      density: 'comfortable',
      noiseOverlay: false,
      desktopNav: 'auto',
    ),
  );

  notifier.updateFocusSettings(
    user.focus.settings.copyWith(
      mode: 'pomodoro',
      intentPreset: 'study',
      lockControls: false,
      clockStyle: 'normal',
      flipClockSoundEnabled: false,
      pomodoro: user.focus.settings.pomodoro.copyWith(
        focusMinutes: 25,
        breakMinutes: 5,
      ),
      notifications: user.focus.settings.notifications.copyWith(
        enabled: true,
        pausedMissionReminder: true,
        dueDateReminder: true,
        eventReminder: false,
        habitReminder: false,
      ),
      whiteNoise: user.focus.settings.whiteNoise.copyWith(
        enabled: false,
        preset: 'thunderstorm',
        volume: 0.45,
        customPath: null,
      ),
      breaks: user.focus.settings.breaks.copyWith(
        enabled: true,
        minIntervalMinutes: 45,
        maxIntervalMinutes: 90,
        breakMinutes: 5,
        skipBonusXp: 15,
      ),
      aiDirector: user.focus.settings.aiDirector.copyWith(
        fatigueCapBase: 100,
        fatigueCapPerLevel: 2,
        fatigueCapMax: 200,
        allowBreakOffersDuringRunning: true,
        breakAggressiveness: 1.0,
      ),
    ),
  );

  notifier.updateDistractionControls(
    user.distractionControls.copyWith(
      enabled: false,
      blockNotificationsDuringFocus: true,
      blockAppsDuringFocus: false,
    ),
  );
}

Future<void> _applyDeepFocusTemplate(WidgetRef ref) async {
  final notifier = ref.read(userProvider.notifier);
  final user = ref.read(userProvider);

  notifier.updateUiSettings(
    user.ui.copyWith(
      fullscreen: true,
      reduceMotion: true,
      highContrast: false,
      hapticsEnabled: true,
      density: 'compact',
      noiseOverlay: true,
      desktopNav: 'sidebar',
    ),
  );

  notifier.updateFocusSettings(
    user.focus.settings.copyWith(
      mode: 'pomodoro',
      intentPreset: 'deep_work',
      lockControls: true,
      clockStyle: 'normal',
      flipClockSoundEnabled: false,
      pomodoro: user.focus.settings.pomodoro.copyWith(
        focusMinutes: 50,
        breakMinutes: 10,
      ),
      notifications: user.focus.settings.notifications.copyWith(
        enabled: true,
        pausedMissionReminder: true,
        dueDateReminder: true,
        eventReminder: false,
        habitReminder: false,
      ),
      whiteNoise: user.focus.settings.whiteNoise.copyWith(
        enabled: true,
        preset: 'thunderstorm',
        volume: 0.35,
        customPath: null,
      ),
      breaks: user.focus.settings.breaks.copyWith(
        enabled: true,
        minIntervalMinutes: 50,
        maxIntervalMinutes: 90,
        breakMinutes: 8,
        skipBonusXp: 20,
      ),
      aiDirector: user.focus.settings.aiDirector.copyWith(
        fatigueCapBase: 110,
        fatigueCapPerLevel: 3,
        fatigueCapMax: 220,
        allowBreakOffersDuringRunning: false,
        breakAggressiveness: 1.4,
      ),
    ),
  );

  notifier.updateDistractionControls(
    user.distractionControls.copyWith(
      enabled: true,
      blockNotificationsDuringFocus: true,
      blockAppsDuringFocus: false,
    ),
  );
}

Future<void> _applyStudySprintTemplate(WidgetRef ref) async {
  final notifier = ref.read(userProvider.notifier);
  final user = ref.read(userProvider);

  notifier.updateUiSettings(
    user.ui.copyWith(
      fullscreen: false,
      reduceMotion: false,
      highContrast: false,
      hapticsEnabled: true,
      density: 'comfortable',
      noiseOverlay: false,
      desktopNav: 'auto',
    ),
  );

  notifier.updateFocusSettings(
    user.focus.settings.copyWith(
      mode: 'pomodoro',
      intentPreset: 'study',
      lockControls: false,
      clockStyle: 'normal',
      flipClockSoundEnabled: false,
      pomodoro: user.focus.settings.pomodoro.copyWith(
        focusMinutes: 25,
        breakMinutes: 5,
      ),
      notifications: user.focus.settings.notifications.copyWith(
        enabled: true,
        pausedMissionReminder: true,
        dueDateReminder: true,
        eventReminder: false,
        habitReminder: true,
      ),
      whiteNoise: user.focus.settings.whiteNoise.copyWith(
        enabled: false,
        preset: 'thunderstorm',
        volume: 0.45,
        customPath: null,
      ),
      breaks: user.focus.settings.breaks.copyWith(
        enabled: true,
        minIntervalMinutes: 35,
        maxIntervalMinutes: 70,
        breakMinutes: 5,
        skipBonusXp: 15,
      ),
      aiDirector: user.focus.settings.aiDirector.copyWith(
        fatigueCapBase: 100,
        fatigueCapPerLevel: 2,
        fatigueCapMax: 200,
        allowBreakOffersDuringRunning: true,
        breakAggressiveness: 0.95,
      ),
    ),
  );

  notifier.updateDistractionControls(
    user.distractionControls.copyWith(
      enabled: false,
      blockNotificationsDuringFocus: true,
      blockAppsDuringFocus: false,
    ),
  );
}

Future<void> _applyNightFlowTemplate(WidgetRef ref) async {
  final notifier = ref.read(userProvider.notifier);
  final user = ref.read(userProvider);

  notifier.updateUiSettings(
    user.ui.copyWith(
      fullscreen: false,
      reduceMotion: true,
      highContrast: true,
      hapticsEnabled: false,
      density: 'compact',
      noiseOverlay: false,
      desktopNav: 'auto',
    ),
  );

  notifier.updateFocusSettings(
    user.focus.settings.copyWith(
      mode: 'stopwatch',
      intentPreset: 'custom',
      lockControls: true,
      clockStyle: 'flip',
      flipClockSoundEnabled: true,
      pomodoro: user.focus.settings.pomodoro.copyWith(
        focusMinutes: 40,
        breakMinutes: 8,
      ),
      notifications: user.focus.settings.notifications.copyWith(
        enabled: true,
        pausedMissionReminder: true,
        dueDateReminder: true,
        eventReminder: false,
        habitReminder: false,
      ),
      whiteNoise: user.focus.settings.whiteNoise.copyWith(
        enabled: true,
        preset: 'rain',
        volume: 0.3,
        customPath: null,
      ),
      breaks: user.focus.settings.breaks.copyWith(
        enabled: true,
        minIntervalMinutes: 60,
        maxIntervalMinutes: 120,
        breakMinutes: 10,
        skipBonusXp: 10,
      ),
      aiDirector: user.focus.settings.aiDirector.copyWith(
        fatigueCapBase: 100,
        fatigueCapPerLevel: 2,
        fatigueCapMax: 180,
        allowBreakOffersDuringRunning: true,
        breakAggressiveness: 0.85,
      ),
    ),
  );

  notifier.updateDistractionControls(
    user.distractionControls.copyWith(
      enabled: true,
      blockNotificationsDuringFocus: true,
      blockAppsDuringFocus: false,
    ),
  );
}

final customizationTemplates = <CustomizationTemplate>[
  CustomizationTemplate(
    id: 'balanced',
    title: 'Balanced',
    subtitle: 'Stable defaults for most people',
    icon: LucideIcons.slidersHorizontal,
    changes: const [
      'Comfortable spacing',
      '25/5 focus rhythm',
      'Notifications on',
      'Lightweight reminders',
    ],
    apply: _applyBalancedTemplate,
  ),
  CustomizationTemplate(
    id: 'deep_focus',
    title: 'Deep Focus',
    subtitle: 'Lower distraction, longer work blocks',
    icon: LucideIcons.zap,
    changes: const [
      'Compact layout',
      'Fullscreen mode',
      '50/10 focus rhythm',
      'White noise + locked controls',
    ],
    apply: _applyDeepFocusTemplate,
  ),
  CustomizationTemplate(
    id: 'study_sprint',
    title: 'Study Sprint',
    subtitle: 'Good for learning sessions and revision',
    icon: LucideIcons.bookOpen,
    changes: const [
      'Comfortable layout',
      '25/5 study rhythm',
      'Habit reminders on',
      'Quiet background',
    ],
    apply: _applyStudySprintTemplate,
  ),
  CustomizationTemplate(
    id: 'night_flow',
    title: 'Night Flow',
    subtitle: 'High contrast and low motion for late work',
    icon: LucideIcons.moonStar,
    changes: const [
      'High contrast',
      'Reduced motion',
      'Flip clock',
      'Rain ambience',
    ],
    apply: _applyNightFlowTemplate,
  ),
];

class CustomizeScreen extends ConsumerWidget {
  const CustomizeScreen({super.key});

  Future<void> _applyTemplate(
    BuildContext context,
    WidgetRef ref,
    CustomizationTemplate template,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: Text(
            'Apply ${template.title}?',
            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'This will apply a batch of settings based on the ${template.title.toLowerCase()} template. You can still fine-tune everything afterward.',
            style: const TextStyle(color: AppTheme.textSecondary, height: 1.35),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
              ),
              child: const Text('Apply'),
            ),
          ],
        );
      },
    );

    if (ok != true) return;

    await template.apply(ref);
    if (!context.mounted) return;

    AppToast.show(
      context,
      message: '${template.title} template applied.',
      icon: LucideIcons.sparkles,
      duration: const Duration(seconds: 4),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(userProvider);

    final manualLinks = <_CustomizeLink>[
      _CustomizeLink(
        title: 'Display',
        subtitle: 'Fullscreen, motion, density, and contrast',
        icon: LucideIcons.monitor,
        route: '/settings/display',
      ),
      _CustomizeLink(
        title: 'Focus session',
        subtitle: 'Open the live focus screen to fine-tune behavior',
        icon: LucideIcons.timer,
        route: '/focus',
      ),
      _CustomizeLink(
        title: 'Cloud sync',
        subtitle: 'Backup, restore, and Drive sync',
        icon: LucideIcons.cloud,
        route: '/settings/sync',
      ),
      _CustomizeLink(
        title: 'Fonts',
        subtitle: 'Select app font and preview',
        icon: LucideIcons.type,
        route: '/settings/fonts',
      ),
      _CustomizeLink(
        title: 'Distraction controls',
        subtitle: 'Block apps and notifications while focused',
        icon: LucideIcons.shield,
        route: '/settings/distractions',
      ),
      _CustomizeLink(
        title: 'Diary privacy',
        subtitle: 'Lock sensitive content with device auth',
        icon: LucideIcons.lock,
        route: '/settings/diary-privacy',
      ),
      _CustomizeLink(
        title: 'Profile',
        subtitle: 'Name, job, and title preferences',
        icon: LucideIcons.user,
        route: '/settings/profile',
      ),
    ];

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Customize',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CyberCard(
                padding: AppTheme.cardPaddingStandard,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Template-based setup',
                      style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Pick a starting point that matches how you work. Each template batches existing settings, so you can tune the rest of the app after applying it.',
                      style: TextStyle(
                        color: AppTheme.textSecondary.withValues(alpha: 0.95),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _Pill(label: 'Focus'),
                        _Pill(label: 'Display'),
                        _Pill(label: 'Privacy'),
                        _Pill(label: 'Sync'),
                        _Pill(label: 'Notifications'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Current layout: ${current.ui.density}, ${current.ui.desktopNav}, ${current.focus.settings.mode}',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Templates',
                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
              ),
              const SizedBox(height: 8),
              for (final template in customizationTemplates) ...[
                _TemplateCard(
                  template: template,
                  onApply: () => _applyTemplate(context, ref, template),
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 4),
              CyberCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Text(
                        'Fine-tune manually',
                        style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                      ),
                    ),
                    for (int i = 0; i < manualLinks.length; i++) ...[
                      PremiumListTile(
                        icon: manualLinks[i].icon,
                        title: manualLinks[i].title,
                        subtitle: manualLinks[i].subtitle,
                        onTap: () => context.push(manualLinks[i].route),
                      ),
                      if (i != manualLinks.length - 1)
                        const Divider(height: 1, color: AppTheme.borderColor),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  final CustomizationTemplate template;
  final VoidCallback onApply;

  const _TemplateCard({required this.template, required this.onApply});

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      padding: AppTheme.cardPaddingStandard,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.primary.withValues(alpha: 0.25)),
                ),
                child: Icon(template.icon, color: AppTheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      template.title,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      template.subtitle,
                      style: const TextStyle(color: AppTheme.textSecondary, height: 1.3),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final change in template.changes) _Pill(label: change)],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onApply,
              icon: const Icon(LucideIcons.sparkles, size: 18),
              label: const Text('Apply template'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;

  const _Pill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Text(
        label,
        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _CustomizeLink {
  final String title;
  final String subtitle;
  final IconData icon;
  final String route;

  const _CustomizeLink({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.route,
  });
}
