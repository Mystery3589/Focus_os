import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../models/habit.dart';
import '../providers/user_provider.dart';
import '../services/habit_export_service.dart';
import 'app_toast.dart';
import 'cyber_card.dart';

Future<void> showHabitDetailsPanel(
  BuildContext context, {
  required Habit habit,
}) async {
  final media = MediaQuery.of(context);
  final wide = media.size.width >= 720;

  if (wide) {
    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) {
        final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
        final maxH = (availableH * 0.90).clamp(420.0, 820.0).toDouble();

        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 620, maxHeight: maxH),
            child: Consumer(
              builder: (context, ref, _) {
                final stats = ref.watch(userProvider);
                final live = stats.habits.cast<Habit?>().firstWhere(
                      (h) => h != null && h.id == habit.id,
                      orElse: () => null,
                    ) ??
                    habit;

                final ns = stats.focus.settings.notifications;

                return _HabitDetailsSurface(
                  habit: live,
                  onClose: () => Navigator.of(dialogContext).pop(),
                  showHandle: false,
                  globalNotificationsEnabled: ns.enabled,
                  globalHabitReminderEnabled: ns.habitReminder,
                  habitReminderHour: ns.habitReminderHour,
                  onAddTag: (t) => ref.read(userProvider.notifier).addHabitTag(live.id, t),
                  onRemoveTag: (t) => ref.read(userProvider.notifier).removeHabitTag(live.id, t),
                  onSetNotes: (v) => ref.read(userProvider.notifier).setHabitNotes(live.id, v),
                  onSetReminder: (v) => ref.read(userProvider.notifier).setHabitReminder(live.id, remind: v),
                );
              },
            ),
          ),
        );
      },
    );
    return;
  }

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      return SafeArea(
        top: false,
        child: Consumer(
          builder: (context, ref, _) {
            final stats = ref.watch(userProvider);
            final live = stats.habits.cast<Habit?>().firstWhere(
                  (h) => h != null && h.id == habit.id,
                  orElse: () => null,
                ) ??
                habit;

            final ns = stats.focus.settings.notifications;

            return _HabitDetailsSurface(
              habit: live,
              onClose: () => Navigator.of(sheetContext).pop(),
              showHandle: true,
              globalNotificationsEnabled: ns.enabled,
              globalHabitReminderEnabled: ns.habitReminder,
              habitReminderHour: ns.habitReminderHour,
              onAddTag: (t) => ref.read(userProvider.notifier).addHabitTag(live.id, t),
              onRemoveTag: (t) => ref.read(userProvider.notifier).removeHabitTag(live.id, t),
              onSetNotes: (v) => ref.read(userProvider.notifier).setHabitNotes(live.id, v),
              onSetReminder: (v) => ref.read(userProvider.notifier).setHabitReminder(live.id, remind: v),
            );
          },
        ),
      );
    },
  );
}

class _HabitDetailsSurface extends StatelessWidget {
  final Habit habit;
  final VoidCallback onClose;
  final bool showHandle;
  final bool globalNotificationsEnabled;
  final bool globalHabitReminderEnabled;
  final int habitReminderHour;
  final void Function(String tag) onAddTag;
  final void Function(String tag) onRemoveTag;
  final void Function(String? notes) onSetNotes;
  final void Function(bool remind) onSetReminder;

