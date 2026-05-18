// ignore_for_file: deprecated_member_use

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/workout.dart';
import '../../shared/providers/user_provider.dart';
import '../../shared/services/workout_plan_service.dart';
import '../../shared/widgets/app_toast.dart';
import '../../shared/widgets/ai_inbox_bell_action.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/widgets/cyber_card.dart';
import '../../shared/widgets/page_container.dart';
import '../../shared/widgets/page_entrance.dart';
import 'workout_timer_panel.dart';

class WorkoutScreen extends ConsumerWidget {
  const WorkoutScreen({super.key});

  DateTime _dayStart(DateTime d) => DateTime(d.year, d.month, d.day);
  int _dayKey(DateTime d) => d.year * 10000 + d.month * 100 + d.day;

  static const _weekdayNames = <int, String>{
    1: 'Mon',
    2: 'Tue',
    3: 'Wed',
    4: 'Thu',
    5: 'Fri',
    6: 'Sat',
    7: 'Sun',
  };

  String _areaLabel(String area) {
    switch (area) {
      case 'upper':
        return 'Upper body';
      case 'lower':
        return 'Lower body';
      case 'core':
        return 'Core';
      case 'full':
        return 'Full body';
      case 'rest':
        return 'Recovery';
      default:
        return area;
    }
  }

  bool _isRestPlan(WorkoutPlan plan) => plan.area == 'rest';

