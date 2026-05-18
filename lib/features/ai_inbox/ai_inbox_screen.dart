import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/device_auth_service.dart';
import '../../shared/services/mentor_ai_service.dart';
import '../../shared/services/ai_inbox_pin_prefs.dart';
import '../../shared/services/sensitive_screen_lock_prefs.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/premium_chip.dart';

class AiInboxScreen extends ConsumerStatefulWidget {
  const AiInboxScreen({super.key});

  @override
  ConsumerState<AiInboxScreen> createState() => _AiInboxScreenState();
}

class _AiInboxScreenState extends ConsumerState<AiInboxScreen> {
  final TextEditingController _askController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();
  bool _isAsking = false;

  Set<String> _pinnedIds = <String>{};
  _InboxCategory _category = _InboxCategory.all;

  late Future<_InboxUnlockState> _unlockFuture;

  @override
  void initState() {
    super.initState();
    _unlockFuture = _unlockIfNeeded();

    AiInboxPinPrefs.getPinnedIds().then((ids) {
      if (!mounted) return;
      setState(() => _pinnedIds = ids);
    });
  }

  @override
  void dispose() {
    _askController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  _InboxCategory _categoryForText(String text) {
    final s = text.trim().toLowerCase();
    if (s.isEmpty) return _InboxCategory.coach;

    if (s.contains('you asked:')) return _InboxCategory.coach;
    if (s.contains('achievement unlocked') || s.contains('unlocked') || s.contains('unlock')) return _InboxCategory.unlocks;
    if (s.contains('sync') || s.contains('drive') || s.contains('backup')) return _InboxCategory.sync;
    if (s.contains('error') || s.contains("couldn't") || s.contains('failed')) return _InboxCategory.system;
    return _InboxCategory.coach;
  }

  String _categoryLabel(_InboxCategory c) {
    return switch (c) {
      _InboxCategory.all => 'All',
      _InboxCategory.coach => 'Coach',
      _InboxCategory.unlocks => 'Unlocks',
      _InboxCategory.sync => 'Sync',
      _InboxCategory.system => 'System',
    };
  }

  IconData _categoryIcon(_InboxCategory c) {
    return switch (c) {
      _InboxCategory.all => LucideIcons.inbox,
      _InboxCategory.coach => LucideIcons.sparkles,
      _InboxCategory.unlocks => LucideIcons.award,
      _InboxCategory.sync => LucideIcons.cloud,
      _InboxCategory.system => LucideIcons.alertTriangle,
    };
  }

  Color _categoryAccent(_InboxCategory c) {
    return switch (c) {
      _InboxCategory.all => AppTheme.borderColor,
      _InboxCategory.coach => AppTheme.primary,
      _InboxCategory.unlocks => Colors.greenAccent,
      _InboxCategory.sync => AppTheme.secondary,
      _InboxCategory.system => Colors.redAccent,
    };
  }

  Future<void> _togglePinned(BuildContext context, String id) async {
    final next = await AiInboxPinPrefs.togglePinned(id);
    if (!context.mounted) return;
    if (!mounted) return;
    setState(() => _pinnedIds = next);
    AppToast.show(
      context,
      message: next.contains(id) ? 'Pinned message' : 'Unpinned message',
      icon: LucideIcons.pin,
      duration: const Duration(seconds: 2),
    );
  }

  Widget _messageCard(BuildContext context, dynamic m) {
    final c = _categoryForText(m.text);
    final accent = _categoryAccent(c);
    final pinned = _pinnedIds.contains(m.id);
    final dim = m.read;

    return Semantics(
      button: true,
      label: 'AI Inbox message. ${_categoryLabel(c)}. ${dim ? 'Read' : 'Unread'}. ${_timeAgo(m.createdAtMs)}.',
      child: InkWell(
        onTap: () => ref.read(userProvider.notifier).markAiInboxMessageRead(m.id),
        child: CyberCard(
          padding: AppTheme.cardPaddingDense,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 4,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dim ? 0.35 : 0.9),
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                _categoryIcon(c),
                size: 18,
                color: accent.withValues(alpha: dim ? 0.55 : 0.95),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          _categoryLabel(c),
                          style: TextStyle(
                            color: accent.withValues(alpha: dim ? 0.55 : 0.95),
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          _timeAgo(m.createdAtMs),
                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                        ),
                        const Spacer(),
                        if (!dim)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.25)),
                            ),
                            child: const Text(
                              'Unread',
                              style: TextStyle(color: AppTheme.primary, fontSize: 10, letterSpacing: 0.4, fontWeight: FontWeight.w800),
                            ),
                          ),
                        IconButton(
                          tooltip: pinned ? 'Unpin' : 'Pin',
                          icon: Icon(
                            pinned ? LucideIcons.pinOff : LucideIcons.pin,
                            size: 16,
                            color: AppTheme.textSecondary,
                          ),
                          onPressed: () => _togglePinned(context, m.id),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      m.text,
                      style: TextStyle(
                        color: dim ? AppTheme.textSecondary : AppTheme.textPrimary,
                        fontSize: 13,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<_InboxUnlockState> _unlockIfNeeded() async {
    try {
      final locked = await SensitiveScreenLockPrefs.lockAiInboxEnabled();
      if (!locked) return _InboxUnlockState.unlocked;

      final auth = DeviceAuthService();
      final supported = await auth.isSupported();
      if (!supported) return _InboxUnlockState.unsupported;

      final ok = await auth.authenticate(reason: 'Unlock AI Inbox');
      return ok ? _InboxUnlockState.unlocked : _InboxUnlockState.denied;
    } catch (_) {
      // Best-effort: if prefs/plugin fail, don't brick the screen.
      return _InboxUnlockState.unlocked;
    }
  }

  Future<void> _askMentor(BuildContext context) async {
    final q = _askController.text.trim();
    if (q.isEmpty) return;
    if (_isAsking) return;

    setState(() {
      _isAsking = true;
    });

    try {
      final reply = await MentorAiService.reply(question: q);
      final cleaned = reply.trim();
      if (cleaned.isNotEmpty) {
        final msg = 'You asked: "$q"\n\n$cleaned';
        ref.read(userProvider.notifier).pushAiInboxMessage(msg, read: false, setPending: false);
        _askController.clear();
        if (context.mounted) {
          AppToast.show(
            context,
            message: 'Mentor reply delivered to AI Inbox.',
            icon: LucideIcons.check,
            duration: const Duration(seconds: 2),
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        AppToast.show(
          context,
          message: 'Could not generate a reply right now.',
          icon: LucideIcons.alertTriangle,
          duration: const Duration(seconds: 3),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _isAsking = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_InboxUnlockState>(
      future: _unlockFuture,
      builder: (context, snapshot) {
        final state = snapshot.data;
        final done = snapshot.connectionState == ConnectionState.done;
        if (!done) {
          return _buildLockedScaffold(
            context,
            title: 'Unlocking…',
            body: const Text(
              'Checking security settings…',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
            ),
            showRetry: false,
          );
        }

        if (state != _InboxUnlockState.unlocked) {
          final title = state == _InboxUnlockState.unsupported ? 'Device auth unavailable' : 'Locked';
          final msg = state == _InboxUnlockState.unsupported
              ? 'This device/platform does not support device authentication, so AI Inbox is blocked while lock is enabled.'
              : 'AI Inbox is locked. Authenticate to continue.';
          return _buildLockedScaffold(
            context,
            title: title,
            body: Text(
              msg,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.25),
            ),
            showRetry: state != _InboxUnlockState.unsupported,
          );
        }

        final stats = ref.watch(userProvider);
        final inbox = stats.aiInbox;
        final unreadCount = inbox.where((m) => !m.read).length;

        final query = _searchController.text.trim().toLowerCase();
        final filtered = inbox.where((m) {
          final c = _categoryForText(m.text);
          final matchesCategory = _category == _InboxCategory.all || c == _category;
          final matchesQuery = query.isEmpty || m.text.toLowerCase().contains(query);
          return matchesCategory && matchesQuery;
        }).toList(growable: false);

        filtered.sort((a, b) {
          final ap = _pinnedIds.contains(a.id) ? 0 : 1;
          final bp = _pinnedIds.contains(b.id) ? 0 : 1;
          if (ap != bp) return ap - bp;

          final ar = a.read ? 1 : 0;
          final br = b.read ? 1 : 0;
          if (ar != br) return ar - br;

          return b.createdAtMs.compareTo(a.createdAtMs);
        });

        return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
        title: const Text('AI Inbox', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          if (unreadCount > 0)
            TextButton(
              onPressed: () => ref.read(userProvider.notifier).markAllAiInboxRead(),
              child: const Text('Mark all read'),
            ),
          TextButton(
            onPressed: () => ref.read(userProvider.notifier).clearAiInbox(),
            child: const Text('Clear'),
          ),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: AppTheme.cardPaddingStandard,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.sparkles, color: AppTheme.primary, size: 18),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Ask mentor',
                            style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (_isAsking)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _askController,
                      minLines: 2,
                      maxLines: 5,
                      textInputAction: TextInputAction.newline,
                      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Ask for a plan, a next step, or a quick diagnosis…',
                        hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        filled: true,
                        fillColor: AppTheme.background.withValues(alpha: 0.35),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppTheme.primary, width: 1.3),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: CyberButton(
                            text: _isAsking ? 'Asking…' : 'Ask mentor',
                            icon: LucideIcons.send,
                            fullWidth: true,
                            onPressed: _isAsking ? null : () => _askMentor(context),
                          ),
                        ),
                        const SizedBox(width: 12),
                        CyberButton(
                          text: 'Clear',
                          icon: LucideIcons.trash2,
                          variant: CyberButtonVariant.outline,
                          onPressed: _isAsking
                              ? null
                              : () {
                                  _askController.clear();
                                  setState(() {});
                                },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Tip: AI is offline by default. Enable HF via runtime env if you want stronger text.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.25),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              CyberCard(
                padding: AppTheme.cardPaddingDense,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.bot, color: AppTheme.primary, size: 18),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Messages',
                            style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (unreadCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.primary.withValues(alpha: 0.15),
                              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$unreadCount unread',
                              style: const TextStyle(color: AppTheme.primary, fontSize: 12),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in _InboxCategory.values)
                          PremiumFilterChip(
                            selected: _category == c,
                            label: _categoryLabel(c),
                            icon: _categoryIcon(c),
                            onSelected: (v) {
                              if (!v) return;
                              setState(() => _category = c);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _searchController,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search messages…',
                        hintStyle: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        prefixIcon: const Icon(LucideIcons.search, size: 18, color: AppTheme.textSecondary),
                        filled: true,
                        fillColor: AppTheme.background.withValues(alpha: 0.35),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.8)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: AppTheme.primary, width: 1.3),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          'No matching messages.',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                        ),
                      )
                    else
                      ...filtered.map((m) {
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _messageCard(context, m),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
      },
    );
  }

  Scaffold _buildLockedScaffold(
    BuildContext context, {
    required String title,
    required Widget body,
    required bool showRetry,
  }) {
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
              context.go('/');
            }
          },
        ),
        title: const Text('AI Inbox', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      ),
      body: PageEntrance(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Padding(
              padding: AppTheme.cardPaddingStandard,
              child: CyberCard(
                padding: AppTheme.cardPaddingStandard,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Icon(LucideIcons.lock, color: AppTheme.primary, size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            title,
                            style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold, letterSpacing: 0.6),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    body,
                    const SizedBox(height: 12),
                    if (showRetry)
                      CyberButton(
                        text: 'Unlock',
                        icon: LucideIcons.fingerprint,
                        fullWidth: true,
                        onPressed: () {
                          setState(() {
                            _unlockFuture = _unlockIfNeeded();
                          });
                        },
                      )
                    else
                      CyberButton(
                        text: 'Back',
                        icon: LucideIcons.chevronLeft,
                        fullWidth: true,
                        onPressed: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/');
                          }
                        },
                      ),
                    const SizedBox(height: 6),
                    const Text(
                      'You can change this in Settings → Notes & privacy → Sensitive screen lock.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.25),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _timeAgo(int createdAtMs) {
    if (createdAtMs <= 0) return 'Just now';
    final now = DateTime.now().millisecondsSinceEpoch;
    final deltaMs = (now - createdAtMs).clamp(0, 1 << 62);
    final seconds = (deltaMs / 1000).floor();
    if (seconds < 30) return 'Just now';
    if (seconds < 60) return '${seconds}s ago';
    final minutes = (seconds / 60).floor();
    if (minutes < 60) return '${minutes}m ago';
    final hours = (minutes / 60).floor();
    if (hours < 48) return '${hours}h ago';
    final days = (hours / 24).floor();
    return '${days}d ago';
  }
}

enum _InboxUnlockState {
  unlocked,
  denied,
  unsupported,
}

enum _InboxCategory {
  all,
  coach,
  unlocks,
  sync,
  system,
}
