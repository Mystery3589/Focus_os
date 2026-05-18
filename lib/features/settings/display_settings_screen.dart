import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class DisplaySettingsScreen extends ConsumerWidget {
  const DisplaySettingsScreen({super.key});

  Widget _densityPicker(BuildContext context, WidgetRef ref, UiSettings ui) {
    Widget chip({
      required String label,
      required String value,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppTheme.motionFast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: active ? AppTheme.primary.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              border: Border.all(
                color: active
                    ? AppTheme.primary.withValues(alpha: 0.35)
                    : AppTheme.borderColor.withValues(alpha: 0.45),
              ),
            ),
            child: Center(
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
          ),
        ),
      );
    }

    void setDensity(String v) {
      if (ui.density == v) return;
      ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(density: v));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Density',
          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Comfortable uses the default spacing. Compact fits more information on screen.',
          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), height: 1.35),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            chip(
              label: 'Comfortable',
              value: 'comfortable',
              active: ui.density == 'comfortable',
              onTap: () => setDensity('comfortable'),
            ),
            const SizedBox(width: 10),
            chip(
              label: 'Compact',
              value: 'compact',
              active: ui.density == 'compact',
              onTap: () => setDensity('compact'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _navStylePicker(BuildContext context, WidgetRef ref, UiSettings ui) {
    // Use a pill segmented control style that matches the Analytics hub chips.
    Widget chip({
      required String label,
      required String value,
      required bool active,
      required VoidCallback onTap,
    }) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
          onTap: onTap,
          child: AnimatedContainer(
            duration: AppTheme.motionFast,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: active ? AppTheme.primary.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              border: Border.all(
                color: active
                    ? AppTheme.primary.withValues(alpha: 0.35)
                    : AppTheme.borderColor.withValues(alpha: 0.45),
              ),
            ),
            child: Center(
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
          ),
        ),
      );
    }

    void setNav(String v) {
      if (ui.desktopNav == v) return;
      ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(desktopNav: v));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Desktop navigation',
          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        Text(
          'Choose how navigation looks on wide screens. Auto uses a sidebar on desktop/web and keeps bottom navigation on mobile.',
          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), height: 1.35),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            chip(
              label: 'Auto',
              value: 'auto',
              active: ui.desktopNav == 'auto',
              onTap: () => setNav('auto'),
            ),
            const SizedBox(width: 10),
            chip(
              label: 'Sidebar',
              value: 'sidebar',
              active: ui.desktopNav == 'sidebar',
              onTap: () => setNav('sidebar'),
            ),
            const SizedBox(width: 10),
            chip(
              label: 'Bottom',
              value: 'bottom',
              active: ui.desktopNav == 'bottom',
              onTap: () => setNav('bottom'),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ui = ref.watch(userProvider.select((u) => u.ui));

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Display', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      ),
      body: PageEntrance(
        child: Padding(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingDense,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SwitchListTile(
                  value: ui.fullscreen,
                  onChanged: (v) {
                    ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(fullscreen: v));
                  },
                  title: const Text('Fullscreen mode', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text(
                    'Hide system UI while using the app (mobile supported; desktop behavior varies).',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  activeThumbColor: AppTheme.primary,
                ),

                const SizedBox(height: 6),
                SwitchListTile(
                  value: ui.reduceMotion,
                  onChanged: (v) {
                    ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(reduceMotion: v));
                  },
                  title: const Text('Reduce motion', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text(
                    'Disables most animations and motion effects (recommended if you’re sensitive to motion).',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  activeThumbColor: AppTheme.primary,
                ),

                const SizedBox(height: 6),
                SwitchListTile(
                  value: ui.highContrast,
                  onChanged: (v) {
                    ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(highContrast: v));
                  },
                  title: const Text('High contrast', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text(
                    'Increases contrast for borders and focus states (recommended in bright environments).',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  activeThumbColor: AppTheme.primary,
                ),

                const SizedBox(height: 6),
                SwitchListTile(
                  value: ui.hapticsEnabled,
                  onChanged: (v) {
                    ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(hapticsEnabled: v));
                  },
                  title: const Text('Haptics', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text(
                    'Adds tactile feedback to key actions (start/pause/complete) on supported devices.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  activeThumbColor: AppTheme.primary,
                ),

                if (kDebugMode) ...[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    value: ui.devPerfOverlay,
                    onChanged: (v) {
                      ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(devPerfOverlay: v));
                    },
                    title: const Text('Performance overlay (dev)', style: TextStyle(color: AppTheme.textPrimary)),
                    subtitle: const Text(
                      'Shows FPS bars + a rebuild counter HUD (debug builds only).',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                    activeThumbColor: AppTheme.primary,
                  ),
                ],

                const SizedBox(height: 10),
                Divider(color: AppTheme.borderColor.withValues(alpha: 0.5)),
                const SizedBox(height: 10),

                _densityPicker(context, ref, ui),

                const SizedBox(height: 6),
                SwitchListTile(
                  value: ui.noiseOverlay,
                  onChanged: (v) {
                    ref.read(userProvider.notifier).updateUiSettings(ui.copyWith(noiseOverlay: v));
                  },
                  title: const Text('Noise overlay', style: TextStyle(color: AppTheme.textPrimary)),
                  subtitle: const Text(
                    'Adds a subtle grain texture to the UI (very low intensity).',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                  activeThumbColor: AppTheme.primary,
                ),

                const SizedBox(height: 10),
                Divider(color: AppTheme.borderColor.withValues(alpha: 0.5)),
                const SizedBox(height: 10),

                _navStylePicker(context, ref, ui),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
