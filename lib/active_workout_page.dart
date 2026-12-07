import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'exercise_tracking.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';
import 'workout_measurements.dart';
import 'workout_set_picker.dart';

export 'workout_measurements.dart' show WorkoutSetValues;

class ActiveWorkoutPage extends StatefulWidget {
  const ActiveWorkoutPage({
    super.key,
    required this.store,
    required this.initialSession,
    required this.selectExercise,
    this.selectReplacement,
    this.history = const [],
  });

  final WorkoutStore store;
  final WorkoutSession initialSession;
  final Future<PlanExerciseSource?> Function(BuildContext) selectExercise;
  final Future<PlanExerciseSource?> Function(BuildContext, PlanExerciseSource)?
  selectReplacement;
  final List<WorkoutSession> history;

  @override
  State<ActiveWorkoutPage> createState() => _ActiveWorkoutPageState();
}

class _ActiveWorkoutPageState extends State<ActiveWorkoutPage> {
  late WorkoutSession _session = widget.initialSession;
  final _setKeys = <(String, String), GlobalKey<_WorkoutSetRowState>>{};
  bool _busy = false;

  bool get _hasCompletedSet => _session.exercises.any(
    (exercise) => exercise.sets.any((set) => set.completed),
  );

  bool get _hasOpenSet => _session.exercises.any(
    (exercise) => exercise.sets.any((set) => !set.completed),
  );

