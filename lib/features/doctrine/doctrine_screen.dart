import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/principle.dart';
import '../../shared/models/principle_event.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/doctrine_service.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';

class DoctrineScreen extends ConsumerStatefulWidget {
  const DoctrineScreen({super.key});

  @override
  ConsumerState<DoctrineScreen> createState() => _DoctrineScreenState();
}

class _DoctrineScreenState extends ConsumerState<DoctrineScreen> {
  Future<void> _addPrincipleDialog() async {
    final titleController = TextEditingController();
    final notesController = TextEditingController();
    var strictness = 3;

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setLocal) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: const BorderSide(color: AppTheme.borderColor),
              ),
              title: const Text('New principle', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: titleController,
                      autofocus: true,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: InputDecoration(
                        labelText: 'Principle',
                        hintText: 'e.g. No breaks during focus',
                        hintStyle: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.8)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.35)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.primary.withValues(alpha: 0.9)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      minLines: 2,
                      maxLines: 4,
                      decoration: InputDecoration(
                        labelText: 'Notes (optional)',
                        hintText: 'Why this matters to you…',
                        hintStyle: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.8)),
                        enabledBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.35)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderSide: BorderSide(color: AppTheme.primary.withValues(alpha: 0.9)),
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('Strictness: $strictness/5', style: const TextStyle(color: AppTheme.textSecondary)),
                    Slider(
                      value: strictness.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: strictness.toString(),
                      onChanged: (v) => setLocal(() => strictness = v.round()),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Tip: keep principles simple and measurable. The app will interpret some rules automatically (offline MVP).',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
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
                  child: const Text('Add'),
                ),
              ],
            );
          },
        );
      },
    );

    if (ok != true) return;

    final t = titleController.text.trim();
    if (t.isEmpty) return;

    ref.read(userProvider.notifier).addPrinciple(
          title: t,
          notes: notesController.text.trim(),
          strictness: strictness,
        );
  }

  String _fmtTime(int atMs) {
    final d = DateTime.fromMillisecondsSinceEpoch(atMs);
    final hh = d.hour.toString().padLeft(2, '0');
    final mm = d.minute.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    final mo = d.month.toString().padLeft(2, '0');
    return '${d.year}-$mo-$dd $hh:$mm';
  }

  String _ruleLabel(Principle p) {
    switch (p.rule.kind) {
      case DoctrineService.ruleNoBreakTakenDuringFocus:
        return 'No breaks during focus';
      case DoctrineService.ruleNoMissionAbandon:
        return 'Don\'t abandon missions';
      case DoctrineService.ruleRequireHabitDaily:
        return 'Habit daily';
      case DoctrineService.ruleRequireWorkoutDaily:
        return 'Workout daily';
      default:
        return p.rule.kind.isEmpty ? 'Custom' : p.rule.kind;
    }
  }

  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(userProvider);

    final principles = stats.principles.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

    final events = stats.principleEvents.toList()
      ..sort((a, b) => b.atMs.compareTo(a.atMs));

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => context.go('/'),
          ),
          title: const Text('Doctrine', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          actions: const [
            AiInboxBellAction(),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Principles'),
              Tab(text: 'Log'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.black,
          onPressed: _addPrincipleDialog,
          child: const Icon(LucideIcons.plus, size: 20),
        ),
        body: PageEntrance(
          child: TabBarView(
            children: [
              _PrinciplesTab(
                principles: principles,
                ruleLabel: _ruleLabel,
              ),
              _LogTab(
                events: events,
                principles: principles,
                fmtTime: _fmtTime,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PrinciplesTab extends ConsumerWidget {
  final List<Principle> principles;
  final String Function(Principle p) ruleLabel;

  const _PrinciplesTab({
    required this.principles,
    required this.ruleLabel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (principles.isEmpty) {
      return PageContainer(
        child: CyberCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('No principles yet.', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Text(
                'Add a principle and I\'ll watch for it while you use the app (Focus, Missions, Habits, Workout).',
                style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 96),
      child: PageContainer(
        child: Column(
          children: [
            for (final p in principles) ...[
              CyberCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            p.title,
                            style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            ruleLabel(p),
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                          ),
                          if ((p.notes ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              p.notes!.trim(),
                              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      children: [
                        Switch(
                          value: p.active,
                          onChanged: (v) => ref.read(userProvider.notifier).setPrincipleActive(p.id, active: v),
                          activeThumbColor: AppTheme.primary,
                        ),
                        PopupMenuButton<String>(
                          color: AppTheme.cardBg,
                          icon: const Icon(LucideIcons.moreVertical, color: AppTheme.textSecondary, size: 18),
                          onSelected: (v) {
                            if (v == 'delete') {
                              ref.read(userProvider.notifier).deletePrinciple(p.id);
                            }
                          },
                          itemBuilder: (context) => const [
                            PopupMenuItem(value: 'delete', child: Text('Delete')),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}

class _LogTab extends StatelessWidget {
  final List<PrincipleEvent> events;
  final List<Principle> principles;
  final String Function(int atMs) fmtTime;

  const _LogTab({
    required this.events,
    required this.principles,
    required this.fmtTime,
  });

  @override
  Widget build(BuildContext context) {
    final byId = {for (final p in principles) p.id: p};

    if (events.isEmpty) {
      return PageContainer(
        child: CyberCard(
          padding: const EdgeInsets.all(14),
          child: Text(
            'No doctrine events yet.\n\nViolations will show up here when detected (MVP: breaks during focus, mission abandon).',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 96),
      child: PageContainer(
        child: Column(
          children: [
            for (final e in events.take(200)) ...[
              CyberCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      e.type == 'violation' ? LucideIcons.alertTriangle : LucideIcons.checkCircle,
                      color: e.type == 'violation' ? Colors.orangeAccent : Colors.greenAccent,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            byId[e.principleId]?.title ?? 'Principle',
                            style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${fmtTime(e.atMs)} • ${e.type}',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                          ),
                          if ((e.context ?? '').trim().isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              e.context!.trim(),
                              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ),
      ),
    );
  }
}
