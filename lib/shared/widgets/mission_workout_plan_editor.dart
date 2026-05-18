import 'package:flutter/material.dart';

import '../models/mission_workout_plan.dart';

class MissionWorkoutPlanEditor extends StatefulWidget {
  final MissionWorkoutPlan plan;
  final ValueChanged<MissionWorkoutPlan> onChanged;
  final bool enableWarmup;

  const MissionWorkoutPlanEditor({
    super.key,
    required this.plan,
    required this.onChanged,
    this.enableWarmup = false,
  });

  @override
  State<MissionWorkoutPlanEditor> createState() => _MissionWorkoutPlanEditorState();
}

class _ExerciseRowState {
  final String id;
  final TextEditingController name;
  final TextEditingController sets;
  final TextEditingController reps;
  final TextEditingController seconds;
  final TextEditingController notes;

  _ExerciseRowState({
    required this.id,
    required MissionWorkoutExercise exercise,
  })  : name = TextEditingController(text: exercise.name),
        sets = TextEditingController(text: exercise.sets.toString()),
        reps = TextEditingController(text: exercise.reps.toString()),
        seconds = TextEditingController(text: exercise.secondsPerSet.toString()),
        notes = TextEditingController(text: exercise.notes ?? '');

  void dispose() {
    name.dispose();
    sets.dispose();
    reps.dispose();
    seconds.dispose();
    notes.dispose();
  }
}

class _MissionWorkoutPlanEditorState extends State<MissionWorkoutPlanEditor> {
  final List<_ExerciseRowState> _rows = <_ExerciseRowState>[];

  @override
  void initState() {
    super.initState();
    _syncFromPlan(widget.plan);
  }

  @override
  void didUpdateWidget(covariant MissionWorkoutPlanEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.plan != widget.plan) {
      _syncFromPlan(widget.plan);
    }
  }

  @override
  void dispose() {
    for (final r in _rows) {
      r.dispose();
    }
    super.dispose();
  }

  void _syncFromPlan(MissionWorkoutPlan plan) {
    // Reset row controllers to match the external value.
    for (final r in _rows) {
      r.dispose();
    }
    _rows
      ..clear()
      ..addAll(
        plan.exercises.map(
          (e) => _ExerciseRowState(id: UniqueKey().toString(), exercise: e),
        ),
      );
    if (mounted) {
      setState(() {});
    }
  }

  int _parseInt(String s, {required int fallback, required int min, required int max}) {
    final v = int.tryParse(s.trim());
    if (v == null) return fallback;
    if (v < min) return min;
    if (v > max) return max;
    return v;
  }

  MissionWorkoutExercise _exerciseFromRow(_ExerciseRowState row) {
    final name = row.name.text.trim();
    return MissionWorkoutExercise(
      name: name,
      sets: _parseInt(row.sets.text, fallback: 0, min: 0, max: 1000),
      reps: _parseInt(row.reps.text, fallback: 0, min: 0, max: 100000),
      secondsPerSet: _parseInt(row.seconds.text, fallback: 0, min: 0, max: 24 * 60 * 60),
      notes: row.notes.text.trim().isEmpty ? null : row.notes.text.trim(),
    );
  }

  void _emit() {
    final exercises = _rows.map(_exerciseFromRow).toList(growable: false);
    widget.onChanged(widget.plan.copyWith(exercises: exercises));
  }

  void _addExercise() {
    setState(() {
      _rows.add(
        _ExerciseRowState(
          id: UniqueKey().toString(),
          exercise: const MissionWorkoutExercise(
            name: '',
            sets: 3,
            reps: 10,
            secondsPerSet: 45,
          ),
        ),
      );
    });
    _emit();
  }

  void _removeAt(int index) {
    final row = _rows.removeAt(index);
    row.dispose();
    setState(() {});
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text('Workout plan', style: theme.textTheme.titleMedium),
            const Spacer(),
            TextButton.icon(
              onPressed: _addExercise,
              icon: const Icon(Icons.add),
              label: const Text('Add exercise'),
            ),
          ],
        ),
        if (_rows.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8.0, bottom: 12.0),
            child: Text(
              'No exercises yet. Add a few to turn this mission into a mini workout session.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _rows.length,
          onReorder: (oldIndex, newIndex) {
            setState(() {
              if (newIndex > oldIndex) newIndex -= 1;
              final item = _rows.removeAt(oldIndex);
              _rows.insert(newIndex, item);
            });
            _emit();
          },
          itemBuilder: (context, index) {
            final row = _rows[index];
            return Card(
              key: ValueKey(row.id),
              margin: const EdgeInsets.symmetric(vertical: 6.0),
              child: Padding(
                padding: const EdgeInsets.all(12.0),
                child: Column(
                  children: [
                    Row(
                      children: [
                        ReorderableDragStartListener(
                          index: index,
                          child: const Padding(
                            padding: EdgeInsets.only(right: 8.0),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                        Expanded(
                          child: TextFormField(
                            controller: row.name,
                            decoration: const InputDecoration(
                              labelText: 'Exercise',
                              hintText: 'e.g., Push-ups',
                              isDense: true,
                            ),
                            textInputAction: TextInputAction.next,
                            onChanged: (_) => _emit(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Remove',
                          onPressed: () => _removeAt(index),
                          icon: const Icon(Icons.delete_outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextFormField(
                            controller: row.sets,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Sets', isDense: true),
                            onChanged: (_) => _emit(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: row.reps,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Reps', isDense: true),
                            onChanged: (_) => _emit(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextFormField(
                            controller: row.seconds,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Sec/set', isDense: true),
                            onChanged: (_) => _emit(),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    TextFormField(
                      controller: row.notes,
                      decoration: const InputDecoration(
                        labelText: 'Notes (optional)',
                        isDense: true,
                      ),
                      minLines: 1,
                      maxLines: 3,
                      onChanged: (_) => _emit(),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        if (widget.enableWarmup)
          Padding(
            padding: const EdgeInsets.only(top: 12.0),
            child: Text(
              'Warm-up support is coming soon.',
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