  Future<void> _change(
    Future<WorkoutSession?> Function() operation, {
    bool close = false,
    String failure = 'Die Änderung konnte nicht gespeichert werden.',
  }) async {
    if (_busy) return;

    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final updated = await operation();
      if (!mounted) return;
      if (close) {
        Navigator.of(context).pop();
      } else if (updated != null) {
        final setIds = {
          for (final exercise in updated.exercises)
            for (final set in exercise.sets) (exercise.id, set.id),
        };
        _setKeys.removeWhere((ids, _) => !setIds.contains(ids));
        setState(() => _session = updated);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(failure)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickExercise({WorkoutExercise? replacement}) => _change(
    () async {
      final selectReplacement = widget.selectReplacement;
      final source = replacement != null && selectReplacement != null
          ? await selectReplacement(context, replacement.source)
          : await widget.selectExercise(context);
      if (!mounted || source == null) return null;
      if (replacement == null) {
        return widget.store.addExercise(_session.id, source);
      }
      return widget.store.swapExercise(_session.id, replacement.id, source);
    },
    failure: replacement == null
        ? 'Die Übung konnte nicht hinzugefügt werden.'
        : 'Das Gerät konnte nicht getauscht werden.',
  );

  Future<void> _addSet(WorkoutExercise exercise) async {
    final last = exercise.sets.lastOrNull;
    final row = last == null
        ? null
        : _setKeys[(exercise.id, last.id)]?.currentState;
    WorkoutSetValues? draft;
    if (last != null && !last.completed && row != null) {
      draft = row._readDraftForCopy();
      if (draft == null) {
        _revealSet(exercise.id, last.id);
        return;
      }
    }
    final useDraft =
        last != null &&
        draft != null &&
        draft !=
            (
              reps: last.reps,
              weightKg: last.weightKg,
              durationSeconds: last.durationSeconds,
              distanceKm: last.distanceKm,
            );
    await _appendSet(
      exercise,
      () => useDraft
          ? _copyCurrentSet(exercise, last, draft)
          : widget.store.addSet(_session.id, exercise.id),
      failure: 'Der Satz konnte nicht hinzugefügt werden.',
    );
  }

  Future<void> _appendSet(
    WorkoutExercise exercise,
    Future<WorkoutSession?> Function() operation, {
    required String failure,
  }) async {
    String? appendedId;
    await _change(() async {
      final updated = await operation();
      if (updated != null) {
        final sets = updated.exercises
            .firstWhere((entry) => entry.id == exercise.id)
            .sets;
        if (sets.length > exercise.sets.length) appendedId = sets.last.id;
      }
      return updated;
    }, failure: failure);
    if (mounted && appendedId != null) _revealSet(exercise.id, appendedId!);
  }

  void _revealSet(String exerciseId, String setId) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _setKeys[(exerciseId, setId)]?.currentContext;
      if (!mounted || target == null) return;
      unawaited(
        Scrollable.ensureVisible(
          target,
          duration: const Duration(milliseconds: 180),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ),
      );
    });
  }

  Future<WorkoutSession> _copyCurrentSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    WorkoutSetValues? draft,
  ) => widget.store.copyCurrentSet(
    _session.id,
    exercise.id,
    set.id,
    reps: draft?.reps,
    weightKg: draft?.weightKg,
    durationSeconds: draft?.durationSeconds,
    distanceKm: draft?.distanceKm,
    useDraftValues: draft != null,
  );

  Future<WorkoutSession?> _copyEarlierSet(WorkoutExercise exercise) async {
    final history = (await widget.store.load()).history;
    if (!mounted) return null;
    final selected = await showSavedWorkoutSetPicker(
      context,
      current: _session,
      exercise: exercise,
      history: history,
    );
    if (!mounted || selected == null) return null;
    return widget.store.copySet(
      _session.id,
      exercise.id,
      sourceSessionId: selected.sessionId,
      sourceSetId: selected.setId,
    );
  }

  Future<void> _saveSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    WorkoutSetValues values,
  ) => _change(() => _writeSet(exercise, set, values));

  Future<WorkoutSession> _writeSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    WorkoutSetValues values,
  ) => saveWorkoutSetValues(
    widget.store,
    _session.id,
    exercise.id,
    set.id,
    exercise.source.tracking,
    values,
  );

  Future<void> _correctSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    int number,
  ) => _change(() async {
    final values = await showWorkoutSetCorrection(
      context,
      set: set,
      number: number,
      tracking: exercise.source.tracking,
      loadMode: exercise.source.loadMode,
    );
    if (!mounted || values == null) return null;
    return _writeSet(exercise, set, values);
  });

  Future<void> _removeSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    int number,
  ) => _change(() async {
    if (set.completed) {
      final confirmed = await _confirmRemoval(
        title: 'Satz löschen?',
        message:
            'Satz $number von „${exercise.source.name}“ wird aus diesem Training gelöscht.',
        action: 'Satz löschen',
      );
      if (!mounted || !confirmed) return null;
    }
    return widget.store.removeSet(_session.id, exercise.id, set.id);
  }, failure: 'Der Satz konnte nicht gelöscht werden.');

  Future<void> _removeExercise(WorkoutExercise exercise) => _change(() async {
    final confirmed = await _confirmRemoval(
      title: 'Übung entfernen?',
      message:
          '„${exercise.source.name}“ und alle zugehörigen Sätze werden aus diesem Training entfernt.',
      action: 'Übung entfernen',
    );
    if (!mounted || !confirmed) return null;
    return widget.store.removeExercise(_session.id, exercise.id);
  }, failure: 'Die Übung konnte nicht entfernt werden.');

  Future<bool> _confirmRemoval({
    required String title,
    required String message,
    required String action,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) {
        final colors = Theme.of(context).colorScheme;
        return AlertDialog(
          title: Text(title),
          content: Text(message),
          scrollable: true,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Abbrechen'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: colors.error,
                foregroundColor: colors.onError,
              ),
              child: Text(action),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  Future<void> _configureRest() => _change(() async {
    const choices = [0, 30, 60, 90, 120, 180];
    final seconds = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Pausentimer'),
        content: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final choice in choices)
              ChoiceChip(
                label: Text(choice == 0 ? 'Aus' : _clockText(choice)),
                selected: _session.restSeconds == choice,
                onSelected: (_) => Navigator.of(context).pop(choice),
              ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Abbrechen'),
          ),
        ],
      ),
    );
    if (!mounted || seconds == null) return null;
    return widget.store.setRestSeconds(_session.id, seconds);
  });

  Future<void> _finish() => _change(
    () => widget.store.finish(_session.id),
    close: true,
    failure: 'Das Training konnte nicht abgeschlossen werden.',
  );

  Future<void> _discard() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Training verwerfen?'),
        content: const Text('Dabei werden die Sätze dieser Einheit gelöscht.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Verwerfen'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    await _change(
      () async {
        await widget.store.discard(_session.id);
        return null;
      },
      close: true,
      failure: 'Das Training konnte nicht verworfen werden.',
    );
  }

  @override
  Widget build(BuildContext context) {
    const finishLabel = Text('Training abschließen');
    final finish = _busy || !_hasCompletedSet ? null : _finish;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            _session.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          actions: [
            IconButton(
              tooltip: 'Pausentimer',
              onPressed: _busy ? null : _configureRest,
              icon: Icon(
                _session.restSeconds > 0
                    ? Icons.timer_outlined
                    : Icons.timer_off_outlined,
              ),
            ),
            PopupMenuButton<void>(
              enabled: !_busy,
              tooltip: 'Trainingsoptionen',
              itemBuilder: (context) => [
                PopupMenuItem(
                  onTap: _discard,
                  child: const Text('Training verwerfen'),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Column(
                children: [
                  if (MediaQuery.viewInsetsOf(context).bottom == 0)
                    _RestCountdown(
                      endsAt: _session.restEndsAt,
                      durationSeconds: _session.restSeconds,
                      extend: _busy
                          ? null
                          : () => _change(
                              () => widget.store.adjustRest(
                                _session.id,
                                seconds: 15,
                              ),
                            ),
                      skip: _busy
                          ? null
                          : () => _change(
                              () => widget.store.adjustRest(
                                _session.id,
                                skip: true,
                              ),
                            ),
                    ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                      children: [
                        for (final exercise in _session.exercises)
                          _exerciseCard(context, exercise),
                        if (_session.exercises.isEmpty)
                          FilledButton.icon(
                            onPressed: _busy ? null : () => _pickExercise(),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Übung oder Gerät hinzufügen'),
                          )
                        else
                          OutlinedButton.icon(
                            onPressed: _busy ? null : () => _pickExercise(),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Übung oder Gerät hinzufügen'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 648),
              child: SizedBox(
                width: double.infinity,
                child: _hasOpenSet || finish == null
                    ? OutlinedButton(onPressed: finish, child: finishLabel)
                    : FilledButton(onPressed: finish, child: finishLabel),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _exerciseCard(BuildContext context, WorkoutExercise exercise) {
    final source = exercise.source;
    final nextSet = exercise.sets.indexWhere((set) => !set.completed);
    final hasEarlierSets = widget.history.any(
      (session) => completedSetsForSource(session, source).isNotEmpty,
    );
    return Card(
      key: ValueKey(exercise.id),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 12, 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Text(
                        source.name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      if (nextSet >= 0)
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 48),
                          ),
                          onPressed: _busy
                              ? null
                              : () => _pickExercise(replacement: exercise),
                          icon: const Icon(Icons.swap_horiz_rounded),
                          label: const Text('Gerät tauschen'),
                        ),
                    ],
                  ),
                ),
                PopupMenuButton<bool>(
                  enabled: !_busy,
                  tooltip: 'Übungsoptionen',
                  onSelected: (_) => _removeExercise(exercise),
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: true,
                      child: Text('Übung aus Training entfernen'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          for (final (index, set) in exercise.sets.indexed) ...[
            const Divider(height: 1, indent: 16, endIndent: 16),
            _WorkoutSetRow(
              key: _setKeys.putIfAbsent((
                exercise.id,
                set.id,
              ), GlobalKey<_WorkoutSetRowState>.new),
              set: set,
              tracking: source.tracking,
              loadMode: source.loadMode,
              number: index + 1,
              emphasized: index == nextSet,
              onSave: _busy
                  ? null
                  : (values) => _saveSet(exercise, set, values),
              onCorrect: _busy
                  ? null
                  : () => _correctSet(exercise, set, index + 1),
              onCopy: _busy
                  ? null
                  : (draft) => _appendSet(
                      exercise,
                      () => _copyCurrentSet(exercise, set, draft),
                      failure: 'Der Satz konnte nicht kopiert werden.',
                    ),
              onRemove: _busy
                  ? null
                  : () => _removeSet(exercise, set, index + 1),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(48, 48),
                  ),
                  onPressed: _busy ? null : () => _addSet(exercise),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Satz hinzufügen'),
                ),
                if (hasEarlierSets)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: _busy
                        ? null
                        : () => _appendSet(
                            exercise,
                            () => _copyEarlierSet(exercise),
                            failure: 'Der Satz konnte nicht kopiert werden.',
                          ),
                    icon: const Icon(Icons.history_rounded),
                    label: const Text('Älteren Satz kopieren'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkoutSetRow extends StatefulWidget {
  const _WorkoutSetRow({
    super.key,
    required this.set,
    required this.tracking,
    required this.loadMode,
    required this.number,
    required this.emphasized,
    required this.onSave,
    required this.onCorrect,
    required this.onCopy,
    required this.onRemove,
  });

  final WorkoutSet set;
  final ExerciseTracking tracking;
  final ExerciseLoadMode loadMode;
  final int number;
  final bool emphasized;
  final ValueChanged<WorkoutSetValues>? onSave;
  final VoidCallback? onCorrect;
  final ValueChanged<WorkoutSetValues?>? onCopy;
  final VoidCallback? onRemove;

  @override
  State<_WorkoutSetRow> createState() => _WorkoutSetRowState();
}

class _WorkoutSetRowState extends State<_WorkoutSetRow>
    with AutomaticKeepAliveClientMixin {
  final _form = GlobalKey<FormState>();
  late final _inputs = _MeasurementInputs(widget.set);

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(_WorkoutSetRow oldWidget) {
    super.didUpdateWidget(oldWidget);
    _inputs.update(oldWidget.set, widget.set);
  }

  @override
  void dispose() {
    _inputs.dispose();
    super.dispose();
  }

  void _save() {
    if (widget.onSave == null || !(_form.currentState?.validate() ?? false)) {
      return;
    }
    widget.onSave!(_inputs.values(widget.tracking));
  }

  WorkoutSetValues? _readDraftForCopy() {
    final tracking = widget.tracking;
    final values = _inputs.values(tracking);
    final valid =
        (!tracking.usesReps || values.reps != null) &&
        (!tracking.usesWeight ||
            _validateWeight(_inputs.weight.text) == null) &&
        (!tracking.usesDuration ||
            values.durationSeconds != null ||
            _inputs.duration.text.trim().isEmpty) &&
        (!tracking.usesDistance ||
            values.distanceKm != null ||
            _inputs.distance.text.trim().isEmpty);
    if (valid) return values;
    _form.currentState?.validate();
    return null;
  }

  void _copy() {
    if (widget.set.completed) {
      widget.onCopy?.call(null);
      return;
    }
    final draft = _readDraftForCopy();
    if (draft != null) widget.onCopy?.call(draft);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    final set = widget.set;
    final previous = formatWorkoutMeasurements(
      reps: set.previousReps,
      weightKg: set.previousWeightKg,
      durationSeconds: set.previousDurationSeconds,
      distanceKm: set.previousDistanceKm,
      loadMode: widget.loadMode,
      weightFirst: widget.tracking.usesReps,
    );
    final label = 'Satz ${widget.number}';
    final theme = Theme.of(context);
    final copy = IconButton(
      tooltip: '$label kopieren',
      onPressed: widget.onCopy == null ? null : _copy,
      icon: const Icon(Icons.content_copy_rounded),
    );
    final remove = IconButton(
      tooltip: '$label löschen',
      onPressed: widget.onRemove,
      icon: const Icon(Icons.delete_outline_rounded),
    );
    if (set.completed) {
      final values = formatWorkoutSet(
        set,
        loadMode: widget.loadMode,
        weightFirst: widget.tracking.usesReps,
      );
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$label · $values', style: theme.textTheme.titleSmall),
                Text(
                  'Gespeichert',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
                if (previous.isNotEmpty)
                  Text('Zuletzt $previous', style: theme.textTheme.bodySmall),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                copy,
                TextButton(
                  style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: widget.onCorrect,
                  child: const Text('Korrigieren'),
                ),
                remove,
              ],
            ),
          ],
        ),
      );
    }

    final enabled = widget.onSave != null;
    final fields = _measurementFields(
      _inputs,
      widget.tracking,
      widget.loadMode,
      enabled: enabled,
      onSubmit: _save,
    );
    const saveLabel = Text('Satz speichern');
    const saveIcon = Icon(Icons.check_rounded);
    final save = enabled ? _save : null;
    final saveStyle = FilledButton.styleFrom(minimumSize: const Size(48, 48));

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: theme.textTheme.titleSmall)),
                copy,
                remove,
              ],
            ),
            if (previous.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Zuletzt $previous',
                  style: theme.textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, constraints) {
                if (fields.length == 1) return fields.single;
                final textScale =
                    MediaQuery.textScalerOf(context).scale(16) / 16;
                final labelWidth = 112 * textScale;
                final inputWidth = labelWidth + 32;
                if (constraints.maxWidth < 2 * inputWidth + 8) {
                  return Column(children: _separateFields(fields));
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: fields.first),
                    const SizedBox(width: 8),
                    Expanded(child: fields.last),
                  ],
                );
              },
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: widget.emphasized
                  ? FilledButton.icon(
                      style: saveStyle,
                      onPressed: save,
                      icon: saveIcon,
                      label: saveLabel,
                    )
                  : FilledButton.tonalIcon(
                      style: saveStyle,
                      onPressed: save,
                      icon: saveIcon,
                      label: saveLabel,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RestCountdown extends StatefulWidget {
  const _RestCountdown({
    required this.endsAt,
    required this.durationSeconds,
    required this.extend,
    required this.skip,
  });

  final DateTime? endsAt;
  final int durationSeconds;
  final VoidCallback? extend;
  final VoidCallback? skip;

  @override
  State<_RestCountdown> createState() => _RestCountdownState();
}

class _RestCountdownState extends State<_RestCountdown> {
  Timer? _timer;
  int _remaining = 0;

  @override
  void initState() {
    super.initState();
    _restartClock();
  }

  @override
  void didUpdateWidget(_RestCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.endsAt != oldWidget.endsAt ||
        widget.durationSeconds != oldWidget.durationSeconds) {
      _restartClock();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int _remainingSeconds() {
    final endsAt = widget.endsAt;
    if (endsAt == null || widget.durationSeconds == 0) return 0;
    final milliseconds = endsAt.difference(DateTime.now()).inMilliseconds;
    return milliseconds > 0 ? (milliseconds + 999) ~/ 1000 : 0;
  }

  void _restartClock() {
    _timer?.cancel();
    _remaining = _remainingSeconds();
    if (_remaining == 0) return;
    _timer = Timer.periodic(const Duration(milliseconds: 250), (timer) {
      final remaining = _remainingSeconds();
      if (remaining != _remaining) setState(() => _remaining = remaining);
      if (remaining == 0) timer.cancel();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining == 0) return const SizedBox.shrink();

    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      color: theme.colorScheme.secondaryContainer,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Pause ${_clockText(_remaining)}',
              style: theme.textTheme.titleMedium?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
            TextButton(onPressed: widget.extend, child: const Text('+15 Sek.')),
            TextButton(
              onPressed: widget.skip,
              child: const Text('Pause überspringen'),
            ),
          ],
        ),
      ),
    );
  }
}

Future<WorkoutSetValues?> showWorkoutSetCorrection(
  BuildContext context, {
  required WorkoutSet set,
  required int number,
  ExerciseTracking tracking = ExerciseTracking.weightReps,
  ExerciseLoadMode loadMode = ExerciseLoadMode.external,
}) => showDialog<WorkoutSetValues>(
  context: context,
  builder: (context) => _WorkoutSetCorrection(
    set: set,
    number: number,
    tracking: tracking,
    loadMode: loadMode,
  ),
);

class _WorkoutSetCorrection extends StatefulWidget {
  const _WorkoutSetCorrection({
    required this.set,
    required this.number,
    required this.tracking,
    required this.loadMode,
  });

  final WorkoutSet set;
  final int number;
  final ExerciseTracking tracking;
  final ExerciseLoadMode loadMode;

  @override
  State<_WorkoutSetCorrection> createState() => _WorkoutSetCorrectionState();
}

class _WorkoutSetCorrectionState extends State<_WorkoutSetCorrection> {
  final _form = GlobalKey<FormState>();
  late final _inputs = _MeasurementInputs(widget.set);

  @override
  void dispose() {
    _inputs.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(_inputs.values(widget.tracking));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Satz ${widget.number} korrigieren'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: _separateFields(
            _measurementFields(
              _inputs,
              widget.tracking,
              widget.loadMode,
              onSubmit: _submit,
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Änderung speichern'),
        ),
      ],
    );
  }
}

