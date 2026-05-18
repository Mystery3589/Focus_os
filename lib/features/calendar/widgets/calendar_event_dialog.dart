import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../../config/theme.dart';
import '../../../shared/models/user_event.dart';
import '../../../shared/providers/user_provider.dart';
import '../../../shared/widgets/cyber_button.dart';
import '../../../shared/widgets/hairline_gradient_divider.dart';
import '../../../shared/widgets/premium_chip.dart';

Future<void> showCalendarEventDialog(
  BuildContext context,
  WidgetRef ref, {
  required DateTime initialDay,
  UserEvent? existing,
}) async {
  final rootContext = context;

  final titleController = TextEditingController(text: existing?.title ?? '');
  final notesController = TextEditingController(text: existing?.notes ?? '');

  final now = DateTime.now();

  DateTime day = DateTime(initialDay.year, initialDay.month, initialDay.day);
  TimeOfDay time = TimeOfDay(hour: now.hour, minute: (now.minute ~/ 5) * 5);

  bool allDay = existing?.allDay ?? true;
  bool remind = existing?.remind ?? false;
  int remindMinutesBefore = existing?.remindMinutesBefore ?? 0;
  int? allDayReminderMinutesSinceMidnight = existing?.allDayReminderMinutesSinceMidnight;
  UserEventFrequency frequency = existing?.frequency ?? UserEventFrequency.none;

  _RepeatEndMode repeatEndMode = _RepeatEndMode.never;
  int repeatEndCount = max(1, existing?.repeatEndCount ?? 10);
  final repeatEndAtMs = existing?.repeatEndAtMs;
  DateTime? repeatEndDay = repeatEndAtMs == null ? null : DateTime.fromMillisecondsSinceEpoch(repeatEndAtMs);
  if (repeatEndDay != null) {
    repeatEndDay = DateTime(repeatEndDay.year, repeatEndDay.month, repeatEndDay.day);
  }

  if (frequency != UserEventFrequency.none) {
    if (existing?.repeatEndCount != null) {
      repeatEndMode = _RepeatEndMode.afterCount;
    } else if (existing?.repeatEndAtMs != null) {
      repeatEndMode = _RepeatEndMode.onDate;
    }
  }

  if (existing != null) {
    final startAt = DateTime.fromMillisecondsSinceEpoch(existing.startAtMs);
    day = DateTime(startAt.year, startAt.month, startAt.day);
    time = TimeOfDay(hour: startAt.hour, minute: startAt.minute);
  }

  final scrollController = ScrollController();
  bool showValidationErrors = false;

  await showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final media = MediaQuery.of(context);
        final notifications = ref.read(userProvider).focus.settings.notifications;

        final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
        final dialogMaxH = (availableH * 0.88).clamp(380.0, 820.0).toDouble();

        final trimmedTitle = titleController.text.trim();
        final titleError = trimmedTitle.isEmpty ? 'Title is required' : null;
        final canSave = titleError == null;
        final isEdit = existing != null;

        String formatDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

        String formatTime(int hour, int minute) {
          return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
        }

        String formatDateTime(DateTime dt) {
          return '${formatDate(dt)} ${formatTime(dt.hour, dt.minute)}';
        }

        Widget sectionLabel(String text) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 8.0),
            child: Text(
              text,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          );
        }

        InputDecoration fieldDecoration(String label, {String? hint, String? errorText}) {
          return InputDecoration(
            labelText: label,
            hintText: hint,
            errorText: errorText,
            labelStyle: const TextStyle(color: AppTheme.textSecondary),
            hintStyle: const TextStyle(color: AppTheme.textSecondary),
            filled: true,
            fillColor: AppTheme.background,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppTheme.borderColor),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: AppTheme.primary),
            ),
          );
        }

        DateTime? computeNextReminderPreview() {
          if (!remind) return null;

          final startAt = allDay
              ? DateTime(day.year, day.month, day.day)
              : DateTime(day.year, day.month, day.day, time.hour, time.minute);

          final tmp = UserEvent(
            id: existing?.id ?? 'preview',
            title: trimmedTitle.isEmpty ? 'Event' : trimmedTitle,
            notes: null,
            startAtMs: startAt.millisecondsSinceEpoch,
            allDay: allDay,
            remind: true,
            remindMinutesBefore: remindMinutesBefore,
            allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
            frequency: frequency,
            repeatEndCount: (frequency == UserEventFrequency.none)
                ? null
                : (repeatEndMode == _RepeatEndMode.afterCount ? repeatEndCount : null),
            repeatEndAtMs: (frequency == UserEventFrequency.none)
                ? null
                : (repeatEndMode == _RepeatEndMode.onDate ? repeatEndDay?.millisecondsSinceEpoch : null),
          );

          final nextOcc = tmp.nextOccurrenceStartAt(DateTime.now());
          if (nextOcc == null) return null;

          DateTime base;
          if (tmp.allDay) {
            final mins = tmp.allDayReminderMinutesSinceMidnight;
            if (mins != null) {
              base = DateTime(nextOcc.year, nextOcc.month, nextOcc.day, mins ~/ 60, mins % 60);
            } else {
              base = DateTime(
                nextOcc.year,
                nextOcc.month,
                nextOcc.day,
                notifications.eventReminderHour.clamp(0, 23),
                0,
              );
            }
          } else {
            base = nextOcc;
          }

          return base.subtract(Duration(minutes: remindMinutesBefore.clamp(0, 7 * 24 * 60)));
        }

        String minutesLabel(int minutes) {
          if (minutes <= 0) return 'At time';
          if (minutes < 60) return '${minutes}m before';
          if (minutes % 60 == 0 && minutes < 24 * 60) return '${minutes ~/ 60}h before';
          if (minutes % (24 * 60) == 0) return '${minutes ~/ (24 * 60)}d before';
          final h = minutes / 60.0;
          return '${h.toStringAsFixed(1)}h before';
        }

        const quickOffsets = <int>[0, 5, 10, 15, 30, 60, 120, 1440];

        final perEventAllDayTimeEnabled = allDay && (allDayReminderMinutesSinceMidnight != null);
        final notificationsOk = notifications.enabled && notifications.eventReminder;

        Future<void> pickDay() async {
          final picked = await showDatePicker(
            context: context,
            initialDate: day,
            firstDate: DateTime(2020),
            lastDate: DateTime(2100),
          );
          if (picked == null) return;
          setState(() => day = DateTime(picked.year, picked.month, picked.day));
        }

        Future<void> pickTime() async {
          final picked = await showTimePicker(context: context, initialTime: time);
          if (picked == null) return;
          setState(() => time = picked);
        }

        Future<void> pickRepeatEndDay() async {
          final initial = repeatEndDay ?? day;
          final picked = await showDatePicker(
            context: context,
            initialDate: initial,
            firstDate: day,
            lastDate: DateTime(2100),
          );
          if (picked == null) return;
          setState(() => repeatEndDay = DateTime(picked.year, picked.month, picked.day));
        }

        Future<void> pickAllDayReminderTime() async {
          final cur = allDayReminderMinutesSinceMidnight;
          final initialTime = cur == null
              ? TimeOfDay(hour: notifications.eventReminderHour.clamp(0, 23), minute: 0)
              : TimeOfDay(hour: cur ~/ 60, minute: cur % 60);

          final picked = await showTimePicker(context: context, initialTime: initialTime);
          if (picked == null) return;
          setState(() {
            allDayReminderMinutesSinceMidnight = picked.hour * 60 + picked.minute;
          });
        }

        final preview = computeNextReminderPreview();

        void handleFrequencyChanged(UserEventFrequency? v) {
          setState(() {
            frequency = v ?? UserEventFrequency.none;
            if (frequency == UserEventFrequency.none) {
              repeatEndMode = _RepeatEndMode.never;
              repeatEndDay = null;
            }
          });
        }

        return AnimatedPadding(
          padding: media.viewInsets + const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 560, maxHeight: dialogMaxH),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.max,
                  children: [
                    // Header
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEdit ? 'Edit Event' : 'Add Event',
                                  style: const TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  formatDate(day),
                                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.x, size: 18, color: AppTheme.textSecondary),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                    const HairlineGradientDivider(),

                    // Body
                    Flexible(
                      child: Scrollbar(
                        controller: scrollController,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: scrollController,
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              sectionLabel('Title'),
                              TextField(
                                controller: titleController,
                                style: const TextStyle(color: AppTheme.textPrimary),
                                onChanged: (_) {
                                  if (showValidationErrors) setState(() {});
                                },
                                decoration: fieldDecoration(
                                  'Title',
                                  errorText: showValidationErrors ? titleError : null,
                                ),
                              ),
                              const SizedBox(height: 14),

                              sectionLabel('Notes (optional)'),
                              TextField(
                                controller: notesController,
                                style: const TextStyle(color: AppTheme.textPrimary),
                                maxLines: 3,
                                decoration: fieldDecoration('Notes'),
                              ),
                              const SizedBox(height: 16),

                              sectionLabel('When'),
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  final isNarrow = constraints.maxWidth < 520;

                                  final dateBtn = OutlinedButton.icon(
                                    onPressed: pickDay,
                                    icon: const Icon(LucideIcons.calendar, size: 16),
                                    label: Text(formatDate(day)),
                                  );

                                  final timeBtn = OutlinedButton.icon(
                                    onPressed: allDay ? null : pickTime,
                                    icon: const Icon(LucideIcons.clock, size: 16),
                                    label: Text(allDay ? 'All day' : time.format(context)),
                                  );

                                  if (isNarrow) {
                                    return Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        dateBtn,
                                        const SizedBox(height: 10),
                                        timeBtn,
                                      ],
                                    );
                                  }

                                  return Row(
                                    children: [
                                      Expanded(child: dateBtn),
                                      const SizedBox(width: 12),
                                      Expanded(child: timeBtn),
                                    ],
                                  );
                                },
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile(
                                value: allDay,
                                onChanged: (v) {
                                  setState(() {
                                    allDay = v;
                                    if (!allDay) {
                                      allDayReminderMinutesSinceMidnight = null;
                                    }
                                  });
                                },
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'All-day',
                                  style: TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),

                              const SizedBox(height: 12),
                              sectionLabel('Repeat'),
                              DropdownButtonFormField<UserEventFrequency>(
                                initialValue: frequency,
                                dropdownColor: AppTheme.background,
                                decoration: fieldDecoration('Frequency'),
                                style: const TextStyle(color: AppTheme.textPrimary),
                                items: const [
                                  DropdownMenuItem(value: UserEventFrequency.none, child: Text('Never')),
                                  DropdownMenuItem(value: UserEventFrequency.daily, child: Text('Daily')),
                                  DropdownMenuItem(value: UserEventFrequency.weekly, child: Text('Weekly')),
                                  DropdownMenuItem(value: UserEventFrequency.monthly, child: Text('Monthly')),
                                  DropdownMenuItem(value: UserEventFrequency.yearly, child: Text('Yearly')),
                                ],
                                onChanged: handleFrequencyChanged,
                              ),

                              if (frequency != UserEventFrequency.none) ...[
                                const SizedBox(height: 12),
                                sectionLabel('Ends'),
                                LayoutBuilder(
                                  builder: (context, constraints) {
                                    final isNarrow = constraints.maxWidth < 520;

                                    final endsDropdown = DropdownButtonFormField<_RepeatEndMode>(
                                      initialValue: repeatEndMode,
                                      dropdownColor: AppTheme.background,
                                      decoration: fieldDecoration('Ends'),
                                      style: const TextStyle(color: AppTheme.textPrimary),
                                      items: const [
                                        DropdownMenuItem(value: _RepeatEndMode.never, child: Text('Never')),
                                        DropdownMenuItem(value: _RepeatEndMode.onDate, child: Text('On date')),
                                        DropdownMenuItem(value: _RepeatEndMode.afterCount, child: Text('After N times')),
                                      ],
                                      onChanged: (v) {
                                        setState(() {
                                          repeatEndMode = v ?? _RepeatEndMode.never;
                                          if (repeatEndMode != _RepeatEndMode.onDate) {
                                            repeatEndDay = null;
                                          }
                                        });
                                      },
                                    );

                                    final dateBtn = OutlinedButton.icon(
                                      onPressed: pickRepeatEndDay,
                                      icon: const Icon(LucideIcons.calendar, size: 16),
                                      label: Text(repeatEndDay == null ? 'Pick date' : formatDate(repeatEndDay!)),
                                    );

                                    if (repeatEndMode != _RepeatEndMode.onDate) {
                                      return endsDropdown;
                                    }

                                    if (isNarrow) {
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          endsDropdown,
                                          const SizedBox(height: 10),
                                          dateBtn,
                                        ],
                                      );
                                    }

                                    return Row(
                                      children: [
                                        Expanded(child: endsDropdown),
                                        const SizedBox(width: 12),
                                        Expanded(child: dateBtn),
                                      ],
                                    );
                                  },
                                ),
                                if (repeatEndMode == _RepeatEndMode.afterCount) ...[
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      const Text('N', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Slider(
                                          value: repeatEndCount.toDouble(),
                                          min: 1,
                                          max: 100,
                                          divisions: 99,
                                          label: '$repeatEndCount',
                                          onChanged: (v) => setState(() => repeatEndCount = v.round().clamp(1, 100)),
                                          activeColor: AppTheme.primary,
                                          inactiveColor: AppTheme.borderColor,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      SizedBox(
                                        width: 44,
                                        child: Text(
                                          '$repeatEndCount',
                                          textAlign: TextAlign.right,
                                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],

                              const SizedBox(height: 16),
                              sectionLabel('Reminders'),
                              SwitchListTile(
                                value: remind,
                                onChanged: (v) => setState(() => remind = v),
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                title: const Text(
                                  'Remind me',
                                  style: TextStyle(
                                    color: AppTheme.textPrimary,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                subtitle: const Text(
                                  'Requires Notifications + Event reminders enabled.',
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                ),
                              ),
                              if (remind) ...[
                                if (!notificationsOk)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: Container(
                                      padding: const EdgeInsets.all(10),
                                      decoration: BoxDecoration(
                                        color: AppTheme.background.withValues(alpha: 0.35),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: Colors.amberAccent.withValues(alpha: 0.5)),
                                      ),
                                      child: const Text(
                                        'Reminders are disabled in Settings. You can still configure this event, but no notification will be scheduled until enabled.',
                                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.3),
                                      ),
                                    ),
                                  ),

                                sectionLabel('Reminder offset'),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    // Quick presets
                                    for (final m in quickOffsets)
                                      PremiumChoiceChip(
                                        selected: remindMinutesBefore == m,
                                        label: minutesLabel(m),
                                        onSelected: (_) => setState(() => remindMinutesBefore = m),
                                      ),

                                    // Preserve visibility when editing an event with a non-quick offset.
                                    if (!quickOffsets.contains(remindMinutesBefore))
                                      PremiumChoiceChip(
                                        selected: true,
                                        label: minutesLabel(remindMinutesBefore),
                                        onSelected: (_) {},
                                        tooltip: 'Current offset',
                                      ),

                                    CyberButton(
                                      text: 'Custom…',
                                      variant: CyberButtonVariant.outline,
                                      onPressed: () async {
                                        final picked = await _showAdvancedCustomOffsetPicker(
                                          context,
                                          initialMinutes: remindMinutesBefore,
                                        );
                                        if (picked == null) return;
                                        setState(() => remindMinutesBefore = picked);
                                      },
                                    ),
                                  ],
                                ),

                                if (allDay) ...[
                                  const SizedBox(height: 12),
                                  sectionLabel('All-day reminder time'),
                                  LayoutBuilder(
                                    builder: (context, constraints) {
                                      final isNarrow = constraints.maxWidth < 520;

                                      final timeBtn = OutlinedButton.icon(
                                        onPressed: perEventAllDayTimeEnabled ? pickAllDayReminderTime : null,
                                        icon: const Icon(LucideIcons.alarmClock, size: 16),
                                        label: Text(
                                          perEventAllDayTimeEnabled
                                              ? formatTime(
                                                  allDayReminderMinutesSinceMidnight! ~/ 60,
                                                  allDayReminderMinutesSinceMidnight! % 60,
                                                )
                                              : 'Global (${notifications.eventReminderHour.toString().padLeft(2, '0')}:00)',
                                        ),
                                      );

                                      final toggle = SwitchListTile(
                                        value: perEventAllDayTimeEnabled,
                                        onChanged: (v) {
                                          setState(() {
                                            if (v) {
                                              allDayReminderMinutesSinceMidnight = notifications.eventReminderHour.clamp(0, 23) * 60;
                                            } else {
                                              allDayReminderMinutesSinceMidnight = null;
                                            }
                                          });
                                        },
                                        dense: true,
                                        contentPadding: EdgeInsets.zero,
                                        title: const Text(
                                          'Per-event time',
                                          style: TextStyle(
                                            color: AppTheme.textPrimary,
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        subtitle: Text(
                                          perEventAllDayTimeEnabled
                                              ? 'Choose a time for this event.'
                                              : 'Uses the global reminder hour.',
                                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                        ),
                                      );

                                      if (isNarrow) {
                                        return Column(
                                          crossAxisAlignment: CrossAxisAlignment.stretch,
                                          children: [
                                            toggle,
                                            const SizedBox(height: 8),
                                            timeBtn,
                                          ],
                                        );
                                      }

                                      return Row(
                                        children: [
                                          Expanded(child: timeBtn),
                                          const SizedBox(width: 12),
                                          Expanded(child: toggle),
                                        ],
                                      );
                                    },
                                  ),
                                ],

                                if (preview != null) ...[
                                  const SizedBox(height: 10),
                                  Text(
                                    preview.isBefore(DateTime.now())
                                        ? 'Next reminder time is in the past (won\'t schedule): ${formatDateTime(preview)}'
                                        : 'Next reminder: ${formatDateTime(preview)}',
                                    style: TextStyle(
                                      color: preview.isBefore(DateTime.now()) ? Colors.amberAccent : AppTheme.textSecondary,
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),

                    const HairlineGradientDivider(),

                    // Footer
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          if (isEdit)
                            TextButton(
                              onPressed: () async {
                                final confirmed = await _confirmDelete(context);
                                if (confirmed != true) return;
                                ref.read(userProvider.notifier).deleteUserEvent(existing.id);
                                if (rootContext.mounted) Navigator.pop(context);
                              },
                              child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
                            )
                          else
                            CyberButton(
                              text: 'Cancel',
                              variant: CyberButtonVariant.ghost,
                              onPressed: () => Navigator.pop(context),
                            ),

                          const Spacer(),

                          if (isEdit)
                            CyberButton(
                              text: 'Cancel',
                              variant: CyberButtonVariant.ghost,
                              onPressed: () => Navigator.pop(context),
                            ),

                          const SizedBox(width: 10),

                          SizedBox(
                            width: 190,
                            child: CyberButton(
                              text: isEdit ? 'Save' : 'Add',
                              variant: CyberButtonVariant.primary,
                              onPressed: !canSave
                                  ? () {
                                      setState(() => showValidationErrors = true);
                                      scrollController.animateTo(
                                        0,
                                        duration: const Duration(milliseconds: 220),
                                        curve: Curves.easeOut,
                                      );
                                    }
                                  : () {
                                      final startAt = allDay
                                          ? DateTime(day.year, day.month, day.day)
                                          : DateTime(day.year, day.month, day.day, time.hour, time.minute);

                                      int? endCount;
                                      int? endAtMs;

                                      if (frequency != UserEventFrequency.none) {
                                        if (repeatEndMode == _RepeatEndMode.afterCount) {
                                          endCount = repeatEndCount;

                                          // Best-effort derive an end day to keep calendar day rendering stable.
                                          final probe = UserEvent(
                                            id: 'probe',
                                            title: trimmedTitle,
                                            notes: null,
                                            startAtMs: startAt.millisecondsSinceEpoch,
                                            allDay: allDay,
                                            remind: remind,
                                            remindMinutesBefore: remindMinutesBefore,
                                            allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
                                            frequency: frequency,
                                            repeatEndCount: endCount,
                                          );

                                          final approxDays = switch (frequency) {
                                            UserEventFrequency.daily => (endCount + 2),
                                            UserEventFrequency.weekly => (endCount + 2) * 7,
                                            UserEventFrequency.monthly => (endCount + 2) * 31,
                                            UserEventFrequency.yearly => (endCount + 2) * 366,
                                            UserEventFrequency.none => 0,
                                          };

                                          final occs = probe.occurrencesWithin(
                                            rangeStart: DateTime.fromMillisecondsSinceEpoch(probe.startAtMs),
                                            rangeEnd: DateTime.fromMillisecondsSinceEpoch(probe.startAtMs)
                                                .add(Duration(days: max(approxDays, 10))),
                                            limit: endCount,
                                          );

                                          if (occs.length >= endCount) {
                                            final last = occs[endCount - 1];
                                            endAtMs = DateTime(last.year, last.month, last.day).millisecondsSinceEpoch;
                                          }
                                        } else if (repeatEndMode == _RepeatEndMode.onDate && repeatEndDay != null) {
                                          endAtMs = repeatEndDay!.millisecondsSinceEpoch;
                                        }
                                      }

                                      final event = UserEvent(
                                        id: existing?.id ?? '${DateTime.now().millisecondsSinceEpoch}-${Random().nextInt(9999)}',
                                        title: trimmedTitle,
                                        notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                                        startAtMs: startAt.millisecondsSinceEpoch,
                                        allDay: allDay,
                                        remind: remind,
                                        remindMinutesBefore: remindMinutesBefore,
                                        allDayReminderMinutesSinceMidnight: allDay ? allDayReminderMinutesSinceMidnight : null,
                                        frequency: frequency,
                                        repeatEndCount: (frequency == UserEventFrequency.none) ? null : endCount,
                                        repeatEndAtMs: (frequency == UserEventFrequency.none) ? null : endAtMs,
                                      );

                                      final notifier = ref.read(userProvider.notifier);
                                      if (existing == null) {
                                        notifier.addUserEvent(event);
                                      } else {
                                        notifier.updateUserEvent(event);
                                      }

                                      Navigator.pop(context);
                                    },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  await Future<void>.delayed(const Duration(milliseconds: 250));
  scrollController.dispose();
  titleController.dispose();
  notesController.dispose();
}

enum _RepeatEndMode {
  never,
  onDate,
  afterCount,
}

Future<bool?> _confirmDelete(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (context) {
      return AlertDialog(
        backgroundColor: AppTheme.cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppTheme.borderColor),
        ),
        title: const Text('Delete event?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        content: const Text(
          'This cannot be undone.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      );
    },
  );
}

Future<int?> _showAdvancedCustomOffsetPicker(
  BuildContext context, {
  required int initialMinutes,
}) async {
  int clampMinutes(int minutes) => minutes.clamp(0, 7 * 24 * 60);

  int unitMinutes = 1;
  int value = max(0, initialMinutes);

  // Pick a friendly unit when possible.
  if (value > 0 && value % (24 * 60) == 0) {
    unitMinutes = 24 * 60;
    value = value ~/ (24 * 60);
  } else if (value > 0 && value % 60 == 0) {
    unitMinutes = 60;
    value = value ~/ 60;
  }

  final valueController = TextEditingController(text: value.toString());

  String unitLabel(int unit) {
    switch (unit) {
      case 1:
        return 'Minutes';
      case 60:
        return 'Hours';
      case 1440:
        return 'Days';
      default:
        return 'Minutes';
    }
  }

  String prettyOffsetLabel(int minutes) {
    if (minutes <= 0) return 'At time';
    if (minutes < 60) return '${minutes}m before';
    if (minutes % 60 == 0 && minutes < 24 * 60) return '${minutes ~/ 60}h before';
    if (minutes % (24 * 60) == 0) return '${minutes ~/ (24 * 60)}d before';
    final h = minutes / 60.0;
    return '${h.toStringAsFixed(1)}h before';
  }

  List<int> suggestionsForUnit(int unit) {
    if (unit == 1) return const [0, 5, 10, 15, 30, 45];
    if (unit == 60) return const [1, 2, 3, 6, 12];
    return const [1, 2, 3, 5, 7];
  }

  void normalizeValueForUnit({required int nextUnit}) {
    final curParsed = int.tryParse(valueController.text.trim()) ?? 0;
    final curMinutes = clampMinutes(curParsed * unitMinutes);
    unitMinutes = nextUnit;

    // Keep the same underlying minutes by translating value.
    final translated = (curMinutes / unitMinutes).round();
    valueController.text = translated.clamp(0, 10080).toString();
  }

  final res = await showDialog<int?>(
    context: context,
    builder: (context) {
      return StatefulBuilder(
        builder: (context, setState) {
          final parsed = int.tryParse(valueController.text.trim()) ?? 0;
          final computed = clampMinutes(parsed * unitMinutes);

          void bump(int delta) {
            final next = (parsed + delta).clamp(0, 10080);
            valueController.text = next.toString();
            setState(() {});
          }

          Widget unitChip({required int unit}) {
            return PremiumChoiceChip(
              selected: unitMinutes == unit,
              label: unitLabel(unit),
              onSelected: (_) {
                setState(() {
                  normalizeValueForUnit(nextUnit: unit);
                });
              },
            );
          }

          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Custom reminder',
                                  style: TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Choose how long before the event you want to be notified.',
                                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: const Icon(LucideIcons.x, size: 18, color: AppTheme.textSecondary),
                            onPressed: () => Navigator.pop(context, null),
                          ),
                        ],
                      ),
                    ),
                    const HairlineGradientDivider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Unit',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              unitChip(unit: 1),
                              unitChip(unit: 60),
                              unitChip(unit: 24 * 60),
                            ],
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Value',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              IconButton(
                                tooltip: 'Decrease',
                                onPressed: () => bump(-1),
                                icon: const Icon(LucideIcons.minus, size: 18, color: AppTheme.textSecondary),
                              ),
                              Expanded(
                                child: TextField(
                                  controller: valueController,
                                  keyboardType: TextInputType.number,
                                  style: const TextStyle(color: AppTheme.textPrimary),
                                  decoration: const InputDecoration(
                                    filled: true,
                                    fillColor: AppTheme.background,
                                    border: OutlineInputBorder(borderSide: BorderSide(color: AppTheme.borderColor)),
                                  ),
                                  onChanged: (_) => setState(() {}),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Increase',
                                onPressed: () => bump(1),
                                icon: const Icon(LucideIcons.plus, size: 18, color: AppTheme.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Suggestions',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final s in suggestionsForUnit(unitMinutes))
                                PremiumChoiceChip(
                                  selected: parsed == s,
                                  label: unitMinutes == 1
                                      ? (s == 0 ? 'At time' : '$s')
                                      : '$s',
                                  onSelected: (_) {
                                    setState(() {
                                      valueController.text = s.toString();
                                    });
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Result: ${prettyOffsetLabel(computed)}',
                            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Max is 7 days (10080 minutes).',
                            style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                    const HairlineGradientDivider(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      child: Row(
                        children: [
                          CyberButton(
                            text: 'Cancel',
                            variant: CyberButtonVariant.ghost,
                            onPressed: () => Navigator.pop(context, null),
                          ),
                          const Spacer(),
                          SizedBox(
                            width: 170,
                            child: CyberButton(
                              text: 'Set',
                              variant: CyberButtonVariant.primary,
                              onPressed: () => Navigator.pop(context, computed),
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
        },
      );
    },
  );

  valueController.dispose();
  return res;
}
