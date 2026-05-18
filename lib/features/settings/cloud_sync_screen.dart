import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/drive_sync_service.dart';
import '../../shared/services/local_backup_service.dart';
import '../../shared/services/backup_crypto_service.dart';
import '../../shared/services/audit_log_service.dart';
import '../../shared/services/device_auth_service.dart';
import '../../shared/services/sensitive_screen_lock_prefs.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/app_toast.dart';

class CloudSyncScreen extends ConsumerStatefulWidget {
  const CloudSyncScreen({super.key});

  @override
  ConsumerState<CloudSyncScreen> createState() => _CloudSyncScreenState();
}

class _CloudSyncScreenState extends ConsumerState<CloudSyncScreen> {
  bool _loading = true;
  bool _signedIn = false;
  bool _drivePrimary = false;
  bool _autoResolveConflicts = true;
  bool _autoUpload = false;
  bool _autoDownloadOnOpen = false;
  bool _encryptBackups = false;
  bool _passphraseSet = false;
  bool _conflictPending = false;
  int? _conflictDetectedAtMs;
  String? _conflictRemoteModifiedIso;
  int? _lastAutoDownloadAtMs;
  DriveSyncStatus? _status;
  DriveBackupPeekResult? _latestBackupPeek;

  void _log({
    required String category,
    required String action,
    AuditLogSeverity severity = AuditLogSeverity.info,
    String? details,
  }) {
    unawaited(
      AuditLogService.instance.add(
        category: category,
        action: action,
        severity: severity,
        details: details,
      ),
    );
  }

