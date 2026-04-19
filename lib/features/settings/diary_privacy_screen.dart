import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/device_auth_service.dart';
import '../../shared/services/diary_lock_prefs.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/premium_skeleton.dart';

class DiaryPrivacyScreen extends ConsumerStatefulWidget {
  const DiaryPrivacyScreen({super.key});

  @override
  ConsumerState<DiaryPrivacyScreen> createState() => _DiaryPrivacyScreenState();
}

class _DiaryPrivacyScreenState extends ConsumerState<DiaryPrivacyScreen> {
  final _auth = DeviceAuthService();

  bool _loading = true;
  bool _supported = false;
  bool _enabled = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final enabled = await DiaryLockPrefs.isEnabled();
    final supported = await _auth.isSupported();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _supported = supported;
      _loading = false;
    });
  }

  Future<void> _setEnabled(bool next) async {
    if (!_supported) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Device authentication is not available on this device.')),
      );
      return;
    }

    final ok = await _auth.authenticate(
      reason: next
          ? 'Enable Diary lock using your device password/biometrics.'
          : 'Disable Diary lock using your device password/biometrics.',
    );
    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Authentication cancelled/failed.')),
      );
      return;
    }

    await DiaryLockPrefs.setEnabled(next);
    if (!mounted) return;
    setState(() => _enabled = next);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(next ? 'Diary lock enabled.' : 'Diary lock disabled.')),
    );
  }

  Future<void> _confirmAndClearDiary() async {
    final entryCount = ref.read(userProvider).diary.length;
    if (entryCount == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No diary entries to clear.')),
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text(
            'Clear all diary entries?',
            style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.bold),
          ),
          content: Text(
            'This will permanently delete $entryCount diary entr${entryCount == 1 ? 'y' : 'ies'} from this profile. This change will also sync to cloud backups.',
            style: const TextStyle(color: AppTheme.textPrimary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
            ),
          ],
        );
      },
    );

    if (confirm != true) return;

    final ok = await _auth.authenticate(
      reason: 'Confirm clearing all diary entries.',
    );
    if (!mounted) return;

    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Authentication cancelled/failed.')),
      );
      return;
    }

    ref.read(userProvider.notifier).clearDiaryEntries();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Diary cleared.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Diary privacy', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      ),
      body: PageEntrance(
        child: Padding(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingDense,
            child: _loading
                ? const Padding(
                    padding: AppTheme.cardPaddingStandard,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        PremiumSkeleton.line(width: 140, height: 14),
                        SizedBox(height: 10),
                        PremiumSkeletonColumn(lines: 3, lineHeight: 11, gap: 8),
                        SizedBox(height: 16),
                        PremiumSkeleton.line(height: 44, borderRadius: BorderRadius.all(Radius.circular(12))),
                      ],
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SwitchListTile(
                        value: _enabled,
                        onChanged: _supported ? _setEnabled : null,
                        title: const Text('Lock diary', style: TextStyle(color: AppTheme.textPrimary)),
                        subtitle: Text(
                          _supported
                              ? 'Require device password/PIN/pattern or biometrics to open Diary.'
                              : 'Device authentication is not available on this platform/device.',
                          style: const TextStyle(color: AppTheme.textSecondary),
                        ),
                        activeThumbColor: AppTheme.primary,
                      ),
                      const Divider(height: 20, color: AppTheme.borderColor),
                      ListTile(
                        leading: const Icon(LucideIcons.trash2, color: Colors.redAccent),
                        title: const Text('Clear all diary entries', style: TextStyle(color: Colors.redAccent)),
                        subtitle: const Text(
                          'Requires device authentication.',
                          style: TextStyle(color: AppTheme.textSecondary),
                        ),
                        onTap: _supported ? _confirmAndClearDiary : null,
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
