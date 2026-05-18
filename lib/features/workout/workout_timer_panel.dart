import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../config/theme.dart';
import '../../shared/models/workout.dart';
import '../../shared/widgets/cyber_button.dart';
import '../../shared/widgets/cyber_card.dart';

class WorkoutTimerPanel extends StatefulWidget {
  final String title;
  final List<WorkoutExercise> exercises;
  final VoidCallback? onClose;

  const WorkoutTimerPanel({
    super.key,
    required this.title,
    required this.exercises,
    this.onClose,
  });

  @override
  State<WorkoutTimerPanel> createState() => _WorkoutTimerPanelState();
}

class _WorkoutTimerStep {
  final WorkoutExercise exercise;
  final int setIndex; // 1-based
  final int setCount;

  const _WorkoutTimerStep({
    required this.exercise,
    required this.setIndex,
    required this.setCount,
  });

  int get durationSeconds => exercise.secondsPerSet;

  String get subtitle {
    final showReps = exercise.reps > 1;
    if (showReps) return '${exercise.reps} reps';
    if (durationSeconds <= 0) return 'Manual';
    return _mmss(durationSeconds);
  }

  static String _mmss(int seconds) {
    if (seconds <= 0) return '0:00';
    final m = seconds ~/ 60;
    final s = seconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

class _WorkoutTimerPanelState extends State<WorkoutTimerPanel> {
  Timer? _timer;

  late final List<_WorkoutTimerStep> _steps;
  int _stepIndex = 0;
  bool _running = false;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();

    _steps = <_WorkoutTimerStep>[
      for (final e in widget.exercises)
        for (int i = 1; i <= e.sets; i++)
          _WorkoutTimerStep(exercise: e, setIndex: i, setCount: e.sets),
    ];

    _syncRemainingWithStep();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  _WorkoutTimerStep? get _step => _steps.isEmpty ? null : _steps[_stepIndex.clamp(0, _steps.length - 1)];

  void _syncRemainingWithStep() {
    final s = _step;
    if (s == null) {
      _remainingSeconds = 0;
      return;
    }

    final dur = s.durationSeconds;
    if (dur > 0) {
      _remainingSeconds = dur;
    } else {
      _remainingSeconds = 0;
    }
  }

  void _start() {
    if (_running) return;

    final s = _step;
    if (s == null) return;

    if (s.durationSeconds <= 0) {
      // Manual step: running state doesn't do anything.
      setState(() => _running = true);
      return;
    }

    setState(() => _running = true);
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (!_running) return;

      if (_remainingSeconds <= 1) {
        setState(() => _remainingSeconds = 0);
        _advance(auto: true);
        return;
      }

      setState(() => _remainingSeconds -= 1);
    });
  }

  void _pause() {
    if (!_running) return;
    setState(() => _running = false);
  }

  void _resetStep() {
    setState(() {
      _running = false;
      _syncRemainingWithStep();
    });
  }

  void _jumpTo(int index) {
    if (_steps.isEmpty) return;
    final next = index.clamp(0, _steps.length - 1);
    setState(() {
      _running = false;
      _stepIndex = next;
      _syncRemainingWithStep();
    });
  }

  void _advance({required bool auto}) {
    if (_steps.isEmpty) return;

    final last = _stepIndex >= _steps.length - 1;
    if (last) {
      _timer?.cancel();
      setState(() {
        _running = false;
        _remainingSeconds = 0;
      });
      if (auto) {
        SystemSound.play(SystemSoundType.alert);
      }
      return;
    }

    if (auto) {
      SystemSound.play(SystemSoundType.click);
    }

    setState(() {
      _stepIndex += 1;
      _syncRemainingWithStep();
    });

    // Auto-continue only if we were running.
    if (_running && (_step?.durationSeconds ?? 0) > 0) {
      // keep running; timer tick will continue
    } else {
      setState(() => _running = false);
    }
  }

  void _back() {
    if (_steps.isEmpty) return;
    if (_stepIndex == 0) return;
    setState(() {
      _running = false;
      _stepIndex -= 1;
      _syncRemainingWithStep();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = _step;
    final finished = _steps.isNotEmpty && _stepIndex == _steps.length - 1 && (_remainingSeconds == 0) && !_running;

    return CyberCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Icon(LucideIcons.timer, size: 18, color: AppTheme.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  widget.title,
                  style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (widget.onClose != null)
                IconButton(
                  tooltip: 'Close',
                  onPressed: widget.onClose,
                  icon: const Icon(LucideIcons.x, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (s == null) ...[
            Text(
              'No exercises to time today.',
              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95)),
            ),
          ] else ...[
            Container(
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.borderColor.withValues(alpha: 0.35)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          s.exercise.name,
                          style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Set ${s.setIndex}/${s.setCount}',
                        style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (s.durationSeconds > 0) ...[
                    Text(
                      _WorkoutTimerStep._mmss(_remainingSeconds),
                      textAlign: TextAlign.center,
                      style: AppTheme.tabularFigures(
                        const TextStyle(
                          color: AppTheme.primary,
                          fontSize: 40,
                          fontWeight: FontWeight.w900,
                          height: 1.0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        minHeight: 8,
                        backgroundColor: AppTheme.cardBg,
                        color: AppTheme.primary,
                        value: s.durationSeconds <= 0 ? 0 : (1 - (_remainingSeconds / s.durationSeconds)).clamp(0.0, 1.0),
                      ),
                    ),
                  ] else ...[
                    Text(
                      s.subtitle,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 18),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'This step has no timer. Tap Next when done.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                    ),
                  ],
                  if ((s.exercise.description ?? '').trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      (s.exercise.description ?? '').trim(),
                      style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.92), fontSize: 12, height: 1.25),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous',
                  onPressed: _stepIndex == 0 ? null : _back,
                  icon: const Icon(LucideIcons.chevronLeft),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: CyberButton(
                    text: _running ? 'Pause' : 'Start',
                    variant: _running ? CyberButtonVariant.outline : CyberButtonVariant.primary,
                    onPressed: finished
                        ? null
                        : () {
                            if (_running) {
                              _pause();
                            } else {
                              _start();
                            }
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CyberButton(
                    text: finished ? 'Done' : 'Next',
                    variant: CyberButtonVariant.outline,
                    onPressed: finished ? null : () => _advance(auto: false),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Reset set',
                  onPressed: finished ? null : _resetStep,
                  icon: const Icon(LucideIcons.rotateCcw),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Step ${_stepIndex + 1} / ${_steps.length}',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
            ),
            const SizedBox(height: 10),
            if (_steps.length > 1)
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemBuilder: (context, i) {
                    final st = _steps[i];
                    final active = i == _stepIndex;
                    return InkWell(
                      onTap: () => _jumpTo(i),
                      child: Container(
                        width: 200,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: active ? AppTheme.primary.withValues(alpha: 0.14) : AppTheme.background,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: active
                                ? AppTheme.primary.withValues(alpha: 0.65)
                                : AppTheme.borderColor.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              st.exercise.name,
                              style: TextStyle(
                                color: AppTheme.textPrimary,
                                fontWeight: active ? FontWeight.w800 : FontWeight.w700,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Set ${st.setIndex}/${st.setCount} • ${st.subtitle}',
                              style: TextStyle(color: AppTheme.textSecondary.withValues(alpha: 0.95), fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  separatorBuilder: (context, index) => const SizedBox(width: 10),
                  itemCount: _steps.length,
                ),
              ),
          ],
        ],
      ),
    );
  }
}
