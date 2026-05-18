import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/focus_shield_service.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class DistractionControlsScreen extends ConsumerStatefulWidget {
  const DistractionControlsScreen({super.key});

  @override
  ConsumerState<DistractionControlsScreen> createState() => _DistractionControlsScreenState();
}

class _DistractionControlsScreenState extends ConsumerState<DistractionControlsScreen> {
  bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get _isWindows => !kIsWeb && defaultTargetPlatform == TargetPlatform.windows;

  Future<void> _editPackages({
    required String title,
    required List<String> current,
    required void Function(List<String>) onSave,
  }) async {
    final controller = TextEditingController(text: current.join('\n'));
    final helperText = _isWindows
        ? 'Enter Windows executable names (one per line), e.g. chrome.exe'
        : 'Enter Android package names, one per line.';
    final hintText = _isWindows
        ? 'chrome.exe\nDiscord.exe\nsteam.exe'
        : 'com.instagram.android\ncom.google.android.youtube';

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: Text(
            title,
            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(helperText, style: const TextStyle(color: AppTheme.textSecondary)),
                const SizedBox(height: 10),
                TextField(
                  controller: controller,
                  style: const TextStyle(
                    color: AppTheme.textPrimary,
                    fontFamily: 'monospace',
                    fontSize: 12,
                  ),
                  minLines: 6,
                  maxLines: 12,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: hintText,
                    hintStyle: const TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.black,
              ),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (!mounted || ok != true) return;

    final packages = controller.text
        .split(RegExp(r'[\n\r]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet()
        .toList();
    packages.sort();
    onSave(packages);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(userProvider.select((u) => u.distractionControls));

    final supportedText = _isAndroid
        ? 'Android: OS-level controls (requires special permissions).'
        : _isWindows
            ? 'Windows: “soft” guard only (best-effort). Disciplo can bring itself to the front, but cannot truly block other apps/notifications.'
            : 'Not supported on this platform.';

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'Distraction controls',
          style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
        ),
      ),
      body: PageEntrance(
        child: ListView(
          padding: AppTheme.cardPaddingStandard,
          children: [
            CyberCard(
              padding: AppTheme.cardPaddingDense,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(supportedText, style: const TextStyle(color: AppTheme.textSecondary)),
                  const SizedBox(height: 10),
                  if (_isAndroid)
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            FocusShieldService.instance.openNotificationListenerSettings();
                          },
                          icon: const Icon(LucideIcons.bellOff, size: 18),
                          label: const Text('Notification access'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            FocusShieldService.instance.openAccessibilitySettings();
                          },
                          icon: const Icon(LucideIcons.hand, size: 18),
                          label: const Text('Accessibility'),
                        ),
                      ],
                    ),
                  if (_isWindows)
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () {
                            FocusShieldService.instance.openWindowsNotificationsSettings();
                          },
                          icon: const Icon(LucideIcons.bell, size: 18),
                          label: const Text('Notifications settings'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () {
                            FocusShieldService.instance.openWindowsDoNotDisturbSettings();
                          },
                          icon: const Icon(LucideIcons.moon, size: 18),
                          label: const Text('Do Not Disturb'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    value: settings.enabled,
                    onChanged: (_isAndroid || _isWindows)
                        ? (v) {
                            ref
                                .read(userProvider.notifier)
                                .updateDistractionControls(settings.copyWith(enabled: v));
                          }
                        : null,
                    activeThumbColor: AppTheme.primary,
                    title: const Text('Enable', style: TextStyle(color: AppTheme.textPrimary)),
                    subtitle: const Text(
                      'Master toggle for all distraction controls.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                  const Divider(height: 16, color: AppTheme.borderColor),
                  SwitchListTile(
                    value: settings.blockNotificationsDuringFocus,
                    onChanged: _isAndroid && settings.enabled
                        ? (v) {
                            ref
                                .read(userProvider.notifier)
                                .updateDistractionControls(settings.copyWith(blockNotificationsDuringFocus: v));
                          }
                        : null,
                    activeThumbColor: AppTheme.primary,
                    title: const Text(
                      'Block notifications during focus',
                      style: TextStyle(color: AppTheme.textPrimary),
                    ),
                    subtitle: Text(
                      _isWindows
                          ? 'Windows can’t cancel other apps\' notifications. Use Do Not Disturb/Focus Assist.'
                          : 'Blocked apps: ${settings.blockedNotificationPackages.length}',
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _isAndroid && settings.enabled
                          ? () => _editPackages(
                                title: 'Blocked notification packages',
                                current: settings.blockedNotificationPackages,
                                onSave: (pkgs) {
                                  ref
                                      .read(userProvider.notifier)
                                      .updateDistractionControls(settings.copyWith(blockedNotificationPackages: pkgs));
                                },
                              )
                          : null,
                      icon: const Icon(LucideIcons.list, size: 16),
                      label: const Text('Edit list'),
                    ),
                  ),
                  const Divider(height: 16, color: AppTheme.borderColor),
                  SwitchListTile(
                    value: settings.blockAppsDuringFocus,
                    onChanged: (_isAndroid || _isWindows) && settings.enabled
                        ? (v) {
                            ref
                                .read(userProvider.notifier)
                                .updateDistractionControls(settings.copyWith(blockAppsDuringFocus: v));
                          }
                        : null,
                    activeThumbColor: AppTheme.primary,
                    title: const Text('Block apps during focus', style: TextStyle(color: AppTheme.textPrimary)),
                    subtitle: Text(
                      _isWindows
                          ? 'Allowed executables: ${settings.allowedAppPackages.length} (soft enforcement)'
                          : 'Allowed apps: ${settings.allowedAppPackages.length}',
                      style: const TextStyle(color: AppTheme.textSecondary),
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: (_isAndroid || _isWindows) && settings.enabled
                          ? () => _editPackages(
                                title: _isWindows ? 'Allowed app executables' : 'Allowed app packages',
                                current: settings.allowedAppPackages,
                                onSave: (pkgs) {
                                  ref
                                      .read(userProvider.notifier)
                                      .updateDistractionControls(settings.copyWith(allowedAppPackages: pkgs));
                                },
                              )
                          : null,
                      icon: const Icon(LucideIcons.shield, size: 16),
                      label: const Text('Edit allowed apps'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            CyberCard(
              padding: AppTheme.cardPaddingDense,
              child: Text(
                _isAndroid
                    ? 'Note: On Android, these features require enabling a Notification Listener and/or Accessibility Service in system settings. Use the buttons above to open the correct pages, then enable Disciplo.'
                    : _isWindows
                        ? 'Note: On Windows, the app can only do “soft” enforcement (bring itself to the front). For notifications, use system Do Not Disturb/Focus Assist.'
                        : 'Note: This feature is not supported on this platform.',
                style: const TextStyle(color: AppTheme.textSecondary),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