  const _HabitDetailsSurface({
    required this.habit,
    required this.onClose,
    required this.showHandle,
    required this.globalNotificationsEnabled,
    required this.globalHabitReminderEnabled,
    required this.habitReminderHour,
    required this.onAddTag,
    required this.onRemoveTag,
    required this.onSetNotes,
    required this.onSetReminder,
  });

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);

  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  String _fmtShortDate(DateTime d) {
    final dd = d.day.toString().padLeft(2, '0');
    final mm = d.month.toString().padLeft(2, '0');
    return '${d.year}-$mm-$dd';
  }

  int _currentStreak(Set<int> completed) {
    var streak = 0;
    var d = _dayStart(DateTime.now());
    while (completed.contains(_dayKey(d))) {
      streak++;
      d = d.subtract(const Duration(days: 1));
    }
    return streak;
  }

  int _completedInLastNDays(Set<int> completed, int n) {
    var count = 0;
    var d = _dayStart(DateTime.now());
    for (var i = 0; i < n; i++) {
      if (completed.contains(_dayKey(d))) count++;
      d = d.subtract(const Duration(days: 1));
    }
    return count;
  }

  String _coachTip({
    required int streak,
    required int last7,
    required ({int weekday, int count})? best,
    required String? userNotes,
  }) {
    final notes = (userNotes ?? '').trim();
    final hasNotes = notes.isNotEmpty;

    if (streak == 0) {
      return hasNotes
          ? 'Start today. Keep it tiny: do the smallest possible version of this habit, and use your notes as the plan.'
          : 'Start today. Keep it tiny: pick the smallest possible version (2 minutes is fine) and attach it to a clear cue (after coffee, after shower, etc.).';
    }

    if (last7 <= 2) {
      return hasNotes
          ? 'You’re rebuilding momentum. Lower the “activation energy” and follow your notes. Aim for consistency over intensity this week.'
          : 'You’re rebuilding momentum. Lower the “activation energy”: make it easier, pick a fixed cue, and just show up 3× this week.';
    }

    if (last7 >= 6) {
      final bestTxt = best == null ? '' : ' Your best day is ${_weekdayLabel(best.weekday)} — protect that slot.';
      return hasNotes
          ? 'You’re on a strong roll. Keep the same cue and make it boringly consistent.$bestTxt'
          : 'You’re on a strong roll. Keep the same cue and make it boringly consistent.$bestTxt';
    }

    final bestTxt = best == null ? '' : ' You tend to win on ${_weekdayLabel(best.weekday)} — plan around it.';
    return hasNotes
        ? 'Solid progress. Focus on a repeatable cue and use your notes as the default plan.$bestTxt'
        : 'Solid progress. Pick one repeatable cue and aim for 4–5 days this week.$bestTxt';
  }

  ({int weekday, int count})? _bestWeekday(Set<int> completed, {required int lookbackDays}) {
    if (completed.isEmpty) return null;

    final now = _dayStart(DateTime.now());
    final start = now.subtract(Duration(days: lookbackDays - 1));

    final counts = List<int>.filled(7, 0);
    for (final k in completed) {
      if (k <= 0) continue;
      final y = k ~/ 10000;
      final m = (k % 10000) ~/ 100;
      final d = k % 100;
      final dt = DateTime(y, m, d);
      if (dt.isBefore(start) || dt.isAfter(now)) continue;
      counts[dt.weekday - 1] += 1; // 0..6 for Mon..Sun
    }

    var bestIdx = -1;
    var best = 0;
    for (var i = 0; i < 7; i++) {
      final c = counts[i];
      if (c > best) {
        best = c;
        bestIdx = i;
      }
    }

    if (bestIdx < 0 || best <= 0) return null;
    return (weekday: bestIdx + 1, count: best);
  }

  String _weekdayLabel(int weekday) {
    return switch (weekday) {
      DateTime.monday => 'Mon',
      DateTime.tuesday => 'Tue',
      DateTime.wednesday => 'Wed',
      DateTime.thursday => 'Thu',
      DateTime.friday => 'Fri',
      DateTime.saturday => 'Sat',
      DateTime.sunday => 'Sun',
      _ => '—',
    };
  }

  Future<void> _promptAddTag(BuildContext context) async {
    final controller = TextEditingController();
    final tag = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          title: const Text('Add tag', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(color: AppTheme.textPrimary),
            decoration: const InputDecoration(
              hintText: 'e.g. Health, Morning, Work',
              hintStyle: TextStyle(color: AppTheme.textSecondary),
            ),
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => Navigator.of(context).pop(controller.text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(context).pop(controller.text),
              child: const Text('Add'),
            ),
          ],
        );
      },
    );

    final cleaned = (tag ?? '').trim();
    if (cleaned.isEmpty) return;
    onAddTag(cleaned);
  }

  @override
  Widget build(BuildContext context) {
    final completed = habit.completedDays.toSet();

    Future<void> copyToClipboard(String text, {required String toast}) async {
      await Clipboard.setData(ClipboardData(text: text));
      if (!context.mounted) return;
      AppToast.show(context, message: toast, duration: const Duration(seconds: 2));
    }

    Future<void> copySummary() async {
      final text = HabitExportService.buildSummary(habit);
      await copyToClipboard(text, toast: 'Habit summary copied to clipboard.');
    }

    Future<void> copyCsv() async {
      final csv = HabitExportService.buildCsv(habit);
      await copyToClipboard(csv, toast: 'Habit CSV copied to clipboard.');
    }

    final streak = _currentStreak(completed);
    final last7 = _completedInLastNDays(completed, 7);
    final last30 = _completedInLastNDays(completed, 30);
    final best = _bestWeekday(completed, lookbackDays: 90);

    final coachTip = _coachTip(
      streak: streak,
      last7: last7,
      best: best,
      userNotes: habit.notes,
    );

    final hour = habitReminderHour.clamp(0, 23);
    final timeLabel = '${hour.toString().padLeft(2, '0')}:00';

    String reminderSubtitle() {
      if (!globalNotificationsEnabled) {
        return 'Global notifications are disabled. Enable them in Settings → Focus defaults.';
      }
      if (!globalHabitReminderEnabled) {
        return 'Habit reminders are disabled globally. Enable them in Settings → Focus defaults.';
      }
      return 'Daily at $timeLabel.';
    }

    final media = MediaQuery.of(context);
    final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
    final maxBodyH = (availableH * 0.74).clamp(280.0, 740.0).toDouble();

    Widget headerChip(String label, {Color? bg, Color? fg}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: (bg ?? AppTheme.textSecondary.withValues(alpha: 0.12)),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.25)),
        ),
        child: Text(
          label,
          style: TextStyle(color: fg ?? AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w700),
        ),
      );
    }

    final surface = Container(
      decoration: BoxDecoration(
        color: AppTheme.cardBg,
        borderRadius: showHandle ? const BorderRadius.vertical(top: Radius.circular(18)) : BorderRadius.circular(18),
        border: Border.all(color: AppTheme.borderColor),
      ),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showHandle) ...[
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: AppTheme.borderColor,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              const Icon(LucideIcons.activity, color: AppTheme.primary, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  habit.title,
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (habit.archived) ...[
                const SizedBox(width: 10),
                headerChip('Archived'),
              ],
              const SizedBox(width: 8),
              PopupMenuButton<String>(
                tooltip: 'Export',
                color: AppTheme.cardBg,
                icon: const Icon(LucideIcons.share2, color: AppTheme.textSecondary, size: 18),
                onSelected: (v) async {
                  if (v == 'summary') await copySummary();
                  if (v == 'csv') await copyCsv();
                },
                itemBuilder: (context) {
                  return const [
                    PopupMenuItem(value: 'summary', child: Text('Copy summary')),
                    PopupMenuItem(value: 'csv', child: Text('Copy CSV')),
                  ];
                },
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: onClose,
                icon: const Icon(LucideIcons.x, color: AppTheme.textSecondary, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: maxBodyH),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: _KpiCard(label: 'Streak', value: streak.toString(), hint: 'Consecutive days completed')),
                      const SizedBox(width: 12),
                      Expanded(child: _KpiCard(label: 'Last 30 days', value: '$last30/30', hint: 'Completion count in the last 30 days')),
                    ],
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.tag, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Tags',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () => _promptAddTag(context),
                              icon: const Icon(LucideIcons.plus, size: 16, color: AppTheme.textSecondary),
                              label: const Text('Add', style: TextStyle(color: AppTheme.textSecondary)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (habit.tags.isEmpty)
                          Text(
                            'No tags yet. Add one to group habits in the tracker.',
                            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                          )
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final t in habit.tags)
                                InputChip(
                                  label: Text(
                                    t,
                                    style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                                  ),
                                  backgroundColor: AppTheme.background.withValues(alpha: 0.55),
                                  side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.45)),
                                  deleteIcon: const Icon(LucideIcons.x, size: 16, color: AppTheme.textSecondary),
                                  onDeleted: () => onRemoveTag(t),
                                ),
                            ],
                          ),
                        const SizedBox(height: 8),
                        Text(
                          'Tip: the first tag becomes the group header.',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85), fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.bell, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Reminders',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          value: habit.remind,
                          onChanged: habit.archived ? null : (v) => onSetReminder(v),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Remind me',
                            style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          subtitle: Text(
                            reminderSubtitle(),
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.share2, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Export',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Copy a quick summary or export your completion history as CSV (for spreadsheets).',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            OutlinedButton.icon(
                              onPressed: copySummary,
                              icon: const Icon(LucideIcons.copy, size: 18),
                              label: const Text('Copy summary'),
                            ),
                            OutlinedButton.icon(
                              onPressed: copyCsv,
                              icon: const Icon(LucideIcons.table, size: 18),
                              label: const Text('Copy CSV'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(LucideIcons.sparkles, color: AppTheme.primary, size: 18),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Coach tip',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            headerChip(
                              '$last7/7 last 7 days',
                              bg: AppTheme.textSecondary.withValues(alpha: 0.12),
                              fg: AppTheme.textSecondary,
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          coachTip,
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.98), height: 1.35),
                        ),
                        const SizedBox(height: 12),
                        _HabitNotesEditor(
                          value: habit.notes,
                          onSave: (v) => onSetNotes(v),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  CyberCard(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(
                              child: Text(
                                'Last 30 days',
                                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                              ),
                            ),
                            if (best != null)
                              headerChip('Best: ${_weekdayLabel(best.weekday)} (${best.count})', bg: AppTheme.primary.withValues(alpha: 0.12), fg: AppTheme.primary),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _HabitHeatmap30d(
                          completedDayKeys: completed,
                          fmtDate: _fmtShortDate,
                          dayStart: _dayStart,
                          dayKey: _dayKey,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Tip: Tap a cell to see the date. Green means completed.',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85), fontSize: 11.5),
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
    );

    // Provide a slightly inset look for dialogs.
    if (!showHandle) {
      return Container(
        decoration: BoxDecoration(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.14),
              blurRadius: 22,
              offset: const Offset(0, 10),
            )
          ],
        ),
        child: surface,
      );
    }

    return surface;
  }
}

