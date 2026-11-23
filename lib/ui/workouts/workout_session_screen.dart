import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/exercise_log.dart';
import '../../data/models/enums.dart';
import '../../data/models/workout_plan_item.dart';
import '../../providers/app_providers.dart';
import '../../providers/workout_providers.dart';

/// Интерактивная тренировка: подходы, отдых, секундомер удержаний.
class WorkoutSessionScreen extends ConsumerStatefulWidget {
  const WorkoutSessionScreen({
    super.key,
    required this.programDay,
    required this.entries,
    this.programName,
    this.day,
  });

  final int programDay;
  final String? programName;
  final List<WorkoutPlanEntry> entries;
  final String? day;

  @override
  ConsumerState<WorkoutSessionScreen> createState() =>
      _WorkoutSessionScreenState();
}

class _WorkoutSessionScreenState extends ConsumerState<WorkoutSessionScreen> {
  int? _sessionId;
  final List<ExerciseLog> _logs = [];
  int _exerciseIndex = 0;
  int _setIndex = 0;
  int _completedSets = 0;
  bool _loading = true;
  bool _finished = false;
  bool _savingLog = false;

  Timer? _holdTimer;
  int _holdMs = 0;
  bool _holding = false;

  Timer? _restTimer;
  int _restLeft = 0;

  final TextEditingController _reps = TextEditingController();

  int get _totalSets =>
      widget.entries.fold(0, (sum, entry) => sum + entry.item.sets);

  WorkoutPlanEntry? get _current {
    if (_exerciseIndex < 0 || _exerciseIndex >= widget.entries.length) {
      return null;
    }
    return widget.entries[_exerciseIndex];
  }

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _restTimer?.cancel();
    _reps.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    final database = ref.read(appDatabaseProvider);
    final session = await database.workouts.startSession(
      programDay: widget.programDay,
      day: widget.day,
    );
    final logs = session.id == null
        ? <ExerciseLog>[]
        : await database.workouts.logsForSession(session.id!);

    if (!mounted) return;
    setState(() {
      _sessionId = session.id;
      _logs
        ..clear()
        ..addAll(logs);
      _loading = false;
      _syncCursor();
    });
  }

  void _syncCursor() {
    var remaining = _logs.length;
    for (var index = 0; index < widget.entries.length; index++) {
      final sets = widget.entries[index].item.sets;
      if (remaining < sets) {
        _exerciseIndex = index;
        _setIndex = remaining;
        _completedSets = _logs.length;
        _finished = false;
        _reps.text = '${_targetReps(widget.entries[index])}';
        return;
      }
      remaining -= sets;
    }
    _exerciseIndex = widget.entries.length;
    _setIndex = 0;
    _completedSets = _logs.length;
    _finished = true;
  }

  int _targetReps(WorkoutPlanEntry entry) =>
      entry.item.targetReps ?? entry.exercise.targetReps ?? 10;

  int _targetSeconds(WorkoutPlanEntry entry) =>
      entry.item.targetSeconds ?? entry.exercise.targetSeconds ?? 30;

  Future<void> _completeSet({int? reps, int? holdSeconds}) async {
    final entry = _current;
    final sessionId = _sessionId;
    if (entry == null || sessionId == null || _savingLog) return;

    setState(() => _savingLog = true);

    final log = ExerciseLog(
      sessionId: sessionId,
      exerciseKey: entry.exercise.key,
      setIndex: _setIndex + 1,
      targetReps: entry.item.targetReps,
      reps: reps,
      holdSeconds: holdSeconds,
      completed: true,
      createdAt: DateTime.now(),
    );

    _logs.add(log);
    try {
      await ref
          .read(appDatabaseProvider)
          .workouts
          .replaceLogs(sessionId, _logs);
    } catch (_) {
      // Прогресс всё равно останется в памяти и сохранится следующим подходом.
    }

    if (!mounted) return;
    setState(() {
      _savingLog = false;
      _holding = false;
      _holdMs = 0;
      _holdTimer?.cancel();
      _syncCursor();
    });

    if (!_finished) {
      _startRest(_current?.item.restSeconds ?? 60);
    }
  }

  void _startRest(int seconds) {
    _restTimer?.cancel();
    setState(() => _restLeft = seconds);
    _restTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _restLeft--);
      if (_restLeft <= 0) {
        timer.cancel();
        setState(() => _restLeft = 0);
      }
    });
  }

  void _skipRest() {
    _restTimer?.cancel();
    setState(() => _restLeft = 0);
  }

  void _toggleHold() {
    if (_holding) {
      _holdTimer?.cancel();
      final seconds = (_holdMs / 1000).round().clamp(1, 600);
      setState(() => _holding = false);
      _completeSet(holdSeconds: seconds);
      return;
    }

    setState(() {
      _holding = true;
      _holdMs = 0;
    });
    _holdTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() => _holdMs += 50);
    });
  }

  Future<void> _finish() async {
    final sessionId = _sessionId;
    if (sessionId != null) {
      await ref.read(appDatabaseProvider).workouts.finishSession(sessionId);
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  Future<void> _confirmExit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Выйти из тренировки?'),
        content: const Text(
          'Отмеченные подходы уже сохранены. Вернуться можно в любой момент.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Остаться'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.programName ?? 'Тренировка'),
        leading: IconButton(
          tooltip: 'Выйти',
          onPressed: _confirmExit,
          icon: const Icon(Icons.close),
        ),
        actions: [
          TextButton(onPressed: _finish, child: const Text('Завершить')),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _finished
          ? _FinishedView(
              totalSets: _logs.length,
              onFinish: _finish,
              onBack: _confirmExit,
            )
          : _buildActive(theme),
    );
  }

  Widget _buildActive(ThemeData theme) {
    final entry = _current;
    if (entry == null) {
      return _FinishedView(
        totalSets: _logs.length,
        onFinish: _finish,
        onBack: _confirmExit,
      );
    }

    final progress = _totalSets == 0 ? 0.0 : _completedSets / _totalSets;
    final isHold = entry.exercise.kind != ExerciseKind.reps;
    final resting = _restLeft > 0;

    final coachNote = ref.watch(selectedCoachNoteProvider).asData?.value;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (coachNote != null && coachNote.trim().isNotEmpty) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tips_and_updates_outlined,
                  size: 18,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Тренер: $coachNote',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(value: progress, minHeight: 8),
        ),
        const SizedBox(height: 8),
        Text(
          'Упражнение ${_exerciseIndex + 1} из ${widget.entries.length} · '
          'подход ${_setIndex + 1} из ${entry.item.sets}',
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.exercise.name,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Цель: ${entry.targetLabel} · отдых ${entry.item.restSeconds} с',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  entry.exercise.description,
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
                ),
                if (entry.item.note != null && entry.item.note!.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    entry.item.note!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (resting)
          _RestView(
            secondsLeft: _restLeft,
            total: entry.item.restSeconds,
            onSkip: _skipRest,
          )
        else if (isHold)
          _HoldView(
            elapsedMs: _holdMs,
            holding: _holding,
            targetSeconds: _targetSeconds(entry),
            onToggle: _toggleHold,
          )
        else
          _RepsView(
            controller: _reps,
            targetReps: _targetReps(entry),
            busy: _savingLog,
            onDone: () {
              final value = int.tryParse(_reps.text.trim());
              _completeSet(reps: value == null || value <= 0 ? null : value);
            },
          ),
      ],
    );
  }
}