  bool get _desktopConfigMissing => DriveSyncService.instance.isDesktopConfigMissing;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _runDriveHealthChecks() async {
    setState(() => _loading = true);
    DriveHealthReport report;
    try {
      report = await DriveSyncService.instance.runHealthChecks();
    } catch (e) {
      // Should never throw, but just in case.
      if (!mounted) return;
      setState(() => _loading = false);
      AppToast.show(context, message: 'Health checks failed: $e');
      return;
    }

    if (!mounted) return;
    setState(() => _loading = false);

    IconData iconFor(DriveHealthSeverity s) {
      switch (s) {
        case DriveHealthSeverity.ok:
          return LucideIcons.checkCircle2;
        case DriveHealthSeverity.warning:
          return LucideIcons.alertTriangle;
        case DriveHealthSeverity.error:
          return LucideIcons.xCircle;
      }
    }

    Color colorFor(DriveHealthSeverity s) {
      switch (s) {
        case DriveHealthSeverity.ok:
          return Colors.greenAccent;
        case DriveHealthSeverity.warning:
          return Colors.orangeAccent;
        case DriveHealthSeverity.error:
          return Colors.redAccent;
      }
    }

    final headline = report.hasError
        ? 'Some issues need attention'
        : report.hasWarning
            ? 'Mostly OK (with warnings)'
            : 'All good';

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text('Drive health checks — $headline'),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'If you see errors, try Sign out → Sign in, or verify your Desktop OAuth config (Windows/Linux).\n',
                    style: TextStyle(fontSize: 12, height: 1.25),
                  ),
                  ...report.checks.map(
                    (c) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(iconFor(c.severity), size: 18, color: colorFor(c.severity)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.title,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: c.severity == DriveHealthSeverity.error
                                        ? Colors.redAccent
                                        : c.severity == DriveHealthSeverity.warning
                                            ? Colors.orangeAccent
                                            : AppTheme.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  c.details,
                                  style: const TextStyle(fontSize: 12, height: 1.25, color: AppTheme.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );

    unawaited(_refresh());
  }

  Future<bool> _ensureCloudRestoreUnlocked() async {
    try {
      final locked = await SensitiveScreenLockPrefs.lockCloudRestoreEnabled();
      if (!locked) return true;

      final auth = DeviceAuthService();
      final supported = await auth.isSupported();
      if (!supported) return false;
      return await auth.authenticate(reason: 'Unlock to restore from cloud');
    } catch (_) {
      // Best-effort: if prefs/plugin fail, do not block restore.
      return true;
    }
  }

  Future<void> _refresh() async {
    if (mounted) setState(() => _loading = true);
    try {
      final prefs = await SharedPreferences.getInstance();

      // Best-effort silent sign-in so returning users feel "synced".
      await DriveSyncService.instance.signInSilently();

      final signedIn = await DriveSyncService.instance.isSignedIn();
      final status = await DriveSyncService.instance.getStatus();

      DriveBackupPeekResult? latestPeek;
      if (signedIn) {
        // Best-effort: don't block the whole screen if this fails.
        latestPeek = await DriveSyncService.instance.peekLatestBackupMetadata();
      }

      final encryptEnabled = prefs.getBool(BackupCryptoService.prefEncryptEnabled) ?? false;
      final passphraseSet = !kIsWeb && await BackupCryptoService.instance.hasPassphrase();

      final conflictPending = prefs.getBool(DriveSyncService.prefConflictPending) ?? false;
      final conflictDetectedAtMs = prefs.getInt(DriveSyncService.prefConflictDetectedAtMs);
      final conflictRemoteIso = prefs.getString(DriveSyncService.prefConflictRemoteModified);

      final hasDrivePrimaryPref = prefs.containsKey(DriveSyncService.prefDrivePrimaryStorage);
      // Default behavior: once a user is signed in, Drive should behave like the
      // main storage unless the user explicitly turned it off.
      if (signedIn && !hasDrivePrimaryPref) {
        await prefs.setBool(DriveSyncService.prefDrivePrimaryStorage, true);
        await prefs.setBool(DriveSyncService.prefDrivePrimaryAutoResolveConflicts, true);
        await prefs.setBool(DriveSyncService.prefAutoUpload, true);
        await prefs.setBool(DriveSyncService.prefAutoDownloadOnOpen, true);
      }

      if (!mounted) return;
      setState(() {
        _drivePrimary = prefs.getBool(DriveSyncService.prefDrivePrimaryStorage) ?? signedIn;
        _autoResolveConflicts = prefs.getBool(DriveSyncService.prefDrivePrimaryAutoResolveConflicts) ?? true;
        _autoUpload = prefs.getBool(DriveSyncService.prefAutoUpload) ?? false;
        _autoDownloadOnOpen = prefs.getBool(DriveSyncService.prefAutoDownloadOnOpen) ?? false;
        _encryptBackups = encryptEnabled;
        _passphraseSet = passphraseSet;
        _conflictPending = conflictPending;
        _conflictDetectedAtMs = conflictDetectedAtMs;
        _conflictRemoteModifiedIso = conflictRemoteIso;
        _lastAutoDownloadAtMs = prefs.getInt(DriveSyncService.prefLastAutoDownloadAtMs);
        _signedIn = signedIn;
        _status = status;
        _latestBackupPeek = latestPeek;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<String?> _promptPassphrase(
    BuildContext context, {
    required String title,
    required String hint,
  }) async {
    final controller = TextEditingController();
    final confirmController = TextEditingController();
    bool obscure = true;
    String? error;
    bool testing = false;

    Future<void> runTest(StateSetter setLocal) async {
      final p = controller.text.trim();
      if (p.length < 6) {
        setLocal(() => error = 'Use at least 6 characters.');
        return;
      }
      if (confirmController.text.trim().isNotEmpty && confirmController.text.trim() != p) {
        setLocal(() => error = 'Passphrases do not match.');
        return;
      }

      setLocal(() {
        testing = true;
        error = null;
      });
      final ok = await BackupCryptoService.instance.testPassphraseRoundtrip(p);
      setLocal(() {
        testing = false;
        error = ok ? null : 'Test failed. Try a different passphrase.';
      });
    }

    return showDialog<String>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setLocal) {
            return AlertDialog(
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(hint, style: const TextStyle(fontSize: 12, height: 1.2)),
                  const SizedBox(height: 10),
                  TextField(
                    controller: controller,
                    obscureText: obscure,
                    decoration: const InputDecoration(
                      labelText: 'Passphrase',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmController,
                    obscureText: obscure,
                    decoration: const InputDecoration(
                      labelText: 'Confirm passphrase',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Checkbox(
                        value: !obscure,
                        onChanged: (v) => setLocal(() => obscure = !(v ?? false)),
                      ),
                      const Text('Show', style: TextStyle(fontSize: 12)),
                    ],
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 6),
                    Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(null),
                  child: const Text('Cancel'),
                ),
                OutlinedButton(
                  onPressed: testing ? null : () => runTest(setLocal),
                  child: testing
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Test'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final p = controller.text.trim();
                    final c = confirmController.text.trim();
                    if (p.length < 6) {
                      setLocal(() => error = 'Use at least 6 characters.');
                      return;
                    }
                    if (p != c) {
                      setLocal(() => error = 'Passphrases do not match.');
                      return;
                    }
                    Navigator.of(ctx).pop(p);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  String _fmtMs(int? ms) {
    if (ms == null) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _fmtRfc3339(String? iso) {
    if (iso == null) return '—';
    try {
      final dt = DateTime.parse(iso).toLocal();
      return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
          '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return iso;
    }
  }

  String _fmtLastError(DriveSyncStatus? status) {
    final msg = status?.lastError;
    if (msg == null || msg.trim().isEmpty) return '—';

    final at = status?.lastErrorAtMs;
    if (at == null) return msg;
    final t = _fmtMs(at);
    return '[$t] $msg';
  }

  String _signInFailedMessage() {
    // Only show desktop OAuth instructions when we're actually on a desktop OAuth platform
    // and the required client config is missing.
    if (_desktopConfigMissing) {
      return 'Sign-in cancelled/failed. On Windows/Linux, you must provide Desktop OAuth client ID/secret via --dart-define.';
    }

    // Otherwise keep it generic; Android/iOS use the `google_sign_in` plugin.
    // (If Google Sign-In is not configured for the app, the plugin may fail here.)
    if (kIsWeb) {
      return 'Sign-in cancelled/failed. Please try again.';
    }

    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
      case TargetPlatform.iOS:
        return 'Sign-in cancelled/failed. If this keeps happening, make sure Google Sign-In is configured for this app.';
      case TargetPlatform.windows:
      case TargetPlatform.linux:
        // If we got here, desktop config exists; so just show generic failure.
        return 'Sign-in cancelled/failed. Please try again.';
      case TargetPlatform.macOS:
      case TargetPlatform.fuchsia:
        return 'Sign-in cancelled/failed. Please try again.';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/settings'),
        ),
        title: const Text('Cloud storage', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          const AiInboxBellAction(),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : _refresh,
            icon: const Icon(LucideIcons.refreshCw, size: 18),
          ),
          const SizedBox(width: 8),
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
                  const Text('Google Drive (App data)', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text(
                    'This uses a hidden AppData folder in your Google Drive. We store a single “latest” JSON (your data) plus an optional daily snapshot.',
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                  ),
                  if (_desktopConfigMissing) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Windows/Linux Google Drive sign-in needs a Google OAuth “Desktop app” client.\n'
                      'Run with:\n'
                      '  --dart-define=GOOGLE_OAUTH_DESKTOP_CLIENT_ID=...\n'
                      '  --dart-define=GOOGLE_OAUTH_DESKTOP_CLIENT_SECRET=...\n',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      _StatusPill(
                        label: _signedIn ? 'Signed in' : 'Signed out',
                        color: _signedIn ? Colors.greenAccent : Colors.orangeAccent,
                      ),
                      if (_conflictPending) ...[
                        const SizedBox(width: 10),
                        const _StatusPill(
                          label: 'Conflict',
                          color: Colors.redAccent,
                        ),
                      ],
                      const Spacer(),
                      if (_loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _kv('Last upload', _fmtMs(_status?.lastUploadAtMs)),
                  _kv('Last download', _fmtMs(_status?.lastDownloadAtMs)),
                  _kv('Last auto-download', _fmtMs(_lastAutoDownloadAtMs)),
                  _kv('Last local persist', _fmtMs(_status?.lastLocalPersistAtMs)),
                  _kv('Last local change (sync)', _fmtMs(_status?.lastLocalSaveAtMs)),
                  _kv('Remote modified', _status?.lastRemoteModifiedTimeRfc3339 ?? '—'),
                  if (_latestBackupPeek?.metadata != null) ...[
                    const SizedBox(height: 6),
                    const Text('Latest backup metadata', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    _kv('Exported at', _fmtMs(_latestBackupPeek!.metadata!.exportedAtMs)),
                    _kv('App version', _latestBackupPeek!.metadata!.appVersionFull ?? '—'),
                    _kv('Schema version', _latestBackupPeek!.metadata!.schemaVersion.toString()),
                    _kv('Device label', _latestBackupPeek!.metadata!.deviceLabel ?? '—'),
                  ],
                  _kv('Encryption', _encryptBackups ? (_passphraseSet ? 'Enabled (passphrase set)' : 'Enabled (passphrase missing)') : 'Off'),
                  _kv('Last error', _fmtLastError(_status)),
                  if (_conflictPending) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: Colors.redAccent.withValues(alpha: 0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text('Sync conflict detected', style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                            'Both this device and Google Drive changed since the last upload. Auto-sync paused to avoid data loss.',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12, height: 1.25),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Detected: ${_fmtMs(_conflictDetectedAtMs)}\nRemote modified: ${_fmtRfc3339(_conflictRemoteModifiedIso)}',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12, height: 1.25),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Use “Download now” below to resolve (it will let you choose Upload local vs Overwrite local).',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12, height: 1.25),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Drive is primary storage',
                      style: TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'When enabled, Google Drive becomes the source of truth. The app will try to keep devices in sync by pulling remote changes and pushing local changes automatically.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    value: _drivePrimary,
                    onChanged: (val) async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool(DriveSyncService.prefDrivePrimaryStorage, val);
                      setState(() => _drivePrimary = val);

                      _log(
                        category: 'sync',
                        action: "Drive primary storage: ${val ? 'enabled' : 'disabled'}",
                      );

                      // If Drive is primary, we strongly recommend enabling auto upload and
                      // auto download on open so behavior matches expectations.
                      if (val) {
                        await prefs.setBool(DriveSyncService.prefDrivePrimaryAutoResolveConflicts, true);
                        await prefs.setBool(DriveSyncService.prefAutoUpload, true);
                        await prefs.setBool(DriveSyncService.prefAutoDownloadOnOpen, true);
                        setState(() {
                          _autoResolveConflicts = true;
                          _autoUpload = true;
                          _autoDownloadOnOpen = true;
                        });
                      }

                      // Kick a sync immediately.
                      unawaited(ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer());
                    },
                  ),
                  if (_drivePrimary) ...[
                    const Divider(color: AppTheme.borderColor, height: 18),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Auto-resolve conflicts (Drive primary)',
                        style: TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                      ),
                      subtitle: const Text(
                        'Recommended if Drive is your main storage. When two devices change data at the same time, the app will automatically pick the newest version (last-write-wins) instead of pausing sync.\n\n'
                        'Warning: this can overwrite changes from another device.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                      ),
                      value: _autoResolveConflicts,
                      onChanged: (val) async {
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setBool(DriveSyncService.prefDrivePrimaryAutoResolveConflicts, val);
                        if (!mounted) return;
                        setState(() => _autoResolveConflicts = val);

                        _log(
                          category: 'sync',
                          action: "Auto-resolve conflicts: ${val ? 'enabled' : 'disabled'}",
                        );
                      },
                    ),
                  ],
                  const Divider(color: AppTheme.borderColor, height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-upload changes', style: TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600)),
                    subtitle: const Text(
                      'Best-effort: uploads after local saves (debounced). Requires you to be signed in.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                    ),
                    value: _autoUpload,
                    onChanged: (val) async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool(DriveSyncService.prefAutoUpload, val);
                      setState(() => _autoUpload = val);

                      _log(
                        category: 'sync',
                        action: "Auto-upload: ${val ? 'enabled' : 'disabled'}",
                      );
                    },
                  ),
                  const Divider(color: AppTheme.borderColor, height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-download on app open (overwrite)',
                      style: TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'When enabled, the app will download the latest cloud data on startup and overwrite local data. '
                      'A local restore point is saved first.\n\n'
                      'Tip: With "Drive is primary storage", this should be enabled.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    value: _autoDownloadOnOpen,
                    onChanged: (val) async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool(DriveSyncService.prefAutoDownloadOnOpen, val);
                      setState(() => _autoDownloadOnOpen = val);

                      _log(
                        category: 'sync',
                        action: "Auto-download on app open: ${val ? 'enabled' : 'disabled'}",
                        severity: AuditLogSeverity.warning,
                      );
                    },
                  ),
                  const Divider(color: AppTheme.borderColor, height: 18),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Encrypt cloud + local restore points',
                      style: TextStyle(color: AppTheme.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      kIsWeb
                          ? 'Encryption is currently disabled on web.'
                          : 'Encrypts Drive uploads and local restore points using a passphrase.\n'
                              'Use the SAME passphrase on all devices or they will not be able to decrypt.',
                      style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
                    ),
                    value: _encryptBackups,
                    onChanged: kIsWeb
                        ? null
                        : (val) async {
                            if (val) {
                              final p = await _promptPassphrase(
                                context,
                                title: 'Set encryption passphrase',
                                hint: 'Minimum 6 characters.\n\nIf you forget it, existing encrypted backups cannot be recovered.',
                              );
                              if (p == null) {
                                // Cancelled.
                                return;
                              }

                              await BackupCryptoService.instance.setPassphrase(p);
                              await BackupCryptoService.instance.setEncryptionEnabled(true);
                              if (!mounted) return;
                              setState(() {
                                _encryptBackups = true;
                                _passphraseSet = true;
                              });

                              _log(
                                category: 'data',
                                action: 'Encryption enabled',
                                severity: AuditLogSeverity.warning,
                              );
                            } else {
                              final prefs = await SharedPreferences.getInstance();
                              await prefs.setBool(BackupCryptoService.prefEncryptEnabled, false);
                              if (!mounted) return;
                              setState(() => _encryptBackups = false);

                              _log(
                                category: 'data',
                                action: 'Encryption disabled',
                                severity: AuditLogSeverity.warning,
                              );
                            }
                          },
                  ),
                  if (!kIsWeb && _encryptBackups) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _loading
                              ? null
                              : () async {
                                  final p = await _promptPassphrase(
                                    context,
                                    title: 'Change passphrase',
                                    hint: 'Changing the passphrase will not re-encrypt existing Drive data automatically.\n'
                                        'After changing, press “Upload now” to re-upload with the new passphrase.',
                                  );
                                  if (p == null) return;
                                  await BackupCryptoService.instance.setPassphrase(p);
                                  if (!mounted) return;
                                  setState(() => _passphraseSet = true);

                                  _log(
                                    category: 'data',
                                    action: 'Passphrase changed',
                                    severity: AuditLogSeverity.warning,
                                  );
                                },
                          icon: const Icon(LucideIcons.keyRound, size: 16),
                          label: const Text('Change passphrase'),
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textPrimary, side: const BorderSide(color: AppTheme.borderColor)),
                        ),
                        OutlinedButton.icon(
                          onPressed: _loading
                              ? null
                              : () async {
                                  await BackupCryptoService.instance.clearPassphrase();
                                  if (!mounted) return;
                                  setState(() => _passphraseSet = false);

                                  _log(
                                    category: 'data',
                                    action: 'Passphrase cleared (this device)',
                                    severity: AuditLogSeverity.warning,
                                  );
                                },
                          icon: const Icon(LucideIcons.trash2, size: 16),
                          label: const Text('Clear passphrase (this device)'),
                          style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textSecondary, side: const BorderSide(color: AppTheme.borderColor)),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                ElevatedButton.icon(
                  onPressed: _loading
                      ? null
                      : () async {
                          setState(() => _loading = true);
                          final ok = await DriveSyncService.instance.signIn();
                          if (!context.mounted) return;
                          if (!ok) {
                            _log(
                              category: 'sync',
                              action: 'Drive sign-in failed',
                              severity: AuditLogSeverity.error,
                              details: _signInFailedMessage(),
                            );
                            AppToast.show(
                              context,
                              message: _signInFailedMessage(),
                              duration: const Duration(seconds: 8),
                            );
                          } else {
                            _log(category: 'sync', action: 'Drive sign-in succeeded');
                          }
                          unawaited(_refresh());
                        },
                  icon: const Icon(LucideIcons.logIn, size: 16),
                  label: const Text('Sign in'),
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                ),
                OutlinedButton.icon(
                  onPressed: (!_signedIn || _loading)
                      ? null
                      : () async {
                          setState(() => _loading = true);
                          await DriveSyncService.instance.signOut();
                          _log(category: 'sync', action: 'Drive sign-out');
                          await _refresh();
                        },
                  icon: const Icon(LucideIcons.logOut, size: 16),
                  label: const Text('Sign out'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textPrimary, side: const BorderSide(color: AppTheme.borderColor)),
                ),
                OutlinedButton.icon(
                  onPressed: (!_signedIn || _loading)
                      ? null
                      : () async {
                          setState(() => _loading = true);
                          await ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer();
                          _log(category: 'sync', action: 'Sync now requested');
                          if (!context.mounted) return;
                          AppToast.show(context, message: 'Sync requested.');
                          unawaited(_refresh());
                        },
                  icon: const Icon(LucideIcons.refreshCw, size: 16),
                  label: const Text('Sync now'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textPrimary, side: const BorderSide(color: AppTheme.borderColor)),
                ),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _runDriveHealthChecks,
                  icon: const Icon(LucideIcons.heartPulse, size: 16),
                  label: const Text('Health checks'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.borderColor),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: (!_signedIn || _loading)
                      ? null
                      : () async {
                          setState(() => _loading = true);
                          final json = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
                          final ok = await DriveSyncService.instance.uploadLatest(json, allowDailySnapshot: true);
                          if (!context.mounted) return;
                          _log(
                            category: 'sync',
                            action: ok ? 'Upload now succeeded' : 'Upload now failed',
                            severity: ok ? AuditLogSeverity.info : AuditLogSeverity.error,
                          );
                          AppToast.show(
                            context,
                            message: ok
                                ? 'Uploaded to Google Drive.'
                                : 'Upload failed. Check “Last error” for details.',
                            duration: const Duration(seconds: 8),
                          );
                          unawaited(_refresh());
                        },
                  icon: const Icon(LucideIcons.uploadCloud, size: 16),
                  label: const Text('Upload now'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textPrimary, side: const BorderSide(color: AppTheme.borderColor)),
                ),
                OutlinedButton.icon(
                  onPressed: (!_signedIn || _loading)
                      ? null
                      : () async {
                          setState(() => _loading = true);

                          final unlocked = await _ensureCloudRestoreUnlocked();
                          if (!context.mounted) return;
                          if (!unlocked) {
                            _log(
                              category: 'restore',
                              action: 'Cloud restore blocked (device auth)',
                              severity: AuditLogSeverity.warning,
                            );
                            AppToast.show(
                              context,
                              message: 'Cloud restore locked. Device authentication is required.',
                              duration: const Duration(seconds: 6),
                            );
                            setState(() => _loading = false);
                            return;
                          }

                          final dl = await DriveSyncService.instance.downloadLatest();
                          if (dl == null) {
                            if (!context.mounted) return;
                            _log(category: 'restore', action: 'Download now: no remote backup found');
                            AppToast.show(context, message: 'No remote backup found.');
                            unawaited(_refresh());
                            return;
                          }

                          if (!context.mounted) return;

                          // Capture current local state before any overwrite.
                          final localBefore = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);

                          // Conflict detection: if local has changes since last upload and remote is newer than last upload.
                          final statusNow = await DriveSyncService.instance.getStatus();
                          if (!context.mounted) return;
                          final lastUploadAt = statusNow.lastUploadAtMs ?? 0;
                          final lastLocalSaveAt = statusNow.lastLocalSaveAtMs ?? 0;

                          int remoteModifiedMs = 0;
                          final remoteIso = dl.remoteModifiedTimeRfc3339;
                          if (remoteIso != null) {
                            try {
                              remoteModifiedMs = DateTime.parse(remoteIso).toUtc().millisecondsSinceEpoch;
                            } catch (_) {
                              remoteModifiedMs = 0;
                            }
                          }

                          final localHasUnuploadedChanges = lastLocalSaveAt > lastUploadAt;
                          final remoteNewerThanLastUpload = remoteModifiedMs > lastUploadAt;

                          if (localHasUnuploadedChanges && remoteNewerThanLastUpload) {
                            if (!context.mounted) return;
                            final action = await _resolveConflict(
                              context,
                              remoteModifiedRfc3339: dl.remoteModifiedTimeRfc3339,
                              lastUploadAtMs: statusNow.lastUploadAtMs,
                              lastLocalSaveAtMs: statusNow.lastLocalSaveAtMs,
                            );
                            if (!context.mounted) return;

                            if (action == _ConflictAction.cancel) {
                              _log(category: 'sync', action: 'Conflict resolution cancelled');
                              AppToast.show(context, message: 'Sync cancelled.');
                              unawaited(_refresh());
                              return;
                            }

                            if (action == _ConflictAction.uploadLocal) {
                              _log(
                                category: 'sync',
                                action: 'Conflict resolved: upload local',
                                severity: AuditLogSeverity.warning,
                                details: 'Remote modified: ${dl.remoteModifiedTimeRfc3339 ?? '—'}',
                              );
                              final json = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
                              final ok = await DriveSyncService.instance.uploadLatest(json, allowDailySnapshot: true);
                              if (!context.mounted) return;
                              AppToast.show(
                                context,
                                message: ok ? 'Uploaded local version to Google Drive.' : 'Upload failed.',
                              );
                              unawaited(_refresh());
                              return;
                            }
                            _log(
                              category: 'sync',
                              action: 'Conflict resolved: overwrite local',
                              severity: AuditLogSeverity.warning,
                              details: 'Remote modified: ${dl.remoteModifiedTimeRfc3339 ?? '—'}',
                            );
                            // else: proceed to overwrite with remote.
                          }

                          if (!context.mounted) return;
                          final confirmed = await _confirmOverwriteFromDrive(
                            context,
                            remoteModifiedRfc3339: dl.remoteModifiedTimeRfc3339,
                          );
                          if (!context.mounted) return;
                          if (!confirmed) {
                            _log(category: 'restore', action: 'Download overwrite cancelled');
                            AppToast.show(context, message: 'Import cancelled.');
                            unawaited(_refresh());
                            return;
                          }

                          _log(
                            category: 'restore',
                            action: 'Download overwrite local',
                            severity: AuditLogSeverity.warning,
                            details: 'Remote modified: ${dl.remoteModifiedTimeRfc3339 ?? '—'}',
                          );

                          // Best-effort safety net: save local restore point.
                          await LocalBackupService.instance.saveRestorePoint(
                            json: localBefore,
                            reason: 'drive_download_overwrite',
                          );

                          final ok = await ref.read(userProvider.notifier).importUserStatsJson(dl.json);
                          if (!context.mounted) return;

                          if (!ok) {
                            _log(
                              category: 'restore',
                              action: 'Download import failed',
                              severity: AuditLogSeverity.error,
                            );
                            AppToast.show(context, message: 'Import failed (invalid or incompatible backup).');
                            unawaited(_refresh());
                            return;
                          }

                          // Import succeeded; clear any pending conflict flags.
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.remove(DriveSyncService.prefConflictPending);
                          await prefs.remove(DriveSyncService.prefConflictRemoteModified);
                          await prefs.remove(DriveSyncService.prefConflictDetectedAtMs);

                          if (!context.mounted) return;
                          AppToast.show(
                            context,
                            message: 'Downloaded and imported.',
                            actionLabel: 'Undo',
                            onAction: () {
                              _log(category: 'restore', action: 'Undo after Drive download overwrite');
                              unawaited(_undoRestoreLocal(localBefore));
                            },
                            duration: const Duration(seconds: 8),
                          );

                          unawaited(_refresh());
                        },
                  icon: const Icon(LucideIcons.downloadCloud, size: 16),
                  label: const Text('Download now'),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.textPrimary, side: const BorderSide(color: AppTheme.borderColor)),
                ),
                OutlinedButton.icon(
                  onPressed: _loading
                      ? null
                      : () async {
                          setState(() => _loading = true);
                          try {
                            final json = ref.read(userProvider.notifier).exportUserStatsJson(pretty: false);
                            final snap = await LocalBackupService.instance.saveRestorePoint(
                              json: json,
                              reason: 'manual_restore_point',
                            );
                            _log(
                              category: 'restore',
                              action: 'Restore point created',
                              details: _fmtMs(snap.createdAtMs),
                            );
                            if (!context.mounted) return;
                            AppToast.show(
                              context,
                              message: 'Restore point created (${_fmtMs(snap.createdAtMs)}).',
                              duration: const Duration(seconds: 6),
                            );
                          } catch (_) {
                            _log(
                              category: 'restore',
                              action: 'Restore point creation failed',
                              severity: AuditLogSeverity.error,
                            );
                            if (!context.mounted) return;
                            AppToast.show(context, message: 'Failed to create restore point.');
                          } finally {
                            if (mounted) setState(() => _loading = false);
                          }
                          unawaited(_refresh());
                        },
                  icon: const Icon(LucideIcons.archive, size: 16),
                  label: const Text('Create restore point'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: const BorderSide(color: AppTheme.borderColor),
                  ),
                ),
                  OutlinedButton.icon(
                    onPressed: (!_signedIn || _loading)
                        ? null
                        : () async {
                            final confirmed = await _confirmResetCloudData(context);
                            if (!confirmed) return;

                              _log(
                                category: 'sync',
                                action: 'Reset cloud data confirmed',
                                severity: AuditLogSeverity.warning,
                              );

                            setState(() => _loading = true);
                            final ok = await DriveSyncService.instance.resetCloudData();
                            await DriveSyncService.instance.clearLocalSyncMetadata();

                              _log(
                                category: 'sync',
                                action: ok ? 'Reset cloud data succeeded' : 'Reset cloud data failed',
                                severity: ok ? AuditLogSeverity.warning : AuditLogSeverity.error,
                              );

                            if (!context.mounted) return;
                            AppToast.show(
                              context,
                              message: ok
                                  ? 'Cloud data reset. (Drive AppData cleared)'
                                  : 'Reset failed. Check “Last error” for details.',
                              duration: const Duration(seconds: 8),
                            );

                            // If Drive is primary, re-sync so the app can re-initialize Drive from local cache.
                            if (ok && _drivePrimary) {
                              unawaited(ref.read(userProvider.notifier).syncFromDriveIfRemoteNewer(force: true));
                            }

                            unawaited(_refresh());
                          },
                    icon: const Icon(LucideIcons.trash2, size: 16),
                    label: const Text('Reset cloud data'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.6)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            CyberCard(
              padding: AppTheme.cardPaddingStandard,
              child: const Text(
                'Note: Google Drive sync requires enabling the Drive API for your app in Google Cloud and configuring OAuth consent. If you haven\'t done that yet, sign-in may succeed but uploads/downloads can fail.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
              ),
            ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          SizedBox(
            width: 120,
            child: Text(k, style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          ),
          Expanded(
            child: Text(v, style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Future<void> _undoRestoreLocal(String json) async {
    final restored = await ref.read(userProvider.notifier).importUserStatsJson(json);
    if (!mounted) return;
    AppToast.show(context, message: restored ? 'Restored previous local data.' : 'Undo failed.');
    unawaited(_refresh());
  }

  Future<bool> _confirmOverwriteFromDrive(
    BuildContext context, {
    required String? remoteModifiedRfc3339,
  }) async {
    final ok = await showDialog<bool>(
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
            'This will overwrite all local data with the version from Google Drive.\n\n'
            'Remote modified: ${_fmtRfc3339(remoteModifiedRfc3339)}\n\n'
            'Safety: we will create a local restore point before overwriting, and you can Undo right after import.',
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

    return ok == true;
  }

  Future<_ConflictAction> _resolveConflict(
    BuildContext context, {
    required String? remoteModifiedRfc3339,
    required int? lastUploadAtMs,
    required int? lastLocalSaveAtMs,
  }) async {
    final res = await showDialog<_ConflictAction>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Sync conflict detected', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: Text(
            'Both your device and Google Drive have changes.\n\n'
            'Last local change (sync): ${_fmtMs(lastLocalSaveAtMs)}\n'
            'Last upload: ${_fmtMs(lastUploadAtMs)}\n'
            'Remote modified: ${_fmtRfc3339(remoteModifiedRfc3339)}\n\n'
            'Choose what to keep:',
            style: const TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(_ConflictAction.cancel),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(_ConflictAction.uploadLocal),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.textPrimary,
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              child: const Text('Upload local'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(_ConflictAction.overwriteLocal),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Overwrite local'),
            ),
          ],
        );
      },
    );
    return res ?? _ConflictAction.cancel;
  }

  Future<bool> _confirmResetCloudData(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text(
            'Reset cloud data?',
            style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
          ),
          content: const Text(
            'This will DELETE the app\'s data stored in Google Drive AppData, including:\n'
            '• Latest backup\n'
            '• Daily snapshots\n'
            '• Active focus session sync\n\n'
            'Your local data will NOT be deleted.\n\n'
            'After resetting, you can use “Upload now” to re-initialize Drive, or enable Drive primary storage to sync automatically.',
            style: TextStyle(color: AppTheme.textSecondary, height: 1.25),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
              child: const Text('Delete cloud data'),
            ),
          ],
        );
      },
    );

    return ok == true;
  }
}

enum _ConflictAction {
  cancel,
  uploadLocal,
  overwriteLocal,
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.6)),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
  }
}
