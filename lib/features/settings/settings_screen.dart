import 'dart:async';
import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/models/focus_session.dart';
import '../../shared/services/app_cache_service.dart';
import '../../shared/services/local_backup_service.dart';
import '../../shared/services/drive_sync_service.dart';
import '../../shared/services/sensitive_screen_lock_prefs.dart';
import '../../shared/services/audit_log_service.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/premium_list_tile.dart';
import '../../shared/widgets/sync_status_format.dart';
import '../../shared/widgets/premium_chip.dart';
import '../../shared/widgets/app_toast.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  late final TextEditingController _searchController;
  String _query = '';

  // Best-effort: used only for the Settings list subtitle.
  bool _driveSummaryLoading = false;
  bool _driveDesktopConfigMissing = false;
  bool _driveConflictPending = false;
  DriveSyncStatus? _driveStatus;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchController.addListener(() {
      final next = _searchController.text.trim();
      if (next == _query) return;
      setState(() => _query = next);
    });

    // Best-effort, non-blocking: load Drive sync summary for the Cloud storage row.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_refreshDriveSummaryBestEffort());
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshDriveSummaryBestEffort() async {
    if (!mounted) return;
    if (_driveSummaryLoading) return;
    setState(() => _driveSummaryLoading = true);

    try {
      final prefs = await SharedPreferences.getInstance();
      final conflictPending = prefs.getBool(DriveSyncService.prefConflictPending) ?? false;

      // Note: do not force interactive sign-in here; this should remain a
      // lightweight summary for the settings list.
      final status = await DriveSyncService.instance.getStatus();

      if (!mounted) return;
      setState(() {
        _driveDesktopConfigMissing = DriveSyncService.instance.isDesktopConfigMissing;
        _driveConflictPending = conflictPending;
        _driveStatus = status;
      });
    } catch (_) {
      // Best-effort: keep previous values.
    } finally {
      if (mounted) setState(() => _driveSummaryLoading = false);
    }
  }

  Future<void> _clearCaches(BuildContext context) async {
    final confirm = await _confirmClearCaches(context);
    if (confirm != true) return;

    try {
      final result = await AppCacheService.instance.clearAllCaches();
      if (!context.mounted) return;

      AppToast.show(
        context,
        message: result.removedPrefKeys <= 0
            ? 'Caches cleared.'
            : 'Caches cleared (${result.removedPrefKeys} entries).',
        duration: const Duration(seconds: 4),
      );
    } catch (_) {
      if (!context.mounted) return;
      AppToast.show(context, message: 'Could not clear caches right now.');
    }
  }

  Future<bool?> _confirmClearCaches(BuildContext context) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Clear caches?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: const Text(
            'This clears cached downloads (online calendars, holiday lists) and image memory cache.\n\n'
            'It will not delete your saved data, backups, or sync settings.',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Clear'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final userStats = ref.watch(userProvider);
    final focusSettings = userStats.focus.settings;

    final cloudStorageSubtitle = SyncStatusFormat.settingsSubtitle(
      _driveStatus,
      conflictPending: _driveConflictPending,
      desktopConfigMissing: _driveDesktopConfigMissing,
    );

    final sections = <_SettingsSection>[
      _SettingsSection(
        title: 'Account & progress',
        options: [
          _SettingsOption(
            title: 'Profile',
            subtitle: 'Name, job, title',
            icon: LucideIcons.user,
            onTap: () => context.push('/settings/profile'),
            keywords: const ['profile', 'name', 'job', 'title', 'player'],
          ),
          _SettingsOption(
            title: 'Achievements',
            subtitle: 'Unlocked jobs/titles + custom rewards',
            icon: LucideIcons.trophy,
            onTap: () => context.push('/achievements'),
            keywords: const ['achievement', 'achievements', 'trophy', 'reward', 'jobs', 'titles', 'custom'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Focus & discipline',
        options: [
          _SettingsOption(
            title: 'Focus defaults',
            subtitle: 'Pomodoro/Stopwatch and timer defaults',
            icon: LucideIcons.timer,
            onTap: () => _showFocusDefaultsDialog(context, ref, focusSettings),
            keywords: const ['focus', 'defaults', 'pomodoro', 'stopwatch', 'timer', 'break'],
          ),
          _SettingsOption(
            title: 'AI director',
            subtitle: 'Fatigue cap growth and break pacing',
            icon: LucideIcons.brain,
            onTap: () => _showAiDirectorDialog(context, ref, focusSettings),
            keywords: const ['ai', 'director', 'fatigue', 'max', 'break', 'pacing', 'progression', 'level'],
          ),
          _SettingsOption(
            title: 'Distraction controls',
            subtitle: 'Block selected apps/notifications during focus (Android)',
            icon: LucideIcons.shield,
            onTap: () => context.push('/settings/distractions'),
            keywords: const ['distraction', 'block', 'notifications', 'apps', 'allowed', 'focus', 'android'],
          ),
          _SettingsOption(
            title: 'Doctrine',
            subtitle: 'Principles & rule tracking',
            icon: LucideIcons.book,
            onTap: () => context.push('/doctrine'),
            keywords: const ['doctrine', 'principles', 'rules', 'discipline', 'ethics'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Notes & privacy',
        options: [
          _SettingsOption(
            title: 'Notes',
            subtitle: 'Quick notes and ideas',
            icon: LucideIcons.stickyNote,
            onTap: () => context.push('/notes'),
            keywords: const ['notes', 'note', 'memo', 'write', 'ideas'],
          ),
          _SettingsOption(
            title: 'Diary',
            subtitle: 'Daily journal entries',
            icon: LucideIcons.bookOpen,
            onTap: () => context.push('/diary'),
            keywords: const ['diary', 'journal', 'daily', 'entries', 'write'],
          ),
          _SettingsOption(
            title: 'Diary privacy',
            subtitle: 'Lock diary + protect reset',
            icon: LucideIcons.lock,
            onTap: () => context.push('/settings/diary-privacy'),
            keywords: const ['diary', 'privacy', 'lock', 'password', 'pin', 'biometric', 'reset', 'clear'],
          ),
          _SettingsOption(
            title: 'Sensitive screen lock',
            subtitle: 'Require device unlock for AI Inbox and cloud restore',
            icon: LucideIcons.shield,
            onTap: () => _showSensitiveScreenLockDialog(context),
            keywords: const ['lock', 'privacy', 'security', 'biometric', 'device', 'ai', 'inbox', 'cloud', 'restore'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Device & display',
        options: [
          _SettingsOption(
            title: 'Customize',
            subtitle: 'Apply templates for your preferred setup',
            icon: LucideIcons.layoutTemplate,
            onTap: () => context.push('/settings/customize'),
            keywords: const ['custom', 'customize', 'template', 'templates', 'preset', 'personalize', 'preferences'],
          ),
          _SettingsOption(
            title: 'Display',
            subtitle: 'Fullscreen mode and UI',
            icon: LucideIcons.monitor,
            onTap: () => context.push('/settings/display'),
            keywords: const ['display', 'fullscreen', 'ui', 'screen', 'density', 'motion', 'noise'],
          ),
          _SettingsOption(
            title: 'Instructions',
            subtitle: 'How to use the app',
            icon: LucideIcons.bookOpen,
            onTap: () => context.push('/settings/instructions'),
            keywords: const ['instructions', 'help', 'guide', 'how', 'tutorial'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Data & storage',
        options: [
          _SettingsOption(
            title: 'Backup & restore',
            subtitle: 'Export/import JSON (local backup)',
            icon: LucideIcons.save,
            onTap: () => _showBackupDialog(context, ref),
            keywords: const ['backup', 'restore', 'export', 'import', 'json', 'sync', 'copy'],
          ),
          _SettingsOption(
            title: 'Audit log',
            subtitle: 'Sync actions, restores, critical changes',
            icon: LucideIcons.scrollText,
            onTap: () => context.push('/settings/audit-log'),
            keywords: const ['audit', 'log', 'sync', 'restore', 'import', 'export', 'history'],
          ),
          _SettingsOption(
            title: 'Runtime env (.env)',
            subtitle: 'Edit runtime configuration (no rebuild)',
            icon: LucideIcons.fileCog,
            onTap: () => context.push('/settings/env'),
            keywords: const ['env', '.env', 'runtime', 'config', 'keys', 'secrets', 'oauth'],
          ),
          _SettingsOption(
            title: 'App data',
            subtitle: 'View your saved JSON state',
            icon: LucideIcons.database,
            onTap: () => context.push('/settings/app-data'),
            keywords: const ['app data', 'data', 'json', 'export', 'debug'],
          ),
          _SettingsOption(
            title: 'Clear caches',
            subtitle: 'Clear cached calendar downloads and holiday lists',
            icon: LucideIcons.refreshCcw,
            onTap: () => _clearCaches(context),
            keywords: const ['clear', 'cache', 'caches', 'calendar', 'holiday', 'download', 'storage'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Cloud sync',
        options: [
          _SettingsOption(
            title: 'Cloud storage',
            subtitle: cloudStorageSubtitle,
            icon: LucideIcons.cloud,
            onTap: () async {
              // Refresh so the subtitle is up-to-date right before opening.
              await _refreshDriveSummaryBestEffort();
              if (context.mounted) context.push('/settings/sync');
            },
            keywords: const ['cloud', 'sync', 'google', 'drive', 'backup', 'restore'],
          ),
        ],
      ),
      _SettingsSection(
        title: 'Danger zone',
        options: [
          _SettingsOption(
            title: 'Reset data',
            subtitle: 'Wipe local data and start fresh',
            icon: LucideIcons.trash2,
            isDestructive: true,
            onTap: () => _confirmReset(context, ref),
            keywords: const ['reset', 'wipe', 'clear', 'data', 'factory'],
          ),
        ],
      ),
    ];

    final options = <_SettingsOption>[
      for (final s in sections) ...s.options,
    ];

    final q = _query.toLowerCase();
    final filtered = q.isEmpty
        ? options
        : options.where((o) {
            final hay = '${o.title} ${o.subtitle} ${o.keywords.join(' ')}'.toLowerCase();
            return hay.contains(q);
          }).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        title: const Text('Settings', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: const [
          AiInboxBellAction(),
        ],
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
                    const Text('Search settings', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        border: Border.all(color: AppTheme.borderColor),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.search, size: 18, color: AppTheme.textSecondary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              style: const TextStyle(color: AppTheme.textPrimary),
                              decoration: const InputDecoration(
                                hintText: 'Search… (profile, focus, reset)',
                                hintStyle: TextStyle(color: AppTheme.textSecondary),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                          if (_query.isNotEmpty)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _searchController.clear(),
                              icon: const Icon(LucideIcons.x, size: 18, color: AppTheme.textSecondary),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              if (_query.isNotEmpty)
                CyberCard(
                  padding: const EdgeInsets.all(8),
                  child: filtered.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(16.0),
                          child: Text('No matching settings.', style: TextStyle(color: AppTheme.textSecondary)),
                        )
                      : Column(
                          children: [
                            for (int i = 0; i < filtered.length; i++) ...[
                              PremiumListTile(
                                icon: filtered[i].icon,
                                title: filtered[i].title,
                                subtitle: filtered[i].subtitle,
                                destructive: filtered[i].isDestructive,
                                onTap: filtered[i].onTap,
                              ),
                              if (i != filtered.length - 1)
                                const Divider(height: 1, color: AppTheme.borderColor),
                            ]
                          ],
                        ),
                )
              else
                ...[
                  for (final s in sections) ...[
                    _SettingsSectionCard(section: s),
                    const SizedBox(height: 12),
                  ],
                ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _confirmReset(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Reset all data?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: const Text(
            'This will wipe your local saved data (missions, skills, focus history). This cannot be undone.',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.black),
              child: const Text('Reset'),
            ),
          ],
        );
      },
    );

    if (ok == true) {
      unawaited(
        AuditLogService.instance.add(
          category: 'data',
          action: 'Reset all data',
          severity: AuditLogSeverity.warning,
          details: 'Confirmed from Settings',
        ),
      );
      await ref.read(userProvider.notifier).resetAllData();
      if (context.mounted) context.go('/');
    }
  }

  Future<void> _showBackupDialog(BuildContext context, WidgetRef ref) async {
    final json = ref.read(userProvider.notifier).exportUserStatsJson(pretty: true);

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Backup & restore', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Export your data as JSON and keep it somewhere safe.\n\nTo restore, use Import and paste the JSON. Import overwrites all local data.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                ),
                const SizedBox(height: 12),
                Container(
                  constraints: const BoxConstraints(maxHeight: 260),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      json,
                      style: const TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 11,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(_importFromFile(context, ref));
              },
              child: const Text('Import file', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                _showImportDialog(context, ref);
              },
              child: const Text('Import', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: json));
                unawaited(
                  AuditLogService.instance.add(
                    category: 'restore',
                    action: 'Export backup (copied to clipboard)',
                    details: 'User copied local JSON backup',
                  ),
                );
                if (context.mounted) {
                  AppToast.show(context, message: 'Backup JSON copied to clipboard.');
                }
              },
              child: const Text('Copy', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _importFromFile(BuildContext context, WidgetRef ref) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
        allowMultiple: false,
      );

      if (result == null || result.files.isEmpty) return;
      final file = result.files.single;
      final bytes = file.bytes;
      if (bytes == null) {
        if (context.mounted) {
          AppToast.show(context, message: 'Could not read file contents.');
        }
        return;
      }

      final jsonString = utf8.decode(bytes);

      if (!context.mounted) return;
      final confirm = await _confirmDestructiveImport(context, sourceLabel: file.name);
      if (confirm != true) return;

      unawaited(
        AuditLogService.instance.add(
          category: 'restore',
          action: 'Import backup (file)',
          severity: AuditLogSeverity.warning,
          details: file.name,
        ),
      );

      final localBefore = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
      unawaited(LocalBackupService.instance.saveRestorePoint(
        json: localBefore,
        reason: 'import_from_file',
      ));

      final ok = await ref.read(userProvider.notifier).importUserStatsJson(jsonString);
      if (!context.mounted) return;

      if (!ok) {
        AppToast.show(context, message: 'Import failed (invalid or incompatible backup).');
        return;
      }

      AppToast.show(
        context,
        message: 'Backup imported from file.',
        actionLabel: 'Undo',
        onAction: () {
          unawaited(ref.read(userProvider.notifier).importUserStatsJson(localBefore));
        },
        duration: const Duration(seconds: 8),
      );
    } catch (_) {
      if (context.mounted) {
        AppToast.show(context, message: 'Import failed.');
      }
    }
  }

  Future<bool?> _confirmDestructiveImport(BuildContext context, {required String sourceLabel}) {
    return showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Overwrite local data?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: Text(
            'This will overwrite all local data with the backup from:\n$sourceLabel\n\n'
            'Safety: we will create a local restore point before importing, and you can Undo right after.',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Overwrite'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _showImportDialog(BuildContext context, WidgetRef ref) async {
    final controller = TextEditingController();
    String? error;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: const Text('Import backup', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 620,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Paste your exported JSON below.\nThis will overwrite all local data (missions, skills, focus history).',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppTheme.background,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: error == null ? AppTheme.borderColor : Colors.redAccent),
                      ),
                      child: TextField(
                        controller: controller,
                        maxLines: 10,
                        style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontFamily: 'monospace'),
                        decoration: const InputDecoration(
                          border: InputBorder.none,
                          hintText: '{\n  "name": "...",\n  ...\n}',
                          hintStyle: TextStyle(color: AppTheme.textSecondary),
                        ),
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: 8),
                      Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                    ]
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    final text = controller.text.trim();
                    if (text.isEmpty) {
                      setState(() => error = 'Paste your JSON backup first.');
                      return;
                    }

                    if (!context.mounted) return;
                    final confirmed = await _confirmDestructiveImport(context, sourceLabel: 'pasted JSON');
                    if (confirmed != true) return;

                    unawaited(
                      AuditLogService.instance.add(
                        category: 'restore',
                        action: 'Import backup (pasted JSON)',
                        severity: AuditLogSeverity.warning,
                      ),
                    );

                    final localBefore = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
                    unawaited(LocalBackupService.instance.saveRestorePoint(
                      json: localBefore,
                      reason: 'import_from_paste',
                    ));

                    final ok = await ref.read(userProvider.notifier).importUserStatsJson(text);
                    if (!ok) {
                      setState(() => error = 'That doesn\'t look like a valid backup JSON for this app.');
                      return;
                    }

                    if (context.mounted) {
                      Navigator.of(context).pop();
                      AppToast.show(
                        context,
                        message: 'Backup imported.',
                        actionLabel: 'Undo',
                        onAction: () {
                          unawaited(ref.read(userProvider.notifier).importUserStatsJson(localBefore));
                        },
                        duration: const Duration(seconds: 8),
                      );
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  child: const Text('Import'),
                ),
              ],
            );
          },
        );
      },
    );

    controller.dispose();
  }

  void _showFocusDefaultsDialog(BuildContext context, WidgetRef ref, FocusSettings current) {
    final focusMins = TextEditingController(text: current.pomodoro.focusMinutes.toString());
    final breakMins = TextEditingController(text: current.pomodoro.breakMinutes.toString());
    final pausedReminderMins = TextEditingController(text: current.notifications.pausedMissionReminderMinutes.toString());
    final dueReminderHour = TextEditingController(text: current.notifications.dueDateReminderHour.toString());
    final eventReminderHour = TextEditingController(text: current.notifications.eventReminderHour.toString());
    final habitReminderHour = TextEditingController(text: current.notifications.habitReminderHour.toString());
    var mode = current.mode;
    var clockStyle = current.clockStyle;

    var notifEnabled = current.notifications.enabled;
    var pausedReminder = current.notifications.pausedMissionReminder;
    var dueReminder = current.notifications.dueDateReminder;
    var eventReminder = current.notifications.eventReminder;
    var habitReminder = current.notifications.habitReminder;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: Row(
                children: [
                  const Expanded(
                    child: Text('Focus defaults', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Default mode', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          PremiumChoiceChip(
                            label: 'Pomodoro',
                            selected: mode == 'pomodoro',
                            onSelected: (_) => setState(() => mode = 'pomodoro'),
                          ),
                          PremiumChoiceChip(
                            label: 'Stopwatch',
                            selected: mode == 'stopwatch',
                            onSelected: (_) => setState(() => mode = 'stopwatch'),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),
                      const Text('Clock style', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          PremiumChoiceChip(
                            label: 'Normal',
                            selected: clockStyle == 'normal',
                            onSelected: (_) => setState(() => clockStyle = 'normal'),
                          ),
                          PremiumChoiceChip(
                            label: 'Flip',
                            selected: clockStyle == 'flip',
                            onSelected: (_) => setState(() => clockStyle = 'flip'),
                          ),
                        ],
                      ),

                      const SizedBox(height: 14),
                      const Text('Pomodoro defaults', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _numField(label: 'Focus (minutes)', controller: focusMins),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: _numField(label: 'Break (minutes)', controller: breakMins),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text('Custom sessions earn 1 point/min.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),

                      const SizedBox(height: 14),
                      const Text('Notifications', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        value: notifEnabled,
                        onChanged: (v) => setState(() => notifEnabled = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Enable notifications', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Requires permission (Android).', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                      ),

                      const SizedBox(height: 4),
                      SwitchListTile(
                        value: pausedReminder,
                        onChanged: notifEnabled ? (v) => setState(() => pausedReminder = v) : null,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Paused mission reminder', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      if (notifEnabled && pausedReminder)
                        Row(
                          children: [
                            Expanded(child: _numField(label: 'After (minutes)', controller: pausedReminderMins)),
                          ],
                        ),

                      const SizedBox(height: 6),
                      SwitchListTile(
                        value: dueReminder,
                        onChanged: notifEnabled ? (v) => setState(() => dueReminder = v) : null,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Mission due-date reminders', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                      if (notifEnabled && dueReminder)
                        Row(
                          children: [
                            Expanded(child: _numField(label: 'Due reminder hour (0-23)', controller: dueReminderHour)),
                          ],
                        ),

                      const SizedBox(height: 6),
                      SwitchListTile(
                        value: eventReminder,
                        onChanged: notifEnabled ? (v) => setState(() => eventReminder = v) : null,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Calendar event reminders', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Only for events where “Remind me” is enabled.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                      ),
                      if (notifEnabled && eventReminder)
                        Row(
                          children: [
                            Expanded(child: _numField(label: 'Event reminder hour (0-23)', controller: eventReminderHour)),
                          ],
                        ),

                      const SizedBox(height: 6),
                      SwitchListTile(
                        value: habitReminder,
                        onChanged: notifEnabled ? (v) => setState(() => habitReminder = v) : null,
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Habit reminders', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: const Text('Only for habits where “Remind me” is enabled.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                      ),
                      if (notifEnabled && habitReminder)
                        Row(
                          children: [
                            Expanded(child: _numField(label: 'Habit reminder hour (0-23)', controller: habitReminderHour)),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: () {
                    final f = (int.tryParse(focusMins.text) ?? current.pomodoro.focusMinutes).clamp(1, 999);
                    final b = (int.tryParse(breakMins.text) ?? current.pomodoro.breakMinutes).clamp(1, 999);

                    final pausedM = (int.tryParse(pausedReminderMins.text) ?? current.notifications.pausedMissionReminderMinutes).clamp(1, 24 * 60);
                    final dueH = (int.tryParse(dueReminderHour.text) ?? current.notifications.dueDateReminderHour).clamp(0, 23);
                    final eventH = (int.tryParse(eventReminderHour.text) ?? current.notifications.eventReminderHour).clamp(0, 23);
                    final habitH = (int.tryParse(habitReminderHour.text) ?? current.notifications.habitReminderHour).clamp(0, 23);

                    ref.read(userProvider.notifier).updateFocusSettings(
                          current.copyWith(
                            mode: mode,
                            clockStyle: clockStyle,
                            pomodoro: current.pomodoro.copyWith(focusMinutes: f, breakMinutes: b),
                            notifications: current.notifications.copyWith(
                              enabled: notifEnabled,
                              pausedMissionReminder: pausedReminder,
                              pausedMissionReminderMinutes: pausedM,
                              dueDateReminder: dueReminder,
                              dueDateReminderHour: dueH,
                              eventReminder: eventReminder,
                              eventReminderHour: eventH,
                              habitReminder: habitReminder,
                              habitReminderHour: habitH,
                            ),
                          ),
                        );
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      focusMins.dispose();
      breakMins.dispose();
      pausedReminderMins.dispose();
      dueReminderHour.dispose();
      eventReminderHour.dispose();
      habitReminderHour.dispose();
    });
  }

  void _showAiDirectorDialog(BuildContext context, WidgetRef ref, FocusSettings current) {
    final baseCap = TextEditingController(text: current.aiDirector.fatigueCapBase.toString());
    final perLevel = TextEditingController(text: current.aiDirector.fatigueCapPerLevel.toString());
    final maxCap = TextEditingController(text: current.aiDirector.fatigueCapMax.toString());

    var allowRunning = current.aiDirector.allowBreakOffersDuringRunning;
    var breakAgg = current.aiDirector.breakAggressiveness;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: Row(
                children: [
                  const Expanded(
                    child: Text('AI director', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Fatigue cap progression', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: _numField(label: 'Base cap (level 1)', controller: baseCap)),
                          const SizedBox(width: 12),
                          Expanded(child: _numField(label: '+ per level', controller: perLevel)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(child: _numField(label: 'Max cap', controller: maxCap)),
                        ],
                      ),
                      const SizedBox(height: 14),
                      const Text('Break pacing', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      const SizedBox(height: 6),
                      SwitchListTile(
                        value: allowRunning,
                        onChanged: (v) => setState(() => allowRunning = v),
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Suggest breaks while running',
                          style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'If enabled, the app may offer breaks mid-session when they are due (or you are very fatigued).',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Break aggressiveness: ${breakAgg.toStringAsFixed(2)}x',
                        style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                      ),
                      Slider(
                        value: breakAgg.clamp(0.5, 2.0),
                        min: 0.5,
                        max: 2.0,
                        divisions: 15,
                        activeColor: AppTheme.primary,
                        inactiveColor: AppTheme.borderColor,
                        onChanged: (v) => setState(() => breakAgg = v),
                      ),
                      const Text(
                        'Higher = earlier/more persistent break offers when fatigued. Lower = more hands-off.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      baseCap.text = '100';
                      perLevel.text = '2';
                      maxCap.text = '200';
                      allowRunning = true;
                      breakAgg = 1.0;
                    });
                  },
                  child: const Text('Reset', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: () {
                    final parsedBase = (int.tryParse(baseCap.text) ?? current.aiDirector.fatigueCapBase).clamp(10, 2000);
                    final parsedPer = (int.tryParse(perLevel.text) ?? current.aiDirector.fatigueCapPerLevel).clamp(0, 200);
                    final parsedMax = (int.tryParse(maxCap.text) ?? current.aiDirector.fatigueCapMax).clamp(parsedBase, 5000);
                    final parsedAgg = breakAgg.clamp(0.5, 2.0);

                    final nextDirector = current.aiDirector.copyWith(
                      fatigueCapBase: parsedBase,
                      fatigueCapPerLevel: parsedPer,
                      fatigueCapMax: parsedMax,
                      allowBreakOffersDuringRunning: allowRunning,
                      breakAggressiveness: parsedAgg,
                    );

                    ref.read(userProvider.notifier).updateFocusSettings(
                          current.copyWith(aiDirector: nextDirector),
                        );
                    Navigator.of(context).pop();
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    ).then((_) {
      baseCap.dispose();
      perLevel.dispose();
      maxCap.dispose();
    });
  }

  Future<void> _showSensitiveScreenLockDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    var lockInbox = prefs.getBool(SensitiveScreenLockPrefs.keyLockAiInbox) ?? false;
    var lockCloud = prefs.getBool(SensitiveScreenLockPrefs.keyLockCloudRestore) ?? false;
    var lockFinance = prefs.getBool(SensitiveScreenLockPrefs.keyLockFinance) ?? false;

    if (!context.mounted) return;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: Row(
                children: [
                  const Expanded(
                    child: Text('Sensitive screen lock', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary),
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ),
              content: SizedBox(
                width: 520,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Require device authentication (biometrics / device credential) before opening certain screens or performing risky actions.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      value: lockInbox,
                      onChanged: (v) => setState(() => lockInbox = v),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Lock AI Inbox',
                        style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Prompt for device unlock before showing inbox messages.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    ),
                    SwitchListTile(
                      value: lockCloud,
                      onChanged: (v) => setState(() => lockCloud = v),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Lock cloud restore',
                        style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Prompt for device unlock before “Download now” overwrites local data.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    ),
                    SwitchListTile(
                      value: lockFinance,
                      onChanged: (v) => setState(() => lockFinance = v),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Lock Finance',
                        style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Prompt for device unlock before showing your assets, budgets, and transactions.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Note: On platforms without device-auth support, locked actions will be blocked.\n\n'
                      'Diary locking is managed separately in Diary privacy.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.25),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () {
                    setState(() {
                      lockInbox = false;
                      lockCloud = false;
                      lockFinance = false;
                    });
                  },
                  child: const Text('Reset', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: () async {
                    await prefs.setBool(SensitiveScreenLockPrefs.keyLockAiInbox, lockInbox);
                    await prefs.setBool(SensitiveScreenLockPrefs.keyLockCloudRestore, lockCloud);
                    await prefs.setBool(SensitiveScreenLockPrefs.keyLockFinance, lockFinance);
                    if (context.mounted) {
                      Navigator.of(context).pop();
                      AppToast.show(context, message: 'Security settings saved.');
                    }
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _numField({
    required String label,
    required TextEditingController controller,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        const SizedBox(height: 6),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: AppTheme.background,
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Center(
            child: TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: const InputDecoration(border: InputBorder.none, isDense: true),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsOption {
  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool isDestructive;
  final List<String> keywords;

  const _SettingsOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    required this.keywords,
    this.isDestructive = false,
  });
}

class _SettingsSection {
  final String title;
  final List<_SettingsOption> options;

  const _SettingsSection({
    required this.title,
    required this.options,
  });
}

class _SettingsSectionCard extends StatelessWidget {
  final _SettingsSection section;

  const _SettingsSectionCard({required this.section});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;

    return CyberCard(
      padding: AppTheme.cardPaddingDense,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              section.title,
              style: TextStyle(
                color: AppTheme.textSecondary.withValues(alpha: 0.9),
                fontWeight: FontWeight.w800,
                fontSize: 11,
                letterSpacing: 0.4,
                fontFeatures: t.labelSmall?.fontFeatures,
              ),
            ),
          ),
          for (int i = 0; i < section.options.length; i++) ...[
            PremiumListTile(
              icon: section.options[i].icon,
              title: section.options[i].title,
              subtitle: section.options[i].subtitle,
              destructive: section.options[i].isDestructive,
              onTap: section.options[i].onTap,
            ),
            if (i != section.options.length - 1)
              const Divider(height: 1, color: AppTheme.borderColor),
          ],
        ],
      ),
    );
  }
}