class _RepsView extends StatelessWidget {
  const _RepsView({
    required this.controller,
    required this.targetReps,
    required this.busy,
    required this.onDone,
  });

  final TextEditingController controller;
  final int targetReps;
  final bool busy;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
          decoration: InputDecoration(
            labelText: 'Повторы',
            helperText: 'План: $targetReps',
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: busy ? null : onDone,
          icon: const Icon(Icons.check, size: 20),
          label: Text(busy ? 'Сохраняем…' : 'Подход выполнен'),
        ),
      ],
    );
  }
}

class _HoldView extends StatelessWidget {
  const _HoldView({
    required this.elapsedMs,
    required this.holding,
    required this.targetSeconds,
    required this.onToggle,
  });

  final int elapsedMs;
  final bool holding;
  final int targetSeconds;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seconds = elapsedMs / 1000;
    final progress = targetSeconds <= 0
        ? 0.0
        : (seconds / targetSeconds).clamp(0.0, 1.0);

    return Column(
      children: [
        SizedBox(
          width: 170,
          height: 170,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 170,
                height: 170,
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 10,
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    seconds.toStringAsFixed(1),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'из $targetSeconds с',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onToggle,
          icon: Icon(holding ? Icons.stop : Icons.play_arrow),
          label: Text(holding ? 'Стоп и засчитать' : 'Старт удержания'),
        ),
      ],
    );
  }
}

class _RestView extends StatelessWidget {
  const _RestView({
    required this.secondsLeft,
    required this.total,
    required this.onSkip,
  });

  final int secondsLeft;
  final int total;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = total <= 0 ? 0.0 : secondsLeft / total;

    return Card(
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Text(
              'Отдых',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: 130,
              height: 130,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: 130,
                    height: 130,
                    child: CircularProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      strokeWidth: 9,
                      backgroundColor: theme.colorScheme.onPrimaryContainer
                          .withValues(alpha: 0.15),
                      valueColor: AlwaysStoppedAnimation<Color>(
                        theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
                  Text(
                    '$secondsLeft',
                    style: theme.textTheme.headlineLarge?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onSkip,
              child: const Text('Пропустить отдых'),
            ),
          ],
        ),
      ),
    );
  }
}

class _FinishedView extends StatelessWidget {
  const _FinishedView({
    required this.totalSets,
    required this.onFinish,
    required this.onBack,
  });

  final int totalSets;
  final Future<void> Function() onFinish;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.emoji_events_outlined,
              size: 46,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              'Все подходы отмечены',
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              'Подходов: $totalSets. Завершите тренировку, чтобы сохранить '
              'время и результат.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => onFinish(),
              child: const Text('Завершить тренировку'),
            ),
            const SizedBox(height: 6),
            TextButton(onPressed: onBack, child: const Text('Выйти')),
          ],
        ),
      ),
    );
  }
}
