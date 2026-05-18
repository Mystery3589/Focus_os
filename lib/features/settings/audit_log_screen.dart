import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/services/audit_log_service.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_entrance.dart';

class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  late Future<List<AuditLogEntry>> _future;
  String _categoryFilter = 'all';

  @override
  void initState() {
    super.initState();
    _future = AuditLogService.instance.list();
  }

  Future<void> _reload() async {
    setState(() {
      _future = AuditLogService.instance.list();
    });
  }

  String _fmtMs(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms).toLocal();
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')} '
        '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Color _severityColor(AuditLogSeverity s) {
    switch (s) {
      case AuditLogSeverity.info:
        return AppTheme.primary;
      case AuditLogSeverity.warning:
        return Colors.orangeAccent;
      case AuditLogSeverity.error:
        return Colors.redAccent;
    }
  }

  IconData _severityIcon(AuditLogSeverity s) {
    switch (s) {
      case AuditLogSeverity.info:
        return LucideIcons.info;
      case AuditLogSeverity.warning:
        return LucideIcons.alertTriangle;
      case AuditLogSeverity.error:
        return LucideIcons.xCircle;
    }
  }

  Future<void> _copyAll(List<AuditLogEntry> entries) async {
    final payload = entries.map((e) => e.toJson()).toList(growable: false);
    final text = const JsonEncoder.withIndent('  ').convert(payload);
    await Clipboard.setData(ClipboardData(text: text));

    if (!mounted) return;
    AppToast.show(context, message: 'Audit log copied to clipboard.');
  }

  Future<void> _confirmAndClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: const BorderSide(color: AppTheme.borderColor),
          ),
          title: const Text('Clear audit log?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: const Text(
            'This removes local audit log entries from this device only.',
            style: TextStyle(color: AppTheme.textSecondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Clear'),
            )
          ],
        );
      },
    );

    if (ok != true) return;

    await AuditLogService.instance.clear();
    await _reload();

    if (!mounted) return;
    AppToast.show(context, message: 'Audit log cleared.');
  }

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
        title: const Text('Audit log', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: const [AiInboxBellAction()],
      ),
      body: PageEntrance(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CyberCard(
                  padding: AppTheme.cardPaddingStandard,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('What this records', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 8),
                      const Text(
                        'Sync actions, restores/imports, and other critical changes.\n\n'
                        'Note: this is stored locally on this device (it is not uploaded to Drive).',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _FilterChip(
                            label: 'All',
                            selected: _categoryFilter == 'all',
                            onTap: () => setState(() => _categoryFilter = 'all'),
                          ),
                          _FilterChip(
                            label: 'Sync',
                            selected: _categoryFilter == 'sync',
                            onTap: () => setState(() => _categoryFilter = 'sync'),
                          ),
                          _FilterChip(
                            label: 'Restore',
                            selected: _categoryFilter == 'restore',
                            onTap: () => setState(() => _categoryFilter = 'restore'),
                          ),
                          _FilterChip(
                            label: 'Data',
                            selected: _categoryFilter == 'data',
                            onTap: () => setState(() => _categoryFilter = 'data'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                FutureBuilder<List<AuditLogEntry>>(
                  future: _future,
                  builder: (context, snap) {
                    final entries = snap.data ?? const <AuditLogEntry>[];
                    final filtered = _categoryFilter == 'all'
                        ? entries
                        : entries.where((e) => e.category == _categoryFilter).toList(growable: false);

                    return CyberCard(
                      padding: AppTheme.cardPaddingStandard,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text('Entries', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                              ),
                              IconButton(
                                tooltip: 'Copy all',
                                onPressed: filtered.isEmpty ? null : () => _copyAll(filtered),
                                icon: const Icon(LucideIcons.copy, size: 18, color: AppTheme.textSecondary),
                              ),
                              IconButton(
                                tooltip: 'Clear',
                                onPressed: entries.isEmpty ? null : _confirmAndClear,
                                icon: const Icon(LucideIcons.trash2, size: 18, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          if (snap.connectionState == ConnectionState.waiting)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 18),
                              child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
                            )
                          else if (filtered.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 10),
                              child: Text(
                                'No audit entries yet.',
                                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                              ),
                            )
                          else
                            ...filtered.map(
                              (e) {
                                final c = _severityColor(e.severity);
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: AppTheme.background.withValues(alpha: 0.25),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.9)),
                                    ),
                                    child: Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          width: 34,
                                          height: 34,
                                          decoration: BoxDecoration(
                                            color: c.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: c.withValues(alpha: 0.35)),
                                          ),
                                          child: Icon(_severityIcon(e.severity), color: c, size: 16),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                e.action,
                                                style: const TextStyle(
                                                  color: AppTheme.textPrimary,
                                                  fontWeight: FontWeight.w800,
                                                  height: 1.15,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                '${_fmtMs(e.createdAtMs)} • ${e.category}',
                                                style: AppTheme.captionStyle(fontSize: 12),
                                              ),
                                              if ((e.details ?? '').trim().isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Text(
                                                  (e.details ?? '').trim(),
                                                  style: AppTheme.captionStyle(
                                                    fontSize: 12,
                                                    color: AppTheme.textSecondary.withValues(alpha: 0.95),
                                                    height: 1.25,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary : AppTheme.background.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? AppTheme.primary : AppTheme.borderColor.withValues(alpha: 0.9)),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : AppTheme.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