class _KpiCard extends StatelessWidget {
  final String label;
  final String value;
  final String? hint;

  const _KpiCard({
    required this.label,
    required this.value,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              color: AppTheme.textSecondary.withValues(alpha: 0.9),
              fontSize: 11,
              letterSpacing: 0.8,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w900),
          ),
          if (hint != null) ...[
            const SizedBox(height: 4),
            Text(
              hint!,
              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.9), fontSize: 11.5),
            ),
          ]
        ],
      ),
    );
  }
}

class _HabitHeatmap30d extends StatelessWidget {
  final Set<int> completedDayKeys;
  final String Function(DateTime d) fmtDate;
  final DateTime Function(DateTime d) dayStart;
  final int Function(DateTime d) dayKey;

  const _HabitHeatmap30d({
    required this.completedDayKeys,
    required this.fmtDate,
    required this.dayStart,
    required this.dayKey,
  });

  @override
  Widget build(BuildContext context) {
    final compact = Theme.of(context).extension<AppUiDensity>()?.compact ?? false;
    final cell = compact ? 14.0 : 16.0;
    final gap = compact ? 5.0 : 6.0;

    final today = dayStart(DateTime.now());
    final start30 = today.subtract(const Duration(days: 29));

    // Start grid on Monday for a tidy calendar-like look.
    final gridStart = start30.subtract(Duration(days: start30.weekday - DateTime.monday));

    // End grid on Sunday so rows are full.
    final gridEnd = today.add(Duration(days: DateTime.sunday - today.weekday));

    final totalDays = gridEnd.difference(gridStart).inDays + 1;
    final days = List<DateTime>.generate(totalDays, (i) => gridStart.add(Duration(days: i)));
    final weeks = (days.length / 7).ceil();

    final completedLast30 = (() {
      var count = 0;
      for (var i = 0; i < 30; i++) {
        final d = today.subtract(Duration(days: i));
        if (completedDayKeys.contains(dayKey(d))) count++;
      }
      return count;
    })();

    final weekdayHeader = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (final w in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          SizedBox(
            width: cell,
            child: Center(
              child: Text(
                w,
                style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.9), fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          )
      ],
    );

    Widget buildCell(DateTime d) {
      final k = dayKey(d);
      final inRange = !d.isBefore(start30) && !d.isAfter(today);
      final done = completedDayKeys.contains(k);

      final bg = !inRange
          ? Colors.transparent
          : (done ? AppTheme.primary.withValues(alpha: 0.92) : AppTheme.background.withValues(alpha: 0.65));

      final border = !inRange
          ? AppTheme.borderColor.withValues(alpha: 0.22)
          : (done ? AppTheme.primary.withValues(alpha: 0.55) : AppTheme.borderColor.withValues(alpha: 0.45));

      final date = fmtDate(d);
      final label = inRange ? (done ? '$date — completed' : '$date — not completed') : '$date — outside range';

      return Tooltip(
        message: label,
        child: Semantics(
          label: label,
          child: Container(
            width: cell,
            height: cell,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: border, width: 1),
            ),
          ),
        ),
      );
    }

    return Semantics(
      label: 'Last 30 days completion heatmap: $completedLast30 of 30 days completed.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          weekdayHeader,
          SizedBox(height: gap),
          for (var row = 0; row < weeks; row++) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var col = 0; col < 7; col++)
                  buildCell(days[(row * 7) + col]),
              ],
            ),
            if (row != weeks - 1) SizedBox(height: gap),
          ],
        ],
      ),
    );
  }
}

