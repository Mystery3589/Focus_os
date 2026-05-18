import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../models/mission_workout_plan.dart';
import '../models/quest.dart';
import '../providers/user_provider.dart';
import '../services/local_backup_service.dart';

import 'app_toast.dart';
import 'hairline_gradient_divider.dart';
import 'mission_workout_plan_editor.dart';

int _baseXpPerMinute(String difficulty) {
  switch (difficulty.toUpperCase()) {
    case 'S':
      return 12;
    case 'A':
      return 10;
    case 'B':
      return 8;
    case 'C':
      return 6;
    case 'D':
      return 4;
    default:
      return 5;
  }
}

int _estimateXp(String difficulty, int expectedMinutes) {
  final safeMinutes = expectedMinutes <= 0 ? 1 : expectedMinutes;
  return _baseXpPerMinute(difficulty) * safeMinutes;
}

MissionWorkoutPlan _templateFullBodyQuick() {
  return const MissionWorkoutPlan(
    exercises: [
      MissionWorkoutExercise(name: 'Squats', sets: 3, reps: 12, secondsPerSet: 45),
      MissionWorkoutExercise(name: 'Push-ups', sets: 3, reps: 10, secondsPerSet: 45),
      MissionWorkoutExercise(name: 'Plank', sets: 3, reps: 1, secondsPerSet: 45, notes: 'Reps = holds'),
    ],
  );
}

MissionWorkoutPlan _templateUpperBody() {
  return const MissionWorkoutPlan(
    exercises: [
      MissionWorkoutExercise(name: 'Pull-ups / Rows', sets: 3, reps: 8, secondsPerSet: 45),
      MissionWorkoutExercise(name: 'Push-ups / Bench', sets: 3, reps: 10, secondsPerSet: 45),
      MissionWorkoutExercise(name: 'Shoulder press', sets: 3, reps: 10, secondsPerSet: 45),
    ],
  );
}

MissionWorkoutPlan _templateLowerBody() {
  return const MissionWorkoutPlan(
    exercises: [
      MissionWorkoutExercise(name: 'Squats', sets: 4, reps: 8, secondsPerSet: 50),
      MissionWorkoutExercise(name: 'Lunges', sets: 3, reps: 10, secondsPerSet: 50),
      MissionWorkoutExercise(name: 'Calf raises', sets: 3, reps: 15, secondsPerSet: 40),
    ],
  );
}

MissionWorkoutPlan _templateMobility() {
  return const MissionWorkoutPlan(
    exercises: [
      MissionWorkoutExercise(name: 'Hip mobility', sets: 2, reps: 10, secondsPerSet: 40),
      MissionWorkoutExercise(name: 'Thoracic mobility', sets: 2, reps: 10, secondsPerSet: 40),
      MissionWorkoutExercise(name: 'Shoulder mobility', sets: 2, reps: 10, secondsPerSet: 40),
    ],
  );
}

MissionWorkoutPlan? _cleanPlan(MissionWorkoutPlan plan) {
  MissionWorkoutExercise clamp(MissionWorkoutExercise e) {
    final name = e.name.trim();
    final notes = e.notes?.trim();
    return MissionWorkoutExercise(
      name: name,
      sets: e.sets.clamp(0, 1000),
      reps: e.reps.clamp(0, 100000),
      secondsPerSet: e.secondsPerSet.clamp(0, 24 * 60 * 60),
      notes: (notes == null || notes.isEmpty) ? null : notes,
    );
  }

  final cleaned = plan.exercises.map(clamp).where((e) => e.name.isNotEmpty).toList(growable: false);
  if (cleaned.isEmpty) return null;
  return MissionWorkoutPlan(exercises: cleaned);
}

int _planSeconds(MissionWorkoutPlan? plan) {
  if (plan == null) return 0;
  return plan.exercises.fold<int>(0, (sum, e) => sum + (e.sets * e.secondsPerSet));
}