class _MeasurementInputs {
  _MeasurementInputs(WorkoutSet set)
    : reps = TextEditingController(text: set.reps?.toString()),
      weight = TextEditingController(text: workoutDecimalText(set.weightKg)),
      duration = TextEditingController(text: set.durationSeconds?.toString()),
      distance = TextEditingController(
        text: workoutDecimalText(set.distanceKm),
      );

  final TextEditingController reps;
  final TextEditingController weight;
  final TextEditingController duration;
  final TextEditingController distance;

  WorkoutSetValues values(ExerciseTracking tracking) => (
    reps: tracking.usesReps ? _positiveInt(reps.text) : null,
    weightKg: tracking.usesWeight ? _nonnegativeDecimal(weight.text) : null,
    durationSeconds: tracking.usesDuration ? _positiveInt(duration.text) : null,
    distanceKm: tracking.usesDistance ? _positiveDecimal(distance.text) : null,
  );

  void update(WorkoutSet previous, WorkoutSet current) {
    if (previous.reps != current.reps) {
      reps.text = current.reps?.toString() ?? '';
    }
    if (previous.weightKg != current.weightKg) {
      weight.text = workoutDecimalText(current.weightKg);
    }
    if (previous.durationSeconds != current.durationSeconds) {
      duration.text = current.durationSeconds?.toString() ?? '';
    }
    if (previous.distanceKm != current.distanceKm) {
      distance.text = workoutDecimalText(current.distanceKm);
    }
  }