class _HabitNotesEditor extends StatefulWidget {
  final String? value;
  final void Function(String? value) onSave;

  const _HabitNotesEditor({
    required this.value,
    required this.onSave,
  });

  @override
  State<_HabitNotesEditor> createState() => _HabitNotesEditorState();
}

class _HabitNotesEditorState extends State<_HabitNotesEditor> {
  late final TextEditingController _controller;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value ?? '');
  }

  @override
  void didUpdateWidget(covariant _HabitNotesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_dirty) return;
    final next = widget.value ?? '';
    if (_controller.text != next) {
      _controller.text = next;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final cleaned = _controller.text.trim();
    widget.onSave(cleaned.isEmpty ? null : cleaned);
    setState(() => _dirty = false);
    AppToast.show(context, message: 'Habit notes saved.');
  }

  void _clear() {
    _controller.text = '';
    setState(() => _dirty = true);
  }

  @override
  Widget build(BuildContext context) {
    final existing = (widget.value ?? '').trim();
    final current = _controller.text.trim();
    final changed = current != existing;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Notes (optional)', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        const SizedBox(height: 6),
        TextField(
          controller: _controller,
          style: const TextStyle(color: AppTheme.textPrimary),
          maxLines: 4,
          decoration: const InputDecoration(
            filled: true,
            fillColor: AppTheme.background,
            border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
            hintText: 'Why this matters, when/where you do it, your fallback plan…',
            hintStyle: TextStyle(color: AppTheme.textSecondary),
          ),
          onChanged: (_) => setState(() => _dirty = true),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            TextButton(
              onPressed: (widget.value == null || widget.value!.trim().isEmpty) && _controller.text.trim().isEmpty ? null : _clear,
              child: const Text('Clear', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            const Spacer(),
            ElevatedButton(
              onPressed: changed ? _save : null,
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Colors.black),
              child: const Text('Save'),
            ),
          ],
        ),
      ],
    );
  }
}