Future<void> showBodyMissionDialog(
  BuildContext context,
  WidgetRef ref, {
  Quest? quest,
  String? presetSkillId,
  String? parentQuestId,
  String? presetTitle,
  String? presetDescription,
  String? presetDifficulty,
  String? presetPriority,
  String? presetFrequency,
  int? presetExpectedMinutes,
  bool? presetUseExpectedLength,
  int? presetStartDateMs,
  int? presetDueDateMs,
}) async {
  final rootContext = context;
  final isEdit = quest != null;

  final skills = ref.read(userProvider).skills;

  // If creating a sub-mission, use the parent's skill by default.
  final effectiveParentId = quest?.parentQuestId ?? parentQuestId;
  Quest? parentQuest;
  if (!isEdit && effectiveParentId != null) {
    try {
      parentQuest = ref.read(userProvider).quests.firstWhere((q) => q.id == effectiveParentId);
    } catch (_) {}
  }

  final titleController = TextEditingController(text: quest?.title ?? (presetTitle ?? ''));
  final notesController = TextEditingController(text: quest?.description ?? (presetDescription ?? ''));

  String difficulty = quest?.difficulty ?? (presetDifficulty ?? 'B');
  String priority = quest?.priority ?? (presetPriority ?? 'B');
  String frequency = quest?.frequency ?? (presetFrequency ?? 'none');
  String? selectedDomain = quest?.domain ?? 'body';
  String? selectedSkillId = quest?.skillId ?? presetSkillId ?? parentQuest?.skillId;

  final initialExpectedMinutes = quest?.expectedMinutes ?? presetExpectedMinutes;
  bool useExpectedLength = presetUseExpectedLength ?? (initialExpectedMinutes != null || !isEdit);

  int expectedValue = (initialExpectedMinutes ?? 60);
  String expectedUnit = 'minutes';
  if (expectedValue >= 60 && expectedValue % 60 == 0) {
    expectedUnit = 'hours';
    expectedValue = expectedValue ~/ 60;
  }
  final expectedController = TextEditingController(text: expectedValue.toString());

  DateTime? startDate = quest?.startDateMs != null
      ? DateTime.fromMillisecondsSinceEpoch(quest!.startDateMs!)
      : (presetStartDateMs != null ? DateTime.fromMillisecondsSinceEpoch(presetStartDateMs) : null);
  DateTime? dueDate = quest?.dueDateMs != null
      ? DateTime.fromMillisecondsSinceEpoch(quest!.dueDateMs!)
      : (presetDueDateMs != null ? DateTime.fromMillisecondsSinceEpoch(presetDueDateMs) : null);

  MissionWorkoutPlan plan = quest?.workoutPlan ?? MissionWorkoutPlan.empty();

  final scrollController = ScrollController();
  bool showValidationErrors = false;

  await showDialog(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) {
        final media = MediaQuery.of(context);
        final availableH = (media.size.height - media.viewInsets.bottom).clamp(0.0, double.infinity);
        final dialogMaxH = (availableH * 0.90).clamp(460.0, 860.0).toDouble();

        final titleTrim = titleController.text.trim();

        final parsedExpected = int.tryParse(expectedController.text.trim()) ?? 0;
        final expectedMinutes = expectedUnit == 'hours' ? (parsedExpected * 60) : parsedExpected;

        String? titleError;
        String? expectedError;
        String? dateError;

        if (titleTrim.isEmpty) {
          titleError = 'Title is required';
        }

        if (useExpectedLength) {
          if (parsedExpected <= 0) {
            expectedError = 'Enter a number greater than 0';
          } else if (expectedMinutes > 24 * 60) {
            expectedError = 'Keep expected length under 24 hours';
          }
        }

        if (startDate != null && dueDate != null) {
          final startDay = DateTime(startDate!.year, startDate!.month, startDate!.day);
          final dueDay = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
          if (dueDay.isBefore(startDay)) {
            dateError = 'Due date must be on or after start date';
          }
        }

        final isValid = titleError == null && expectedError == null && dateError == null;
        final previewXp = (!useExpectedLength || expectedMinutes <= 0) ? 0 : _estimateXp(difficulty, expectedMinutes);

        final isBody = (selectedDomain == 'body');

        final planToSavePreview = isBody ? _cleanPlan(plan) : null;
        final seconds = _planSeconds(planToSavePreview);
        final planMinutes = seconds <= 0 ? 0 : (seconds / 60.0).ceil();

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

        Widget dateRow({required String label, required DateTime? value, required VoidCallback onPick}) {
          final text = value == null
              ? 'Not set'
              : '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';
          return Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          text,
                          style: const TextStyle(color: AppTheme.textPrimary),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedButton(
                onPressed: onPick,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
                child: Text(label),
              ),
            ],
          );
        }

        return AnimatedPadding(
          padding: media.viewInsets + const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: EdgeInsets.zero,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: 720, maxHeight: dialogMaxH),
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.cardBg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: Column(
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
                                  isEdit
                                      ? 'Edit Body Mission'
                                      : (effectiveParentId != null ? 'Create Body Sub-mission' : 'Create Body Mission'),
                                  style: const TextStyle(
                                    color: AppTheme.primary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  effectiveParentId != null && parentQuest != null
                                      ? 'Sub-mission of “${parentQuest.title}”'
                                      : 'Plan a workout session (sets / reps / tempo) and track it like a mission.',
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
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        sectionLabel('Mission Title'),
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
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              sectionLabel('Workout Templates'),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton(
                                    onPressed: !isBody
                                        ? null
                                        : () {
                                      setState(() {
                                        plan = _templateFullBodyQuick();
                                        if (titleController.text.trim().isEmpty) {
                                          titleController.text = 'Full body quick';
                                        }
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Full body quick'),
                                  ),
                                  OutlinedButton(
                                    onPressed: !isBody
                                        ? null
                                        : () {
                                      setState(() {
                                        plan = _templateUpperBody();
                                        if (titleController.text.trim().isEmpty) {
                                          titleController.text = 'Upper body';
                                        }
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Upper body'),
                                  ),
                                  OutlinedButton(
                                    onPressed: !isBody
                                        ? null
                                        : () {
                                      setState(() {
                                        plan = _templateLowerBody();
                                        if (titleController.text.trim().isEmpty) {
                                          titleController.text = 'Lower body';
                                        }
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Lower body'),
                                  ),
                                  OutlinedButton(
                                    onPressed: !isBody
                                        ? null
                                        : () {
                                      setState(() {
                                        plan = _templateMobility();
                                        if (titleController.text.trim().isEmpty) {
                                          titleController.text = 'Mobility';
                                        }
                                      });
                                    },
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Mobility'),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),

                              sectionLabel('Category'),
                              Wrap(
                                spacing: 10,
                                runSpacing: 10,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () => setState(() => selectedDomain = 'body'),
                                    icon: Icon(
                                      isBody ? LucideIcons.check : LucideIcons.dumbbell,
                                      size: 16,
                                      color: isBody ? Colors.black : AppTheme.textSecondary,
                                    ),
                                    label: const Text('Body'),
                                    style: OutlinedButton.styleFrom(
                                      backgroundColor: isBody ? AppTheme.primary : null,
                                      foregroundColor: isBody ? Colors.black : AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => setState(() => selectedDomain = 'mind'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: selectedDomain == 'mind' ? AppTheme.primary : AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Mind'),
                                  ),
                                  OutlinedButton(
                                    onPressed: () => setState(() => selectedDomain = null),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: selectedDomain == null ? AppTheme.primary : AppTheme.textSecondary,
                                      side: const BorderSide(color: AppTheme.borderColor),
                                    ),
                                    child: const Text('Unassigned'),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              if (!isBody) ...[
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppTheme.background,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.65)),
                                  ),
                                  child: const Text(
                                    'Workout plans are only available for Body missions.\n\nIf you save as Mind/Unassigned, the workout plan will be removed.',
                                    style: TextStyle(color: AppTheme.textSecondary, height: 1.25),
                                  ),
                                ),
                              ] else ...[
                                MissionWorkoutPlanEditor(
                                  plan: plan,
                                  onChanged: (p) => setState(() => plan = p),
                                ),

                                if (planMinutes > 0) ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Plan time estimate: ~$planMinutes min (tempo only; rests not included).',
                                          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          setState(() {
                                            useExpectedLength = true;
                                            expectedUnit = 'minutes';
                                            expectedController.text = planMinutes.toString();
                                          });
                                        },
                                        child: const Text('Use for expected length', style: TextStyle(color: AppTheme.primary)),
                                      ),
                                    ],
                                  ),
                                ],
                              ],

                              const SizedBox(height: 16),

                              sectionLabel('Notes (optional)'),
                              TextField(
                                controller: notesController,
                                style: const TextStyle(color: AppTheme.textPrimary),
                                maxLines: 4,
                                decoration: fieldDecoration('Notes', hint: 'Cue points, substitutions, rest times…'),
                              ),

                              const SizedBox(height: 16),

                              // Difficulty + Priority
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        sectionLabel('Difficulty'),
                                        DropdownButtonFormField<String>(
                                          initialValue: difficulty,
                                          dropdownColor: AppTheme.background,
                                          decoration: fieldDecoration('Difficulty'),
                                          style: const TextStyle(color: AppTheme.textPrimary),
                                          items: const [
                                            DropdownMenuItem(value: 'S', child: Text('S (Highest)')),
                                            DropdownMenuItem(value: 'A', child: Text('A')),
                                            DropdownMenuItem(value: 'B', child: Text('B')),
                                            DropdownMenuItem(value: 'C', child: Text('C')),
                                            DropdownMenuItem(value: 'D', child: Text('D (Lowest)')),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) setState(() => difficulty = val);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        sectionLabel('Priority'),
                                        DropdownButtonFormField<String>(
                                          initialValue: priority,
                                          dropdownColor: AppTheme.background,
                                          decoration: fieldDecoration('Priority'),
                                          style: const TextStyle(color: AppTheme.textPrimary),
                                          items: const [
                                            DropdownMenuItem(value: 'S', child: Text('S (Highest)')),
                                            DropdownMenuItem(value: 'A', child: Text('A')),
                                            DropdownMenuItem(value: 'B', child: Text('B')),
                                            DropdownMenuItem(value: 'C', child: Text('C')),
                                            DropdownMenuItem(value: 'D', child: Text('D (Lowest)')),
                                          ],
                                          onChanged: (val) {
                                            if (val != null) setState(() => priority = val);
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              sectionLabel('Frequency'),
                              DropdownButtonFormField<String>(
                                initialValue: frequency,
                                dropdownColor: AppTheme.background,
                                decoration: fieldDecoration('Frequency'),
                                style: const TextStyle(color: AppTheme.textPrimary),
                                items: const [
                                  DropdownMenuItem(value: 'none', child: Text('One-time')),
                                  DropdownMenuItem(value: 'daily', child: Text('Daily')),
                                  DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                                  DropdownMenuItem(value: 'yearly', child: Text('Yearly')),
                                ],
                                onChanged: (val) {
                                  if (val != null) setState(() => frequency = val);
                                },
                              ),

                              const SizedBox(height: 14),

                              sectionLabel('Expected Length (optional)'),
                              Row(
                                children: [
                                  Expanded(
                                    child: CheckboxListTile(
                                      value: useExpectedLength,
                                      onChanged: (v) {
                                        setState(() {
                                          useExpectedLength = v ?? false;
                                          if (!useExpectedLength) {
                                            showValidationErrors = false;
                                          } else {
                                            if ((int.tryParse(expectedController.text.trim()) ?? 0) <= 0) {
                                              expectedController.text = expectedValue <= 0 ? '60' : expectedValue.toString();
                                            }
                                          }
                                        });
                                      },
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: const Text(
                                        'Use expected length',
                                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                                      ),
                                      controlAffinity: ListTileControlAffinity.leading,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: expectedController,
                                      enabled: useExpectedLength,
                                      keyboardType: TextInputType.number,
                                      style: const TextStyle(color: AppTheme.textPrimary),
                                      decoration: fieldDecoration(
                                        'Length',
                                        hint: '60',
                                        errorText: showValidationErrors ? expectedError : null,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  SizedBox(
                                    width: 160,
                                    child: DropdownButtonFormField<String>(
                                      initialValue: expectedUnit,
                                      dropdownColor: AppTheme.background,
                                      decoration: fieldDecoration('Unit'),
                                      style: const TextStyle(color: AppTheme.textPrimary),
                                      items: const [
                                        DropdownMenuItem(value: 'minutes', child: Text('Minutes')),
                                        DropdownMenuItem(value: 'hours', child: Text('Hours')),
                                      ],
                                      onChanged: useExpectedLength
                                          ? (val) {
                                              if (val != null) setState(() => expectedUnit = val);
                                            }
                                          : null,
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              sectionLabel('Assign to Skill (optional)'),
                              DropdownButtonFormField<String?>(
                                initialValue: selectedSkillId,
                                dropdownColor: AppTheme.background,
                                decoration: fieldDecoration('Skill'),
                                style: const TextStyle(color: AppTheme.textPrimary),
                                items: [
                                  const DropdownMenuItem<String?>(value: null, child: Text('None')),
                                  ...skills.map(
                                    (s) => DropdownMenuItem<String?>(value: s.id, child: Text(s.title)),
                                  ),
                                ],
                                onChanged: (val) {
                                  setState(() => selectedSkillId = val);
                                },
                              ),

                              const SizedBox(height: 14),

                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        sectionLabel('Start Date'),
                                        dateRow(
                                          label: 'Pick',
                                          value: startDate,
                                          onPick: () async {
                                            final picked = await showDatePicker(
                                              context: context,
                                              initialDate: startDate ?? DateTime.now(),
                                              firstDate: DateTime(2020),
                                              lastDate: DateTime(2100),
                                            );
                                            if (picked != null) setState(() => startDate = picked);
                                          },
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            OutlinedButton(
                                              onPressed: () => setState(() => startDate = DateTime.now()),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppTheme.textSecondary,
                                                side: const BorderSide(color: AppTheme.borderColor),
                                              ),
                                              child: const Text('Today'),
                                            ),
                                            OutlinedButton(
                                              onPressed: () => setState(() => startDate = DateTime.now().add(const Duration(days: 1))),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppTheme.textSecondary,
                                                side: const BorderSide(color: AppTheme.borderColor),
                                              ),
                                              child: const Text('Tomorrow'),
                                            ),
                                            TextButton(
                                              onPressed: () => setState(() => startDate = null),
                                              child: const Text('Clear', style: TextStyle(color: AppTheme.textSecondary)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              const SizedBox(height: 14),

                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        sectionLabel('Due Date'),
                                        dateRow(
                                          label: 'Pick',
                                          value: dueDate,
                                          onPick: () async {
                                            final picked = await showDatePicker(
                                              context: context,
                                              initialDate: dueDate ?? DateTime.now(),
                                              firstDate: DateTime(2020),
                                              lastDate: DateTime(2100),
                                            );
                                            if (picked != null) setState(() => dueDate = picked);
                                          },
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            OutlinedButton(
                                              onPressed: () => setState(() => dueDate = DateTime.now()),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppTheme.textSecondary,
                                                side: const BorderSide(color: AppTheme.borderColor),
                                              ),
                                              child: const Text('Today'),
                                            ),
                                            OutlinedButton(
                                              onPressed: () => setState(() => dueDate = DateTime.now().add(const Duration(days: 1))),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppTheme.textSecondary,
                                                side: const BorderSide(color: AppTheme.borderColor),
                                              ),
                                              child: const Text('Tomorrow'),
                                            ),
                                            OutlinedButton(
                                              onPressed: () => setState(() => dueDate = DateTime.now().add(const Duration(days: 7))),
                                              style: OutlinedButton.styleFrom(
                                                foregroundColor: AppTheme.textSecondary,
                                                side: const BorderSide(color: AppTheme.borderColor),
                                              ),
                                              child: const Text('+7d'),
                                            ),
                                            TextButton(
                                              onPressed: () => setState(() => dueDate = null),
                                              child: const Text('Clear', style: TextStyle(color: AppTheme.textSecondary)),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),

                              if (showValidationErrors && dateError != null) ...[
                                const SizedBox(height: 10),
                                Text(
                                  dateError,
                                  style: const TextStyle(color: Colors.redAccent, fontSize: 12),
                                ),
                              ],

                              const SizedBox(height: 12),
                              Text(
                                useExpectedLength
                                    ? 'Reward is estimated from difficulty and expected time: $previewXp pts'
                                    : 'Reward is calculated from difficulty and actual time (no expected length).',
                                style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                              ),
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
                          TextButton(
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Cancel', style: TextStyle(color: AppTheme.textSecondary)),
                          ),
                          const Spacer(),
                          SizedBox(
                            width: 200,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.primary,
                                foregroundColor: Colors.black,
                              ),
                              onPressed: () {
                                if (!isValid) {
                                  setState(() => showValidationErrors = true);
                                  return;
                                }

                                final int? expectedMinutesSave = useExpectedLength
                                    ? (expectedUnit == 'hours' ? (int.tryParse(expectedController.text.trim()) ?? 0) * 60 : (int.tryParse(expectedController.text.trim()) ?? 0))
                                    : null;

                                final expReward = expectedMinutesSave == null ? 0 : _estimateXp(difficulty, expectedMinutesSave);
                                final rewardText = expectedMinutesSave == null ? 'Reward based on time' : '$expReward pts';

                                final planToSave = isBody ? _cleanPlan(plan) : null;

                                if (isEdit) {
                                  final wasLinkedToSkill = quest.skillId != null;
                                  final isNowLinkedToSkill = selectedSkillId != null;
                                  final didUnlinkFromSkill = wasLinkedToSkill && !isNowLinkedToSkill;
                                  final localBefore = didUnlinkFromSkill
                                      ? ref.read(userProvider.notifier).exportUserStatsJson(pretty: false)
                                      : null;

                                  ref.read(userProvider.notifier).updateQuest(
                                        quest.copyWith(
                                          title: titleController.text.trim(),
                                          description: notesController.text.trim(),
                                          difficulty: difficulty,
                                          reward: rewardText,
                                          expReward: expReward,
                                          priority: priority,
                                          domain: selectedDomain,
                                          workoutPlan: isBody ? planToSave : null,
                                          skillId: selectedSkillId,
                                          startDateMs: startDate?.millisecondsSinceEpoch,
                                          dueDateMs: dueDate?.millisecondsSinceEpoch,
                                          expectedMinutes: expectedMinutesSave,
                                          frequency: frequency,
                                        ),
                                      );

                                  if (didUnlinkFromSkill && localBefore != null) {
                                    unawaited(LocalBackupService.instance.saveRestorePoint(
                                      json: localBefore,
                                      reason: 'unlink_mission_from_skill',
                                    ));

                                    Future.delayed(Duration.zero, () {
                                      if (!rootContext.mounted) return;
                                      AppToast.show(
                                        rootContext,
                                        message: 'Mission unlinked from skill.',
                                        actionLabel: 'Undo',
                                        onAction: () {
                                          unawaited(ref.read(userProvider.notifier).importUserStatsJson(localBefore));
                                        },
                                        duration: const Duration(seconds: 8),
                                      );
                                    });
                                  }
                                } else {
                                  ref.read(userProvider.notifier).addQuest(
                                        Quest(
                                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                                          title: titleController.text.trim(),
                                          description: notesController.text.trim(),
                                          reward: rewardText,
                                          difficulty: difficulty,
                                          priority: priority,
                                          progress: 0,
                                          completed: false,
                                          active: false,
                                          createdAt: DateTime.now().millisecondsSinceEpoch,
                                          expReward: expReward,
                                          statPointsReward: 0,
                                          expiry: '',
                                          domain: selectedDomain,
                                          workoutPlan: isBody ? planToSave : null,
                                          skillId: selectedSkillId,
                                          startDateMs: startDate?.millisecondsSinceEpoch,
                                          dueDateMs: dueDate?.millisecondsSinceEpoch,
                                          expectedMinutes: expectedMinutesSave,
                                          frequency: frequency,
                                          lastPenaltyDate: null,
                                          parentQuestId: effectiveParentId,
                                        ),
                                      );
                                }

                                Navigator.pop(context);
                              },
                              child: Text(isEdit ? 'Save Mission' : 'Create Mission'),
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
  expectedController.dispose();
}
