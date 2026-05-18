import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/user_stats.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/device_auth_service.dart';
import '../../shared/services/diary_lock_prefs.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/premium_skeleton.dart';

class DiaryScreen extends ConsumerStatefulWidget {
  const DiaryScreen({super.key});

  @override
  ConsumerState<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends ConsumerState<DiaryScreen> {
  final _auth = DeviceAuthService();

  bool _checkedLock = false;
  bool _unlocked = false;
  bool _unlocking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _ensureUnlocked();
    });
  }

  Future<void> _ensureUnlocked() async {
    if (_unlocking || _checkedLock) return;

    final enabled = await DiaryLockPrefs.isEnabled();
    if (!mounted) return;

    if (!enabled) {
      setState(() {
        _checkedLock = true;
        _unlocked = true;
      });
      return;
    }

    setState(() {
      _unlocking = true;
    });

    final supported = await _auth.isSupported();
    final ok = supported
        ? await _auth.authenticate(reason: 'Unlock Diary using your device password/biometrics.')
        : false;

    if (!mounted) return;

    setState(() {
      _unlocking = false;
      _checkedLock = true;
      _unlocked = ok;
    });

    if (!ok) {
      final nav = Navigator.of(context);
      if (nav.canPop()) {
        nav.pop();
      }
    }
  }

  Future<void> _confirmAndClearAll() async {
    final entryCount = ref.read(userProvider).diary.length;
    if (entryCount == 0) return;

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
            'This will permanently delete $entryCount diary entr${entryCount == 1 ? 'y' : 'ies'} from this profile.',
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

    final supported = await _auth.isSupported();
    final ok = supported ? await _auth.authenticate(reason: 'Confirm clearing all diary entries.') : false;
    if (!mounted) return;
    if (!ok) return;

    ref.read(userProvider.notifier).clearDiaryEntries();
  }

  static String _isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _openEditor({DiaryEntry? existing, String? seedDate}) async {
    final now = DateTime.now();
    final initialDateStr = existing?.date ?? seedDate ?? _isoDate(now);

    final dateController = TextEditingController(text: initialDateStr);
    final bodyController = TextEditingController(text: existing?.body ?? '');

    final isEdit = existing != null;

    Future<void> pickDate() async {
      final parsed = DateTime.tryParse(dateController.text.trim());
      final initial = parsed ?? now;
      final picked = await showDatePicker(
        context: context,
        initialDate: initial,
        firstDate: DateTime(2000),
        lastDate: DateTime(now.year + 5),
      );
      if (picked == null) return;
      dateController.text = _isoDate(picked);
    }

    final res = await showDialog<_DiaryEditorResult>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: Text(
            isEdit ? 'Edit diary entry' : 'New diary entry',
            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 620,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: dateController,
                        readOnly: true,
                        style: const TextStyle(color: AppTheme.textPrimary),
                        decoration: const InputDecoration(
                          labelText: 'Date',
                          labelStyle: TextStyle(color: AppTheme.textSecondary),
                        ),
                        onTap: pickDate,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: pickDate,
                      icon: const Icon(LucideIcons.calendar, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: bodyController,
                  style: const TextStyle(color: AppTheme.textPrimary),
                  minLines: 6,
                  maxLines: 12,
                  decoration: const InputDecoration(
                    labelText: 'Entry',
                    labelStyle: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            if (isEdit)
              TextButton.icon(
                onPressed: () => Navigator.of(context).pop(const _DiaryEditorResult(delete: true)),
                icon: const Icon(LucideIcons.trash2, size: 18, color: Colors.redAccent),
                label: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
              ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(null),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(context).pop(
                  _DiaryEditorResult(
                    date: dateController.text.trim(),
                    body: bodyController.text,
                  ),
                );
              },
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    if (!mounted || res == null) return;
    final notifier = ref.read(userProvider.notifier);

    if (res.delete) {
      if (existing != null) {
        notifier.deleteDiaryEntry(existing.id);
      }
      return;
    }

    final date = res.date?.trim() ?? '';
    if (date.isEmpty) return;
    final body = res.body ?? '';

    // Avoid adding empty entries.
    if (body.trim().isEmpty) return;

    notifier.upsertDiaryEntry(date: date, body: body);
  }

  @override
  Widget build(BuildContext context) {
    if (_unlocking || (!_checkedLock && !_unlocked)) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => context.pop(),
          ),
          title: const Text('Diary', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        ),
        body: PageEntrance(
          child: Padding(
            padding: AppTheme.cardPaddingStandard,
            child: CyberCard(
              padding: AppTheme.cardPaddingStandard,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.lock, color: AppTheme.textSecondary),
                      const SizedBox(width: 10),
                      Text(
                        'Unlocking…',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const PremiumSkeletonColumn(lines: 4),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: PremiumSkeleton.line(height: 38, borderRadius: BorderRadius.all(Radius.circular(12)))),
                      const SizedBox(width: 12),
                      Expanded(child: PremiumSkeleton.line(height: 38, borderRadius: BorderRadius.all(Radius.circular(12)))),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (!_unlocked) {
      return Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => context.pop(),
          ),
          title: const Text('Diary', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        ),
        body: PageEntrance(
          child: Padding(
            padding: AppTheme.cardPaddingStandard,
            child: CyberCard(
              padding: AppTheme.cardPaddingStandard,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(LucideIcons.lock, color: AppTheme.textSecondary),
                  const SizedBox(height: 10),
                  const Text(
                    'Diary is locked.',
                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  ElevatedButton(
                    onPressed: _ensureUnlocked,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
                    child: const Text('Unlock'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final entries = ref.watch(userProvider.select((s) => s.diary));

    // Sort by date desc (ISO strings sort lexicographically).
    final sorted = [...entries]..sort((a, b) => b.date.compareTo(a.date));

    String formatDate(String iso) {
      final dt = DateTime.tryParse(iso);
      if (dt == null) return iso;
      return DateFormat.yMMMMd().format(dt);
    }

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.pop(),
        ),
        title: const Text('Diary', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(LucideIcons.moreVertical),
            color: AppTheme.cardBg,
            onSelected: (value) {
              if (value == 'clear_all') {
                _confirmAndClearAll();
              }
            },
            itemBuilder: (context) {
              return [
                const PopupMenuItem<String>(
                  value: 'clear_all',
                  child: Row(
                    children: [
                      Icon(LucideIcons.trash2, size: 18, color: Colors.redAccent),
                      SizedBox(width: 10),
                      Text('Clear all entries', style: TextStyle(color: Colors.redAccent)),
                    ],
                  ),
                ),
              ];
            },
          ),
          IconButton(
            tooltip: 'New (today)',
            onPressed: () => _openEditor(seedDate: _isoDate(DateTime.now())),
            icon: const Icon(LucideIcons.plus),
          ),
        ],
      ),
      body: PageEntrance(
        child: Padding(
          padding: AppTheme.cardPaddingStandard,
          child: CyberCard(
            padding: AppTheme.cardPaddingDense,
            child: sorted.isEmpty
                ? const Padding(
                    padding: AppTheme.cardPaddingStandard,
                    child: Text('No diary entries yet. Tap + to write today.', style: TextStyle(color: AppTheme.textSecondary)),
                  )
                : ListView.separated(
                    itemCount: sorted.length,
                    separatorBuilder: (context, index) => const Divider(height: 1, color: AppTheme.borderColor),
                    itemBuilder: (context, i) {
                      final d = sorted[i];
                      final body = d.body.trim();
                      final subtitle = body.isEmpty
                          ? '—'
                          : (body.length > 120 ? '${body.substring(0, 120)}…' : body);

                      return ListTile(
                        title: Text(formatDate(d.date), style: const TextStyle(color: AppTheme.textPrimary)),
                        subtitle: Text(subtitle, style: const TextStyle(color: AppTheme.textSecondary)),
                        trailing: const Icon(LucideIcons.chevronRight, size: 18, color: AppTheme.textSecondary),
                        onTap: () => _openEditor(existing: d),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}

class _DiaryEditorResult {
  final String? date;
  final String? body;
  final bool delete;

  const _DiaryEditorResult({
    this.date,
    this.body,
    this.delete = false,
  });
}