  void dispose() {
    reps.dispose();
    weight.dispose();
    duration.dispose();
    distance.dispose();
  }
}

List<Widget> _measurementFields(
  _MeasurementInputs inputs,
  ExerciseTracking tracking,
  ExerciseLoadMode loadMode, {
  bool enabled = true,
  required VoidCallback onSubmit,
}) {
  Widget field({
    required TextEditingController controller,
    required String label,
    required FormFieldValidator<String> validate,
    bool decimal = false,
    bool optional = false,
    bool last = false,
  }) => TextFormField(
    controller: controller,
    enabled: enabled,
    keyboardType: TextInputType.numberWithOptions(decimal: decimal),
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onFieldSubmitted: last ? (_) => onSubmit() : null,
    decoration: InputDecoration(
      labelText: label,
      hintText: optional ? 'Optional' : null,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      errorMaxLines: 2,
    ),
    validator: validate,
  );

  Widget weight({required bool last}) => field(
    controller: inputs.weight,
    label: loadMode.weightLabel,
    validate: _validateWeight,
    decimal: true,
    optional: true,
    last: last,
  );

  return [
    if (tracking.usesReps && tracking.usesWeight) weight(last: false),
    if (tracking.usesReps)
      field(
        controller: inputs.reps,
        label: 'Wiederholungen',
        validate: _validateCount,
        last: true,
      ),
    if (tracking.usesDuration)
      field(
        controller: inputs.duration,
        label: 'Dauer (s)',
        validate: _validateCount,
        last: !tracking.usesWeight && !tracking.usesDistance,
      ),
    if (tracking.usesDistance)
      field(
        controller: inputs.distance,
        label: 'Strecke (km)',
        validate: _validateDistance,
        decimal: true,
        last: true,
      ),
    if (!tracking.usesReps && tracking.usesWeight) weight(last: true),
  ];
}

List<Widget> _separateFields(List<Widget> fields) => [
  for (final (index, field) in fields.indexed) ...[
    if (index > 0) const SizedBox(height: 12),
    field,
  ],
];

int? _positiveInt(String? value) {
  final number = int.tryParse(value?.trim() ?? '', radix: 10);
  return number != null && number > 0 ? number : null;
}

double? _nonnegativeDecimal(String? value) {
  final number = double.tryParse((value ?? '').trim().replaceAll(',', '.'));
  return number != null && number.isFinite && number >= 0 ? number : null;
}

double? _positiveDecimal(String? value) {
  final number = _nonnegativeDecimal(value);
  return number != null && number > 0 ? number : null;
}

String? _validateCount(String? value) =>
    _positiveInt(value) == null ? 'Ab 1' : null;

String? _validateDistance(String? value) =>
    _positiveDecimal(value) == null ? 'Mehr als 0 km' : null;

String? _validateWeight(String? value) {
  if (value == null ||
      value.trim().isEmpty ||
      _nonnegativeDecimal(value) != null) {
    return null;
  }
  return 'Ab 0';
}

String _clockText(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
