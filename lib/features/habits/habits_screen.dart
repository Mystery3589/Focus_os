import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/habit.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/habit_details_panel.dart';
import '../../shared/widgets/habit_list_tile.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/services/habit_templates.dart';

class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen> {
  DateTime _selectedDay = DateTime.now();
  bool _showArchived = false;

  late final TextEditingController _buildIntentController;
  late final TextEditingController _breakIntentController;

  @override
  void initState() {
    super.initState();
    _buildIntentController = TextEditingController();
    _breakIntentController = TextEditingController();
  }

  @override
  void dispose() {
    _buildIntentController.dispose();
    _breakIntentController.dispose();
    super.dispose();
  }

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  String _fmtDay(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  Future<void> _addHabitDialog() async {
    final controller = TextEditingController();

    final title = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          title: const Text('New habit', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: AppTheme.textPrimary),
            decoration: InputDecoration(
              hintText: 'e.g. Meditate',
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
            onSubmitted: (v) => Navigator.of(context).pop(v),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    final t = (title ?? '').trim();
    if (t.isEmpty) return;

    ref.read(userProvider.notifier).addHabit(t);
  }

  int _currentStreak(Habit h) {
    final completed = h.completedDays.toSet();
    var streak = 0;
    var d = _dayStart(DateTime.now());
    while (completed.contains(_dayKey(d))) {
      streak++;
      d = d.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int _completedLastNDays(Habit h, int n) {
    final completed = h.completedDays.toSet();
    var count = 0;
    var d = _dayStart(DateTime.now());
    for (var i = 0; i < n; i++) {
      if (completed.contains(_dayKey(d))) count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }

  void _addIntent({required String kind, required String text}) {
    final t = text.trim();
    if (t.isEmpty) return;
    ref.read(userProvider.notifier).addHabitIntent(kind: kind, text: t);
  }

  Widget _intentComposer({
    required String title,
    required String subtitle,
    required TextEditingController controller,
    required String kind,
    required String buttonText,
    required IconData icon,
  }) {
    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.primary, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            style: const TextStyle(color: AppTheme.textPrimary),
            minLines: 2,
            maxLines: 4,
            decoration: InputDecoration(
              hintText: kind == 'build' ? 'e.g. Meditate for 5 minutes' : 'e.g. Doomscroll after 10pm',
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
          ElevatedButton.icon(
            onPressed: () {
              _addIntent(kind: kind, text: controller.text);
              controller.clear();
              FocusScope.of(context).unfocus();
            },
            icon: const Icon(LucideIcons.plusCircle, size: 18),
            label: Text(buttonText),
          ),
        ],
      ),
    );
  }

  Widget _buildIntentList({
    required List<Map<String, dynamic>> intents,
    required String emptyText,
  }) {
    if (intents.isEmpty) {
      return CyberCard(
        padding: const EdgeInsets.all(14),
        child: Text(
          emptyText,
          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
        ),
      );
    }

    return Column(
      children: [
        for (final i in intents) ...[
          CyberCard(
            padding: const EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    (i['text'] as String?) ?? '',
                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 12),
                PopupMenuButton<String>(
                  color: AppTheme.cardBg,
                  icon: const Icon(LucideIcons.moreVertical, color: AppTheme.textSecondary, size: 18),
                  onSelected: (v) {
                    final id = i['id'] as String;
                    final notifier = ref.read(userProvider.notifier);
                    if (v == 'archive') notifier.archiveHabitIntent(id, archived: true);
                    if (v == 'unarchive') notifier.archiveHabitIntent(id, archived: false);
                    if (v == 'delete') notifier.deleteHabitIntent(id);
                    if (v == 'to_habit') notifier.convertHabitIntentToHabit(id);
                    if (v == 'to_principle') notifier.convertHabitIntentToPrinciple(id);
                  },
                  itemBuilder: (context) {
                    final archived = (i['archived'] as bool?) ?? false;
                    final kind = (i['kind'] as String?) ?? 'build';
                    return [
                      if (!archived && kind == 'build') const PopupMenuItem(value: 'to_habit', child: Text('Convert to Habit')),
                      if (!archived && kind == 'break') const PopupMenuItem(value: 'to_principle', child: Text('Convert to Doctrine')),
                      const PopupMenuDivider(),
                      if (!archived) const PopupMenuItem(value: 'archive', child: Text('Archive')),
                      if (archived) const PopupMenuItem(value: 'unarchive', child: Text('Unarchive')),
                      const PopupMenuDivider(),
                      const PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ];
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ]
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(userProvider);

    final intents = stats.habitIntents.toList()
      ..sort((a, b) => b.createdAtMs.compareTo(a.createdAtMs));

    final buildIntents = intents
        .where((i) => i.kind == 'build')
        .where((i) => _showArchived ? true : !i.archived)
        .map((i) => {'id': i.id, 'text': i.text, 'kind': i.kind, 'archived': i.archived})
        .toList();
    final breakIntents = intents
        .where((i) => i.kind == 'break')
        .where((i) => _showArchived ? true : !i.archived)
        .map((i) => {'id': i.id, 'text': i.text, 'kind': i.kind, 'archived': i.archived})
        .toList();

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(LucideIcons.chevronLeft),
            onPressed: () => context.go('/'),
          ),
          title: const Text('Habits', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          actions: [
            const AiInboxBellAction(),
            IconButton(
              tooltip: 'Analytics',
              onPressed: () => context.go('/habits/analytics'),
              icon: const Icon(LucideIcons.lineChart),
            ),
            IconButton(
              tooltip: 'Doctrine',
              onPressed: () => context.push('/doctrine'),
              icon: const Icon(LucideIcons.book),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Build'),
              Tab(text: 'Break'),
              Tab(text: 'Tracker'),
            ],
          ),
        ),
        body: PageEntrance(
          child: TabBarView(
            children: [
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 96),
                child: PageContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _intentComposer(
                        title: 'Convert into a habit',
                        subtitle: 'Write what you want to become consistent at. Keep it small and specific.',
                        controller: _buildIntentController,
                        kind: 'build',
                        buttonText: 'Add to build list',
                        icon: LucideIcons.sparkles,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Switch(
                            value: _showArchived,
                            onChanged: (v) => setState(() => _showArchived = v),
                            activeThumbColor: AppTheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const Text('Show archived', style: TextStyle(color: AppTheme.textSecondary)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildIntentList(
                        intents: buildIntents,
                        emptyText: 'Nothing here yet. Add something you want to build, then convert it into a tracked Habit.',
                      ),
                    ],
                  ),
                ),
              ),
              SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 96),
                child: PageContainer(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _intentComposer(
                        title: 'Remove a habit from me',
                        subtitle: 'Write what you want to stop. Convert it into a Doctrine principle so the app can watch for violations (MVP rules).',
                        controller: _breakIntentController,
                        kind: 'break',
                        buttonText: 'Add to break list',
                        icon: LucideIcons.shield,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Switch(
                            value: _showArchived,
                            onChanged: (v) => setState(() => _showArchived = v),
                            activeThumbColor: AppTheme.primary,
                          ),
                          const SizedBox(width: 8),
                          const Text('Show archived', style: TextStyle(color: AppTheme.textSecondary)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildIntentList(
                        intents: breakIntents,
                        emptyText: 'Nothing here yet. Add something you want to remove, then convert it into Doctrine.',
                      ),
                    ],
                  ),
                ),
              ),
              _HabitTrackerTab(
                selectedDay: _selectedDay,
                showArchived: _showArchived,
                dayStart: _dayStart,
                dayKey: _dayKey,
                fmtDay: _fmtDay,
                addHabitDialog: _addHabitDialog,
                currentStreak: _currentStreak,
                completedLastNDays: _completedLastNDays,
                onDayChanged: (d) => setState(() => _selectedDay = d),
                onShowArchivedChanged: (v) => setState(() => _showArchived = v),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HabitTrackerTab extends ConsumerWidget {
  final DateTime selectedDay;
  final bool showArchived;
  final DateTime Function(DateTime d) dayStart;
  final int Function(DateTime d) dayKey;
  final String Function(DateTime d) fmtDay;
  final Future<void> Function() addHabitDialog;
  final int Function(Habit h) currentStreak;
  final int Function(Habit h, int n) completedLastNDays;
  final void Function(DateTime d) onDayChanged;
  final void Function(bool v) onShowArchivedChanged;

  const _HabitTrackerTab({
    required this.selectedDay,
    required this.showArchived,
    required this.dayStart,
    required this.dayKey,
    required this.fmtDay,
    required this.addHabitDialog,
    required this.currentStreak,
    required this.completedLastNDays,
    required this.onDayChanged,
    required this.onShowArchivedChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userProvider);
    final day = dayStart(selectedDay);
    final key = dayKey(day);

    final habits = stats.habits.where((h) => showArchived ? true : !h.archived).toList();

    Future<void> showTemplates() async {
      final existingLower = stats.habits.map((h) => h.title.trim().toLowerCase()).toSet();

      Future<void> pickSet(HabitTemplateSet set) async {
        final selected = List<bool>.filled(set.habits.length, true);

        final picked = await showDialog<List<String>>(
          context: context,
          builder: (context) {
            return StatefulBuilder(
              builder: (context, setState) {
                final selectedCount = selected.where((v) => v).length;

                return AlertDialog(
                  backgroundColor: AppTheme.cardBg,
                  title: Text(
                    set.title,
                    style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                  ),
                  content: SizedBox(
                    width: 520,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          set.description,
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        if (set.tag != null)
                          Text(
                            'These habits will be tagged as “${set.tag}”.',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.9), fontSize: 12),
                          ),
                        const SizedBox(height: 10),
                        Flexible(
                          child: SingleChildScrollView(
                            child: Column(
                              children: [
                                for (var i = 0; i < set.habits.length; i++)
                                  CheckboxListTile(
                                    value: selected[i],
                                    controlAffinity: ListTileControlAffinity.leading,
                                    activeColor: AppTheme.primary,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      set.habits[i],
                                      style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                                    ),
                                    onChanged: (v) => setState(() => selected[i] = v ?? false),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        for (var i = 0; i < selected.length; i++) {
                          selected[i] = false;
                        }
                      }),
                      child: const Text('Clear', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        for (var i = 0; i < selected.length; i++) {
                          selected[i] = true;
                        }
                      }),
                      child: const Text('All', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                    ElevatedButton(
                      onPressed: selectedCount == 0
                          ? null
                          : () {
                              final out = <String>[];
                              for (var i = 0; i < set.habits.length; i++) {
                                if (selected[i]) out.add(set.habits[i]);
                              }
                              Navigator.of(context).pop(out);
                            },
                      child: Text('Add $selectedCount'),
                    ),
                  ],
                );
              },
            );
          },
        );

        if (!context.mounted) return;

        if (picked == null || picked.isEmpty) return;

        final toAdd = picked.where((t) => !existingLower.contains(t.trim().toLowerCase())).toList();
        final skipped = picked.length - toAdd.length;

        if (toAdd.isEmpty) {
          AppToast.show(
            context,
            message: 'Nothing to add — you already have these habits.',
            icon: LucideIcons.checkCircle2,
          );
          return;
        }

        ref.read(userProvider.notifier).addHabitsBulk(toAdd, tag: set.tag);

        final msg = skipped > 0 ? 'Added ${toAdd.length} habits ($skipped already existed).' : 'Added ${toAdd.length} habits.';
        AppToast.show(context, message: msg, icon: LucideIcons.sparkles);
      }

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppTheme.cardBg,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (context) {
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Habit templates',
                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pick a set and choose what to add. Existing habits won\'t be duplicated.',
                    style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  Flexible(
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: habitTemplateSets.length,
                      separatorBuilder: (context, index) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final set = habitTemplateSets[i];
                        return CyberCard(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(LucideIcons.layoutTemplate, color: AppTheme.primary, size: 18),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      set.title,
                                      style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      set.description,
                                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.textSecondary.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(999),
                                            border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
                                          ),
                                          child: Text(
                                            '${set.habits.length} habits',
                                            style: const TextStyle(
                                              color: AppTheme.textSecondary,
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (set.tag != null) ...[
                                          const SizedBox(width: 8),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AppTheme.primary.withValues(alpha: 0.12),
                                              borderRadius: BorderRadius.circular(999),
                                              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.25)),
                                            ),
                                            child: Text(
                                              set.tag!,
                                              style: const TextStyle(
                                                color: AppTheme.primary,
                                                fontSize: 11,
                                                fontWeight: FontWeight.w900,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              ElevatedButton(
                                onPressed: () async {
                                  Navigator.of(context).pop();
                                  await pickSet(set);
                                },
                                child: const Text('Pick'),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    String groupLabelForHabit(Habit h) {
      final t = h.tags.isNotEmpty ? h.tags.first.trim() : '';
      return t.isEmpty ? 'Untagged' : t;
    }

    final groups = <String, List<Habit>>{};
    for (final h in habits) {
      final label = groupLabelForHabit(h);
      (groups[label] ??= <Habit>[]).add(h);
    }

    // Stable ordering:
    // 1) Alphabetical by group label (case-insensitive)
    // 2) Put "Untagged" last
    // 3) Within group, alphabetical by habit title
    final groupKeys = groups.keys.toList()
      ..sort((a, b) {
        final aU = a.toLowerCase() == 'untagged';
        final bU = b.toLowerCase() == 'untagged';
        if (aU != bU) return aU ? 1 : -1;
        return a.toLowerCase().compareTo(b.toLowerCase());
      });
    for (final k in groupKeys) {
      groups[k]!.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }

    Widget groupHeader(String label, int count) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 10),
        child: Row(
          children: [
            Icon(
              label.toLowerCase() == 'untagged' ? LucideIcons.layers : LucideIcons.tag,
              size: 16,
              color: AppTheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: AppTheme.textSecondary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
              ),
              child: Text(
                '$count',
                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 96),
      child: PageContainer(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CyberCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(LucideIcons.calendar, color: AppTheme.primary, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          fmtDay(day),
                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Previous day',
                        onPressed: () => onDayChanged(day.subtract(const Duration(days: 1))),
                        icon: const Icon(LucideIcons.chevronLeft, size: 18),
                      ),
                      IconButton(
                        tooltip: 'Next day',
                        onPressed: () => onDayChanged(day.add(const Duration(days: 1))),
                        icon: const Icon(LucideIcons.chevronRight, size: 18),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Switch(
                        value: showArchived,
                        onChanged: onShowArchivedChanged,
                        activeThumbColor: AppTheme.primary,
                      ),
                      const SizedBox(width: 8),
                      const Text('Show archived', style: TextStyle(color: AppTheme.textSecondary)),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: () => onDayChanged(DateTime.now()),
                        icon: const Icon(LucideIcons.rotateCcw, size: 16, color: AppTheme.textSecondary),
                        label: const Text('Today', style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                      const SizedBox(width: 6),
                      TextButton.icon(
                        onPressed: showTemplates,
                        icon: const Icon(LucideIcons.layoutTemplate, size: 16, color: AppTheme.textSecondary),
                        label: const Text('Templates', style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (habits.isEmpty)
              CyberCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'No habits yet.',
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add one and start building your streak — your future self will high-five you.',
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: addHabitDialog,
                      icon: const Icon(LucideIcons.plusCircle, size: 18),
                      label: const Text('Add habit'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      onPressed: showTemplates,
                      icon: const Icon(LucideIcons.layoutTemplate, size: 18),
                      label: const Text('Use templates'),
                    ),
                  ],
                ),
              )
            else ...[
              for (final groupKey in groupKeys) ...[
                groupHeader(groupKey, groups[groupKey]!.length),
                for (final h in groups[groupKey]!)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: HabitListTile(
                      title: h.title,
                      archived: h.archived,
                      completed: h.isCompletedForDayKey(key),
                      subtitle: 'Streak: ${currentStreak(h)}  •  Last 7 days: ${completedLastNDays(h, 7)}/7',
                      onTap: () => showHabitDetailsPanel(context, habit: h),
                      onToggleComplete: (h.archived || h.isCompletedForDayKey(key))
                          ? null
                          : () => ref.read(userProvider.notifier).toggleHabitCompletion(h.id, day: day),
                      onArchive: h.archived ? null : () => ref.read(userProvider.notifier).archiveHabit(h.id, archived: true),
                      onUnarchive: h.archived ? () => ref.read(userProvider.notifier).archiveHabit(h.id, archived: false) : null,
                      onDelete: () => ref.read(userProvider.notifier).deleteHabit(h.id),
                    ),
                  ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