  Future<String?> _customExerciseNameDialog(BuildContext context, {required String initialValue}) async {
    final controller = TextEditingController(text: initialValue);
    String? result;

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
          ),
          title: const Text('Custom exercise name', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 520,
            child: TextField(
              controller: controller,
              autofocus: true,
              textInputAction: TextInputAction.done,
              style: const TextStyle(color: AppTheme.textPrimary),
              decoration: InputDecoration(
                hintText: 'e.g. Incline push-up (knees ok)',
                hintStyle: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.85)),
                filled: true,
                fillColor: AppTheme.background,
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppTheme.primary),
                ),
              ),
              onSubmitted: (_) {
                result = controller.text.trim();
                Navigator.of(context).pop();
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text('Cancel', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95))),
            ),
            TextButton(
              onPressed: () {
                result = controller.text.trim();
                Navigator.of(context).pop();
              },
              child: const Text('Use', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700)),
            ),
          ],
        );
      },
    );

    if (result == null) return null;
    final trimmed = result!.trim();
    if (trimmed.isEmpty) return null;
    return trimmed;
  }

  Future<void> _swapExerciseDialog(
    BuildContext context,
    WidgetRef ref, {
    required WorkoutExercise base,
    required String? currentSubstitution,
  }) async {
    final baseName = base.name;
    if (baseName.trim().isEmpty) return;

    final suggestions = WorkoutPlanService.substitutionOptionsFor(baseName);
    final options = <String>[
      baseName,
      ...suggestions.where((s) => s.trim().isNotEmpty && s.trim() != baseName),
    ];

    var picked = (currentSubstitution?.trim().isNotEmpty ?? false) ? currentSubstitution!.trim() : baseName;
    if (!options.contains(picked)) {
      // Allow persisted/custom values to still be selected.
      options.insert(1, picked);
    }

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
              ),
              title: const Text('Swap this exercise', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        baseName,
                        style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Your swap only changes the name/description. Sets, reps, and timing stay the same.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                      const SizedBox(height: 12),
                      for (final opt in options)
                        RadioListTile<String>(
                          dense: true,
                          value: opt,
                          groupValue: picked,
                          onChanged: (v) => setState(() => picked = v ?? baseName),
                          activeColor: AppTheme.primary,
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            opt == baseName ? 'Original: $opt' : opt,
                            style: const TextStyle(color: AppTheme.textPrimary),
                          ),
                        ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: () async {
                            final custom = await _customExerciseNameDialog(context, initialValue: picked);
                            if (custom == null) return;
                            setState(() {
                              picked = custom;
                              if (!options.contains(custom)) options.insert(1, custom);
                            });
                          },
                          icon: const Icon(LucideIcons.pencil, size: 16, color: AppTheme.primary),
                          label: const Text('Custom…', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text('Cancel', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95))),
                ),
                TextButton(
                  onPressed: () {
                    final next = picked.trim();
                    ref.read(userProvider.notifier).setWorkoutExerciseSubstitution(
                          baseName,
                          substituteExerciseName: next == baseName ? null : next,
                        );
                    Navigator.of(context).pop();
                  },
                  child: const Text('Apply', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w800)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _openTimerPanel(BuildContext context, WorkoutPlan plan) async {
    final exercises = <WorkoutExercise>[...plan.warmup, ...plan.exercises];
    final title = plan.area == 'rest' ? 'Recovery timer' : 'Workout timer';

    final wide = MediaQuery.sizeOf(context).width >= 720;
    if (wide) {
      await showDialog<void>(
        context: context,
        builder: (context) {
          return Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: WorkoutTimerPanel(
                title: title,
                exercises: exercises,
                onClose: () => Navigator.of(context).pop(),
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
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: WorkoutTimerPanel(
              title: title,
              exercises: exercises,
              onClose: () => Navigator.of(context).pop(),
            ),
          ),
        );
      },
    );
  }

  bool _isFinisherExercise(WorkoutExercise e) {
    final n = e.name.toLowerCase();
    return n.contains('finisher');
  }

  String _mmss(int seconds) {
    if (seconds <= 0) return '0:00';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  Widget _sectionHeader({
    required IconData icon,
    required String title,
    String? subtitle,
    Color? accent,
  }) {
    final a = accent ?? AppTheme.primary;
    return Row(
      children: [
        Icon(icon, size: 16, color: a),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            title,
            style: TextStyle(color: a, fontWeight: FontWeight.w800, letterSpacing: 0.2),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        if (subtitle != null && subtitle.trim().isNotEmpty)
          Text(
            subtitle.trim(),
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 11),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );
  }

  Widget _weeklyScheduleCard(BuildContext context, WidgetRef ref, WorkoutProfile profile) {
    final restSet = profile.restDays.toSet();

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Weekly schedule',
                  style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                ),
              ),
              CyberButton(
                text: 'Edit',
                variant: CyberButtonVariant.outline,
                onPressed: () => _editProfileDialog(context, ref, profile),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tap a day to toggle workout/rest. Rest wins if both are selected.',
            style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var d = 1; d <= 7; d++)
                FilterChip(
                  label: Text(_weekdayNames[d] ?? '$d'),
                  selected: !restSet.contains(d),
                  onSelected: (_) => ref.read(userProvider.notifier).toggleWorkoutScheduleDay(d),
                  selectedColor: AppTheme.primary.withValues(alpha: 0.18),
                  checkmarkColor: AppTheme.primary,
                  side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.5)),
                  labelStyle: TextStyle(
                    color: restSet.contains(d) ? AppTheme.textSecondary.withValues(alpha: 0.95) : AppTheme.textPrimary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Text('Workout', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 11)),
              const SizedBox(width: 14),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Colors.greenAccent.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 6),
              Text('Rest', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 11)),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editProfileDialog(BuildContext context, WidgetRef ref, WorkoutProfile profile) async {
    final heightController = TextEditingController(text: profile.heightCm?.toStringAsFixed(0) ?? '');
    final weightController = TextEditingController(text: profile.weightKg?.toStringAsFixed(1) ?? '');
    final goalHeightController = TextEditingController(text: profile.goalHeightCm?.toStringAsFixed(0) ?? '');
    final goalWeightController = TextEditingController(text: profile.goalWeightKg?.toStringAsFixed(1) ?? '');

    var disability = profile.disability;

    // Schedule editing.
    var workoutDays = profile.workoutDays.toSet();
    var restDays = profile.restDays.toSet();

    const weekdayNames = <int, String>{
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };

    double? parseDouble(String v) {
      final t = v.trim();
      if (t.isEmpty) return null;
      return double.tryParse(t);
    }

    await showDialog<void>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
              ),
              title: const Text('Workout profile', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: SizedBox(
                width: 520,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _numberField('Height (cm)', heightController, hint: 'e.g. 175'),
                      const SizedBox(height: 10),
                      _numberField('Weight (kg)', weightController, hint: 'e.g. 72.5'),
                      const SizedBox(height: 10),
                      _numberField('Goal height (cm)', goalHeightController, hint: 'optional'),
                      const SizedBox(height: 10),
                      _numberField('Goal weight (kg)', goalWeightController, hint: 'optional'),
                      const SizedBox(height: 14),
                      const Text(
                        'Disability options',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      _check(
                        'Missing left arm',
                        disability.noLeftArm,
                        (v) => setState(() => disability = disability.copyWith(noLeftArm: v)),
                      ),
                      _check(
                        'Missing right arm',
                        disability.noRightArm,
                        (v) => setState(() => disability = disability.copyWith(noRightArm: v)),
                      ),
                      _check(
                        'Missing left leg',
                        disability.noLeftLeg,
                        (v) => setState(() => disability = disability.copyWith(noLeftLeg: v)),
                      ),
                      _check(
                        'Missing right leg',
                        disability.noRightLeg,
                        (v) => setState(() => disability = disability.copyWith(noRightLeg: v)),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Workout schedule',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Pick your training days and rest days. Rest wins if you select both.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final d in [1, 2, 3, 4, 5, 6, 7])
                            FilterChip(
                              label: Text(weekdayNames[d] ?? d.toString()),
                              selected: workoutDays.contains(d),
                              onSelected: (v) {
                                setState(() {
                                  if (v) {
                                    workoutDays.add(d);
                                    restDays.remove(d);
                                  } else {
                                    workoutDays.remove(d);
                                  }

                                  // Keep at least 1 workout day.
                                  if (workoutDays.isEmpty) {
                                    workoutDays.add(1);
                                    workoutDays.add(3);
                                    workoutDays.add(5);
                                  }
                                });
                              },
                              selectedColor: AppTheme.primary.withValues(alpha: 0.25),
                              checkmarkColor: AppTheme.primary,
                              side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.5)),
                              labelStyle: TextStyle(
                                color: workoutDays.contains(d) ? AppTheme.textPrimary : AppTheme.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final d in [1, 2, 3, 4, 5, 6, 7])
                            FilterChip(
                              label: Text('${weekdayNames[d] ?? d.toString()} (rest)'),
                              selected: restDays.contains(d),
                              onSelected: (v) {
                                setState(() {
                                  if (v) {
                                    restDays.add(d);
                                    workoutDays.remove(d);
                                  } else {
                                    restDays.remove(d);
                                  }

                                  // Keep at least 1 rest day.
                                  if (restDays.isEmpty) {
                                    restDays.add(7);
                                    workoutDays.remove(7);
                                  }
                                });
                              },
                              selectedColor: AppTheme.borderColor.withValues(alpha: 0.25),
                              checkmarkColor: AppTheme.primary,
                              side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.5)),
                              labelStyle: TextStyle(
                                color: restDays.contains(d) ? AppTheme.textPrimary : AppTheme.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(
                          icon: const Icon(LucideIcons.sparkles, size: 16),
                          label: const Text('AI Auto-setup schedule'),
                          onPressed: () {
                            setState(() {
                              // Local “AI” heuristic: 3–5 days depending on goal.
                              final weight = parseDouble(weightController.text) ?? profile.weightKg;
                              final goal = parseDouble(goalWeightController.text) ?? profile.goalWeightKg;
                              final wantsLose = (weight != null && goal != null && goal < weight);
                              final wantsGain = (weight != null && goal != null && goal > weight);

                              if (wantsGain) {
                                workoutDays = {1, 2, 4, 5};
                                restDays = {3, 6, 7};
                              } else if (wantsLose) {
                                workoutDays = {1, 2, 3, 5, 6};
                                restDays = {4, 7};
                              } else {
                                workoutDays = {1, 3, 5};
                                restDays = {2, 4, 6, 7};
                              }
                            });
                          },
                        ),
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
                    ref.read(userProvider.notifier).updateWorkoutProfile(
                          heightCm: parseDouble(heightController.text),
                          weightKg: parseDouble(weightController.text),
                          goalHeightCm: parseDouble(goalHeightController.text),
                          goalWeightKg: parseDouble(goalWeightController.text),
                          disability: disability,
                          workoutDays: workoutDays.toList()..sort(),
                          restDays: restDays.toList()..sort(),
                        );
                    Navigator.of(context).pop();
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

  Future<void> _logWeightDialog(BuildContext context, WidgetRef ref, double? currentWeight) async {
    final controller = TextEditingController(
      text: currentWeight == null ? '' : currentWeight.toStringAsFixed(1),
    );

    double? parseDouble(String v) {
      final t = v.trim();
      if (t.isEmpty) return null;
      return double.tryParse(t);
    }

    final picked = await showDialog<double>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
          ),
          title: const Text('Log weight', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 420,
            child: _numberField('Weight (kg)', controller, hint: 'e.g. 72.5'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            ElevatedButton(
              onPressed: () {
                final v = parseDouble(controller.text);
                Navigator.of(context).pop(v);
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );

    final w = picked;
    if (w == null) return;
    ref.read(userProvider.notifier).logWorkoutWeight(w);
  }

  static Widget _numberField(String label, TextEditingController controller, {required String hint}) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: false),
      style: const TextStyle(color: AppTheme.textPrimary),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.8)),
        labelStyle: const TextStyle(color: AppTheme.textSecondary),
        filled: true,
        fillColor: AppTheme.background,
        enabledBorder: OutlineInputBorder(
          borderSide: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.45)),
          borderRadius: BorderRadius.circular(12),
        ),
        focusedBorder: OutlineInputBorder(
          borderSide: BorderSide(color: AppTheme.primary.withValues(alpha: 0.9)),
          borderRadius: BorderRadius.circular(12),
        ),
      ),
    );
  }

  static Widget _check(String label, bool value, ValueChanged<bool> onChanged) {
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: value,
      onChanged: (v) => onChanged(v ?? false),
      title: Text(label, style: const TextStyle(color: AppTheme.textSecondary)),
      activeColor: AppTheme.primary,
      checkColor: Colors.black,
      controlAffinity: ListTileControlAffinity.leading,
    );
  }

  Future<void> _completeDialog(BuildContext context, WidgetRef ref) async {
    int rating = 3;

    final picked = await showDialog<int>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppTheme.cardBg,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
              ),
              title: const Text('How hard was it?', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'This adapts tomorrow\'s plan automatically.',
                    style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                  ),
                  const SizedBox(height: 14),
                  _difficultyOption(
                    label: 'Very easy',
                    value: 1,
                    groupValue: rating,
                    onChanged: (v) => setState(() => rating = v),
                  ),
                  _difficultyOption(
                    label: 'Easy',
                    value: 2,
                    groupValue: rating,
                    onChanged: (v) => setState(() => rating = v),
                  ),
                  _difficultyOption(
                    label: 'Normal',
                    value: 3,
                    groupValue: rating,
                    onChanged: (v) => setState(() => rating = v),
                  ),
                  _difficultyOption(
                    label: 'Difficult',
                    value: 4,
                    groupValue: rating,
                    onChanged: (v) => setState(() => rating = v),
                  ),
                  _difficultyOption(
                    label: 'Very difficult',
                    value: 5,
                    groupValue: rating,
                    onChanged: (v) => setState(() => rating = v),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(rating),
                  child: const Text('Complete'),
                ),
              ],
            );
          },
        );
      },
    );

    if (picked == null) return;
    ref.read(userProvider.notifier).recordWorkoutCompletion(difficultyRating: picked);
  }

  Future<void> _importExportHistoryDialog(BuildContext context, WidgetRef ref) async {
    final notifier = ref.read(userProvider.notifier);
    final json = notifier.exportWorkoutHistoryJson(pretty: true);
    final csv = notifier.exportWorkoutHistoryCsv();

    Future<void> copyJson() async {
      await Clipboard.setData(ClipboardData(text: json));
      if (!context.mounted) return;
      AppToast.show(context, message: 'Workout history JSON copied to clipboard.');
    }

    Future<void> copyCsv() async {
      await Clipboard.setData(ClipboardData(text: csv));
      if (!context.mounted) return;
      AppToast.show(context, message: 'Workout history CSV copied to clipboard.');
    }

    Future<void> importJson() async {
      // Use the screen context for toasts; dialog contexts may unmount after pop.
      final toastContext = context;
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
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
                ),
                title: const Text(
                  'Import workout history',
                  style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold),
                ),
                content: SizedBox(
                  width: 620,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Paste a workout history JSON export below.\n'
                        'Import merges into your existing history and ignores duplicate days.',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
                      ),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: error == null ? AppTheme.borderColor : Colors.redAccent),
                        ),
                        child: TextField(
                          controller: controller,
                          maxLines: 10,
                          style: const TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontFamily: 'monospace'),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            hintText: '{\n  "schema": "disciplo_workout_history_v1",\n  "history": [...],\n  "weightLog": [...]\n}',
                            hintStyle: TextStyle(color: AppTheme.textSecondary),
                          ),
                        ),
                      ),
                      if (error != null) ...[
                        const SizedBox(height: 8),
                        Text(error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
                      ],
                    ],
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      final text = controller.text.trim();
                      if (text.isEmpty) {
                        setState(() => error = 'Paste your workout history JSON first.');
                        return;
                      }

                      final localBefore = notifier.exportUserStatsJson(pretty: false);
                      final res = notifier.importWorkoutHistoryJson(text);
                      if (!res.ok) {
                        setState(() => error = res.error ?? 'Import failed.');
                        return;
                      }

                      Navigator.of(context).pop();

                      final msg = 'Imported workout history: +${res.addedCompletions} workouts'
                          '${res.addedWeights > 0 ? ', +${res.addedWeights} weights' : ''}.';
                      AppToast.show(
                        toastContext,
                        message: msg,
                        actionLabel: 'Undo',
                        onAction: () {
                          unawaited(notifier.importUserStatsJson(localBefore));
                        },
                        duration: const Duration(seconds: 8),
                      );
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

    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          backgroundColor: AppTheme.cardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.borderColor.withValues(alpha: 0.6)),
          ),
          title: const Text('Workout history tools', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
          content: const SizedBox(
            width: 560,
            child: Text(
              'Export your workout history to share or back it up.\n\n'
              'JSON is recommended for round-tripping; CSV is best for spreadsheets.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, height: 1.3),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(importJson());
              },
              child: const Text('Import JSON', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(copyCsv());
              },
              child: const Text('Copy CSV', style: TextStyle(color: AppTheme.textSecondary)),
            ),
            TextButton(
              onPressed: () {
                Navigator.of(context).pop();
                unawaited(copyJson());
              },
              child: const Text('Copy JSON', style: TextStyle(color: AppTheme.textSecondary)),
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

  static Widget _difficultyOption({
    required String label,
    required int value,
    required int groupValue,
    required ValueChanged<int> onChanged,
  }) {
    return RadioListTile<int>(
      contentPadding: EdgeInsets.zero,
      dense: true,
      value: value,
      groupValue: groupValue,
      onChanged: (v) => onChanged(v ?? value),
      title: Text(label, style: const TextStyle(color: AppTheme.textSecondary)),
      activeColor: AppTheme.primary,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(userProvider);
    final workout = stats.workout;

    final today = _dayStart(DateTime.now());
    final basePlan = WorkoutPlanService.generateTodayPlan(today: today, workout: workout);
    final plan = WorkoutPlanService.applyExerciseSubstitutions(
      plan: basePlan,
      substitutions: workout.exerciseSubstitutions,
    );
    final dayKey = _dayKey(today);
    final completed = workout.history.any((h) => h.dayKey == dayKey);

    final latestCompletion = completed
        ? (workout.history.toList()..sort((a, b) => b.completedAtMs.compareTo(a.completedAtMs))).firstWhere((h) => h.dayKey == dayKey)
        : null;

    final intensity = workout.intensityForArea(plan.area);
    final isRest = _isRestPlan(plan);

    final finisher = basePlan.exercises.where(_isFinisherExercise).toList();
    final mainExercises = basePlan.exercises.where((e) => !_isFinisherExercise(e)).toList();

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft),
          onPressed: () => context.go('/'),
        ),
        title: const Text('Workout', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Open in Analytics hub',
            icon: const Icon(LucideIcons.layoutGrid),
            onPressed: () => context.go('/stats?tab=workout'),
          ),
          const AiInboxBellAction(),
        ],
      ),
      body: PageEntrance(
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(bottom: 96),
          child: PageContainer(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  borderColor: isRest ? Colors.greenAccent.withValues(alpha: 0.35) : null,
                  backgroundColor: isRest ? AppTheme.background.withValues(alpha: 0.55) : null,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(
                            isRest ? LucideIcons.leaf : LucideIcons.flame,
                            color: isRest ? Colors.greenAccent : AppTheme.primary,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${plan.weekdayLabel} • ${_areaLabel(plan.area)}',
                                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  isRest ? 'Active recovery — keep it easy' : 'Intensity level: $intensity/5',
                                  style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.end,
                        children: [
                          CyberButton(
                            text: 'Start timer',
                            variant: CyberButtonVariant.primary,
                            onPressed: () => _openTimerPanel(context, plan),
                          ),
                          CyberButton(
                            text: 'Analytics',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => context.go('/workout/analytics'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text('Profile', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
                          ),
                          CyberButton(
                            text: 'Log weight',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => _logWeightDialog(context, ref, workout.profile.weightKg),
                          ),
                          const SizedBox(width: 10),
                          CyberButton(
                            text: 'Edit',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => _editProfileDialog(context, ref, workout.profile),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _weeklyScheduleCard(context, ref, workout.profile),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _chip('Height', workout.profile.heightCm == null ? '--' : '${workout.profile.heightCm!.toStringAsFixed(0)} cm'),
                          _chip('Weight', workout.profile.weightKg == null ? '--' : '${workout.profile.weightKg!.toStringAsFixed(1)} kg'),
                          _chip('Goal weight', workout.profile.goalWeightKg == null ? '--' : '${workout.profile.goalWeightKg!.toStringAsFixed(1)} kg'),
                          _chip('Arms', workout.profile.disability.hasAnyArmDisabled ? 'Limited' : 'OK'),
                          _chip('Legs', workout.profile.disability.hasAnyLegDisabled ? 'Limited' : 'OK'),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isRest) ...[
                        _sectionHeader(
                          icon: LucideIcons.heartPulse,
                          title: 'Recovery',
                          subtitle: '${plan.warmup.length + plan.exercises.length} steps',
                          accent: Colors.greenAccent,
                        ),
                        const SizedBox(height: 10),
                        for (final base in [...basePlan.warmup, ...basePlan.exercises])
                          _exerciseRow(
                            context,
                            ref,
                            base: base,
                            effective: WorkoutPlanService.applyExerciseSubstitution(
                              base: base,
                              substitutions: workout.exerciseSubstitutions,
                            ),
                            currentSubstitution: workout.exerciseSubstitutions[base.name],
                          ),
                      ] else ...[
                        _sectionHeader(
                          icon: LucideIcons.zap,
                          title: 'Warm-up',
                          subtitle: '${plan.warmup.length} exercises',
                        ),
                        const SizedBox(height: 10),
                        for (final base in basePlan.warmup)
                          _exerciseRow(
                            context,
                            ref,
                            base: base,
                            effective: WorkoutPlanService.applyExerciseSubstitution(
                              base: base,
                              substitutions: workout.exerciseSubstitutions,
                            ),
                            currentSubstitution: workout.exerciseSubstitutions[base.name],
                          ),
                        const SizedBox(height: 14),
                        _sectionHeader(
                          icon: LucideIcons.dumbbell,
                          title: 'Main • ${_areaLabel(plan.area)}',
                          subtitle: '${mainExercises.length} exercises',
                        ),
                        const SizedBox(height: 10),
                        for (final base in mainExercises)
                          _exerciseRow(
                            context,
                            ref,
                            base: base,
                            effective: WorkoutPlanService.applyExerciseSubstitution(
                              base: base,
                              substitutions: workout.exerciseSubstitutions,
                            ),
                            currentSubstitution: workout.exerciseSubstitutions[base.name],
                          ),
                        if (finisher.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _sectionHeader(
                            icon: LucideIcons.flame,
                            title: 'Finisher',
                            subtitle: '${finisher.length} block${finisher.length == 1 ? '' : 's'}',
                            accent: AppTheme.secondary,
                          ),
                          const SizedBox(height: 10),
                          for (final base in finisher)
                            _exerciseRow(
                              context,
                              ref,
                              base: base,
                              effective: WorkoutPlanService.applyExerciseSubstitution(
                                base: base,
                                substitutions: workout.exerciseSubstitutions,
                              ),
                              currentSubstitution: workout.exerciseSubstitutions[base.name],
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: const [
                          Icon(LucideIcons.checkCircle2, color: AppTheme.primary, size: 18),
                          SizedBox(width: 10),
                          Text('Completion', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (completed && latestCompletion != null) ...[
                        Text(
                          '${isRest ? 'Recovery completed today' : 'Completed today'} '
                          '• ${latestCompletion.caloriesBurned.toStringAsFixed(0)} kcal (est.) '
                          '• difficulty ${latestCompletion.difficultyRating}/5',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                        ),
                        const SizedBox(height: 12),
                        CyberButton(
                          text: 'View workout analytics',
                          variant: CyberButtonVariant.outline,
                          onPressed: () => context.go('/workout/analytics'),
                        ),
                      ] else ...[
                        Text(
                          'Finish the plan and rate the difficulty. Tomorrow\'s workout will adapt automatically.',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
                        ),
                        const SizedBox(height: 12),
                        CyberButton(
                          text: 'Mark workout complete',
                          variant: CyberButtonVariant.primary,
                          onPressed: () => _completeDialog(context, ref),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                CyberCard(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Icon(LucideIcons.folderUp, color: AppTheme.primary, size: 18),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'Import / export',
                              style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                            ),
                          ),
                          CyberButton(
                            text: 'Open',
                            variant: CyberButtonVariant.outline,
                            onPressed: () => _importExportHistoryDialog(context, ref),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Copy your workout history as JSON/CSV, or import JSON to merge history across devices.',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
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
  }

  static Widget _chip(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(999),
      ),
      child: RichText(
        text: TextSpan(
          style: const TextStyle(fontSize: 12),
          children: [
            TextSpan(text: '$label: ', style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95))),
            TextSpan(text: value, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }

  Widget _exerciseRow(
    BuildContext context,
    WidgetRef ref, {
    required WorkoutExercise base,
    required WorkoutExercise effective,
    required String? currentSubstitution,
  }) {
    final showReps = effective.reps > 1;
    final perSet = _mmss(effective.secondsPerSet);
    final desc = (effective.description ?? '').trim();
    final isSwapped = base.name != effective.name;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.background,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.35)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            const Icon(LucideIcons.dumbbell, size: 16, color: AppTheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(effective.name, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${effective.sets}',
                          style: AppTheme.tabularFigures(
                            const TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        TextSpan(
                          text: ' sets  •  ',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                        ),
                        TextSpan(
                          text: showReps ? '${effective.reps}' : perSet,
                          style: AppTheme.tabularFigures(
                            const TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                        TextSpan(
                          text: showReps ? ' reps' : ' / set',
                          style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (isSwapped) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Swapped from: ${base.name}',
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.92), fontSize: 11),
                    ),
                  ],
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      desc,
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.92), fontSize: 12, height: 1.25),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              tooltip: 'Swap this exercise',
              onPressed: () => _swapExerciseDialog(
                context,
                ref,
                base: base,
                currentSubstitution: currentSubstitution,
              ),
              icon: Icon(
                LucideIcons.refreshCcw,
                size: 18,
                color: (isSwapped ? AppTheme.primary : AppTheme.textSecondary).withValues(alpha: 0.95),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
