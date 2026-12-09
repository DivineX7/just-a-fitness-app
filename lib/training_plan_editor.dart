import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_language.dart';
import 'exercise_tracking.dart';
import 'training_plan_data.dart';
import 'workout_measurements.dart'
    show formatWorkoutMeasurements, workoutDecimalText;

class TrainingPlanEditor extends StatefulWidget {
  const TrainingPlanEditor({
    super.key,
    required this.store,
    required this.selectExercise,
    this.initialPlan,
  });

  final TrainingPlanStore store;
  final Future<PlanExerciseSource?> Function(BuildContext) selectExercise;
  final TrainingPlan? initialPlan;

  static Future<TrainingPlan?> open(
    BuildContext context, {
    required TrainingPlanStore store,
    required Future<PlanExerciseSource?> Function(BuildContext) selectExercise,
    TrainingPlan? initialPlan,
  }) {
    return Navigator.of(context).push<TrainingPlan>(
      MaterialPageRoute(
        builder: (_) => TrainingPlanEditor(
          store: store,
          selectExercise: selectExercise,
          initialPlan: initialPlan,
        ),
      ),
    );
  }

  @override
  State<TrainingPlanEditor> createState() => _TrainingPlanEditorState();
}

class _TrainingPlanEditorState extends State<TrainingPlanEditor> {
  late String _validName =
      widget.initialPlan?.name ?? context.t('Workout plan', 'Trainingsplan');
  late final _name = TextEditingController(text: widget.initialPlan?.name);
  late final _planId = widget.initialPlan?.id ?? newTrainingPlanId();
  late final _days = <TrainingDay>[...?widget.initialPlan?.days];
  TrainingPlan? _pending;
  TrainingPlan? _saved;
  Future<void>? _writing;
  bool _saveFailed = false;
  bool _closing = false;
  bool _editingExercise = false;

  bool get _busy => _closing || _editingExercise;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _nameChanged(String text) {
    final name = text.trim();
    if (name.isEmpty) return;
    _validName = name;
    _queueSave();
  }

  void _queueSave() {
    setState(() {
      _pending = TrainingPlan(
        id: _planId,
        name: _validName,
        days: List.unmodifiable(_days),
      );
      _saveFailed = false;
    });
    unawaited(_flush());
  }

  Future<void> _flush() {
    final store = widget.store;
    return _writing ??= Future<void>.microtask(() => _writePending(store))
        .whenComplete(() {
          _writing = null;
        });
  }

  Future<void> _writePending(TrainingPlanStore store) async {
    while (_pending != null) {
      final plan = _pending!;
      try {
        await store.save(plan);
      } catch (_) {
        if (!identical(_pending, plan)) continue;
        _saveFailed = true;
        if (mounted) setState(() {});
        return;
      }
      _saved = plan;
      if (identical(_pending, plan)) _pending = null;
    }
    _saveFailed = false;
    if (mounted) setState(() {});
  }

  Future<void> _close() async {
    if (_busy) return;
    FocusScope.of(context).unfocus();
    setState(() => _closing = true);
    if (_pending != null) await _flush();
    if (!mounted) return;
    if (_pending != null) {
      final leave = await _confirmDiscard(
        context,
        title: context.t(
          'Could not save changes',
          'Änderungen konnten nicht gespeichert werden',
        ),
        message: context.t(
          'Leaving now will discard your latest changes.',
          'Wenn du jetzt gehst, gehen deine letzten Änderungen verloren.',
        ),
      );
      if (!mounted) return;
      if (!leave) {
        setState(() => _closing = false);
        return;
      }
    }
    Navigator.of(context).pop(_saved);
  }

  void _addDay() {
    _days.add(
      TrainingDay(
        id: newTrainingPlanId(),
        name: trainingDayLabel(_days.length),
      ),
    );
    _queueSave();
  }

  void _updateDayExercises(int index, List<PlannedExercise> exercises) {
    final day = _days[index];
    _days[index] = TrainingDay(
      id: day.id,
      name: day.name,
      exercises: List.unmodifiable(exercises),
    );
    _queueSave();
  }

  Future<void> _editExercise(int dayIndex, [int? exerciseIndex]) async {
    if (_busy) return;

    final day = _days[dayIndex];
    final existing = exerciseIndex == null
        ? null
        : day.exercises[exerciseIndex];
    setState(() => _editingExercise = true);
    try {
      final source = existing?.source ?? await widget.selectExercise(context);
      if (!mounted || source == null) return;

      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => _ExerciseTargetsPage(
            source: source,
            initial: existing,
            onChanged: (exercise) {
              if (!mounted) return;
              final entries = [..._days[dayIndex].exercises];
              final index = entries.indexWhere(
                (item) => item.id == exercise.id,
              );
              if (index < 0) {
                entries.add(exercise);
              } else {
                entries[index] = exercise;
              }
              _updateDayExercises(dayIndex, entries);
            },
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.t(
              'Could not select the exercise.',
              'Übung konnte nicht ausgewählt werden.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _editingExercise = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_close());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.initialPlan == null
                ? context.t('New workout plan', 'Neuer Trainingsplan')
                : context.t('Edit workout plan', 'Trainingsplan bearbeiten'),
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  TextFormField(
                    controller: _name,
                    enabled: !_busy,
                    onChanged: _nameChanged,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: InputDecoration(
                      labelText: context.t('Plan name', 'Planname'),
                      hintText: _validName,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (var index = 0; index < _days.length; index++)
                    _dayCard(context, index),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _addDay,
                    icon: const Icon(Icons.add_rounded),
                    label: Text(context.t('Add session', 'Einheit hinzufügen')),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: _pending == null && _saved == null
            ? null
            : SafeArea(
                minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _saveFailed
                            ? context.t(
                                'Could not save changes',
                                'Änderungen konnten nicht gespeichert werden',
                              )
                            : _pending == null
                            ? context.t(
                                'Automatically saved',
                                'Automatisch gespeichert',
                              )
                            : context.t('Saving…', 'Wird gespeichert…'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    if (_saveFailed)
                      TextButton(
                        onPressed: _closing
                            ? null
                            : () {
                                setState(() => _saveFailed = false);
                                unawaited(_flush());
                              },
                        child: Text(context.t('Try again', 'Erneut versuchen')),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _dayCard(BuildContext context, int index) {
    final day = _days[index];
    return Card(
      key: ValueKey(day.id),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    trainingDayLabel(index, language: context.appLanguage),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: context.t('Remove session', 'Einheit entfernen'),
                  onPressed: _busy
                      ? null
                      : () {
                          _days.removeAt(index);
                          _queueSave();
                        },
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
          ),
          for (
            var exerciseIndex = 0;
            exerciseIndex < day.exercises.length;
            exerciseIndex++
          )
            _exerciseTile(day, index, exerciseIndex),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: TextButton.icon(
              onPressed: _busy ? null : () => _editExercise(index),
              icon: const Icon(Icons.add_rounded),
              label: Text(
                context.t(
                  'Add exercise or equipment',
                  'Übung oder Gerät hinzufügen',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _exerciseTile(TrainingDay day, int dayIndex, int exerciseIndex) {
    final exercise = day.exercises[exerciseIndex];
    final language = context.appLanguage;
    final sets = exercise.sets == 1
        ? language.text('1 set', '1 Satz')
        : language.text('${exercise.sets} sets', '${exercise.sets} Sätze');
    final loadMode = exercise.source.loadMode;
    final defaultTarget = exercise.defaultSetTarget;
    final measures = _formatTarget(defaultTarget, loadMode, language);
    final individualTargets = exercise.setTargets?.indexed.where(
      (entry) => !_sameTarget(entry.$2, defaultTarget),
    );
    final description = [
      measures.isEmpty ? sets : '$sets · $measures',
      if (individualTargets != null)
        for (final (index, target) in individualTargets.take(3))
          '${language.text('Set', 'Satz')} ${index + 1} · ${_formatTarget(target, loadMode, language)}',
      if (individualTargets != null && individualTargets.skip(3).isNotEmpty)
        language.text('More set targets', 'Weitere Satzvorgaben'),
    ].join('\n');
    return ListTile(
      key: ValueKey(exercise.id),
      title: Text(exercise.source.nameFor(language)),
      subtitle: Text(description),
      onTap: _busy ? null : () => _editExercise(dayIndex, exerciseIndex),
      trailing: IconButton(
        tooltip: language.text('Remove exercise', 'Übung entfernen'),
        onPressed: _busy
            ? null
            : () {
                final entries = [...day.exercises]..removeAt(exerciseIndex);
                _updateDayExercises(dayIndex, entries);
              },
        icon: const Icon(Icons.close_rounded),
      ),
    );
  }
}

class _ExerciseTargetsPage extends StatefulWidget {
  const _ExerciseTargetsPage({
    required this.source,
    required this.onChanged,
    this.initial,
  });

  final PlanExerciseSource source;
  final ValueChanged<PlannedExercise> onChanged;
  final PlannedExercise? initial;

  @override
  State<_ExerciseTargetsPage> createState() => _ExerciseTargetsPageState();
}

class _ExerciseTargetsPageState extends State<_ExerciseTargetsPage> {
  final _form = GlobalKey<FormState>();
  late final _id = widget.initial?.id ?? newTrainingPlanId();
  late PlannedExercise? _latest = widget.initial;
  bool _hasInvalidEdits = false;
  bool _confirming = false;
  late final _defaultTarget = PlannedSetTarget(
    reps: widget.source.tracking.usesReps ? 10 : null,
    durationSeconds:
        widget.source.tracking.usesDuration &&
            !widget.source.tracking.usesDistance
        ? 30
        : null,
  );
  late final _sets = [
    if (widget.initial case final initial?)
      for (var index = 0; index < initial.sets; index++)
        _TargetInputs(
          widget.source,
          initial.setTargets?[index] ?? initial.defaultSetTarget,
          language: context.appLanguage,
        )
    else
      _TargetInputs(
        widget.source,
        _defaultTarget,
        language: context.appLanguage,
      ),
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initial != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _publishTargets(edited: false);
    });
  }

  @override
  void dispose() {
    for (final set in _sets) {
      set.dispose();
    }
    super.dispose();
  }

  void _appendSet([_TargetInputs? source]) {
    final set =
        source?.copy() ??
        _TargetInputs(
          widget.source,
          _defaultTarget,
          language: context.appLanguage,
        );
    FocusScope.of(context).unfocus();
    setState(() => _sets.add(set));
    _publishTargets();
    _revealAfterLayout(() => GlobalObjectKey(set).currentContext);
  }

  void _removeSet(_TargetInputs set) {
    if (_sets.length == 1 || !_sets.contains(set)) return;
    FocusScope.of(context).unfocus();
    setState(() => _sets.remove(set));
    _publishTargets();
    WidgetsBinding.instance.addPostFrameCallback((_) => set.dispose());
  }

  void _revealAfterLayout(BuildContext? Function() findTarget) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final target = findTarget();
      if (target == null) return;
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 220),
        alignment: 0.1,
      );
    });
  }

  void _finish() {
    final invalid = _form.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      final field = invalid.first;
      _revealAfterLayout(() => field.mounted ? field.context : null);
      return;
    }

    _publishTargets();
    Navigator.pop(context);
  }

  Future<void> _close() async {
    if (_confirming) return;
    if (_hasInvalidEdits) {
      _confirming = true;
      final leave = await _confirmDiscard(
        context,
        title: context.t('Incomplete sets', 'Unvollständige Sätze'),
        message: context.t(
          'Leaving now will discard incomplete changes.',
          'Wenn du jetzt gehst, gehen unvollständige Änderungen verloren.',
        ),
      );
      if (!mounted) return;
      _confirming = false;
      if (!leave) return;
    }
    Navigator.pop(context);
  }

  void _publishTargets({bool edited = true}) {
    final valid = _sets.every((set) => set.isValid);
    _hasInvalidEdits = edited && !valid;
    if (!valid) return;

    final targets = _sets.map((set) => set.target).toList(growable: false);
    if (_matchesTargets(_latest, targets)) return;

    final initial = widget.initial;
    final first = targets.first;
    final exercise = _matchesTargets(initial, targets)
        ? initial!
        : PlannedExercise(
            id: _id,
            source: widget.source,
            sets: targets.length,
            reps: first.reps,
            targetWeightKg: first.weightKg,
            targetDurationSeconds: first.durationSeconds,
            targetDistanceKm: first.distanceKm,
            setTargets: List.unmodifiable(targets),
          );
    _latest = exercise;
    widget.onChanged(exercise);
  }

  bool _matchesTargets(
    PlannedExercise? exercise,
    List<PlannedSetTarget> targets,
  ) =>
      exercise != null &&
      exercise.sets == targets.length &&
      targets.indexed.every(
        (entry) => _sameTarget(
          entry.$2,
          exercise.setTargets?[entry.$1] ?? exercise.defaultSetTarget,
        ),
      );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop) unawaited(_close());
    },
    child: Scaffold(
      appBar: AppBar(title: Text(widget.source.nameFor(context.appLanguage))),
      body: SafeArea(
        top: false,
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: Form(
              key: _form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (index, set) in _sets.indexed)
                      _setCard(context, index, set),
                    OutlinedButton.icon(
                      onPressed: _appendSet,
                      icon: const Icon(Icons.add_rounded),
                      label: Text(context.t('Add set', 'Satz hinzufügen')),
                    ),
                  ],
                ),
              ),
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
              child: FilledButton(
                onPressed: _finish,
                child: Text(context.t('Done', 'Fertig')),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _setCard(BuildContext context, int index, _TargetInputs set) {
    final number = index + 1;
    final label = context.t('Set $number', 'Satz $number');
    return Card.filled(
      key: GlobalObjectKey(set),
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: context.t(
                    'Copy set $number',
                    'Satz $number kopieren',
                  ),
                  onPressed: () => _appendSet(set),
                  icon: const Icon(Icons.content_copy_rounded),
                ),
                if (_sets.length > 1)
                  IconButton(
                    tooltip: context.t(
                      'Remove set $number',
                      'Satz $number entfernen',
                    ),
                    onPressed: () => _removeSet(set),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            ...set.fields(context.appLanguage, _publishTargets),
          ],
        ),
      ),
    );
  }
}

class _TargetInputs {
  _TargetInputs(
    this._source,
    PlannedSetTarget target, {
    AppLanguage language = AppLanguage.english,
  }) : _reps = TextEditingController(text: target.reps?.toString()),
       _duration = TextEditingController(
         text: target.durationSeconds?.toString(),
       ),
       _distance = TextEditingController(
         text: workoutDecimalText(target.distanceKm, language: language),
       ),
       _weight = TextEditingController(
         text: workoutDecimalText(target.weightKg, language: language),
       );

  final PlanExerciseSource _source;
  final TextEditingController _reps;
  final TextEditingController _duration;
  final TextEditingController _distance;
  final TextEditingController _weight;

  _TargetInputs copy() => _TargetInputs(_source, const PlannedSetTarget())
    .._reps.text = _reps.text
    .._duration.text = _duration.text
    .._distance.text = _distance.text
    .._weight.text = _weight.text;

  bool get isValid {
    final tracking = _source.tracking;
    return (!tracking.usesReps || _validateCount(_reps.text) == null) &&
        (!tracking.usesDuration || _validateDuration(_duration.text) == null) &&
        (!tracking.usesDistance || _validateDistance(_distance.text) == null) &&
        (!tracking.usesWeight || _validateWeight(_weight.text) == null);
  }

  PlannedSetTarget get target {
    final tracking = _source.tracking;
    return PlannedSetTarget(
      reps: tracking.usesReps ? _positiveInt(_reps.text) : null,
      durationSeconds: tracking.usesDuration
          ? _positiveInt(_duration.text)
          : null,
      distanceKm: tracking.usesDistance
          ? _parseNonnegativeDecimal(_distance.text)
          : null,
      weightKg: tracking.usesWeight
          ? _parseNonnegativeDecimal(_weight.text)
          : null,
    );
  }

  void dispose() {
    _reps.dispose();
    _duration.dispose();
    _distance.dispose();
    _weight.dispose();
  }

  List<Widget> fields(AppLanguage language, VoidCallback onChanged) {
    final tracking = _source.tracking;
    final loadMode = _source.loadMode;
    final moreThanMainValue = tracking.usesDistance || tracking.usesWeight;
    return [
      if (tracking.usesReps)
        TextFormField(
          controller: _reps,
          onChanged: (_) => onChanged(),
          keyboardType: TextInputType.number,
          textInputAction: moreThanMainValue
              ? TextInputAction.next
              : TextInputAction.done,
          decoration: InputDecoration(
            labelText: language.text('Reps', 'Wiederholungen'),
          ),
          validator: (value) => _validateCount(value, language),
        ),
      if (tracking.usesDuration)
        TextFormField(
          controller: _duration,
          onChanged: (_) => onChanged(),
          keyboardType: TextInputType.number,
          textInputAction: moreThanMainValue
              ? TextInputAction.next
              : TextInputAction.done,
          decoration: InputDecoration(
            labelText: language.text('Target time (s)', 'Zielzeit (s)'),
            errorMaxLines: 2,
          ),
          validator: (value) => _validateDuration(value, language),
        ),
      if (tracking.usesDistance) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _distance,
          onChanged: (_) => onChanged(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: tracking.usesWeight
              ? TextInputAction.next
              : TextInputAction.done,
          decoration: InputDecoration(
            labelText: language.text(
              'Target distance (km)',
              'Zielstrecke (km)',
            ),
            errorMaxLines: 2,
          ),
          validator: (value) => _validateDistance(value, language),
        ),
      ],
      if (tracking.usesWeight) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _weight,
          onChanged: (_) => onChanged(),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: loadMode == ExerciseLoadMode.external
                ? language.text(
                    'Target weight (kg, optional)',
                    'Zielgewicht (kg, optional)',
                  )
                : loadMode.weightLabelFor(language),
            helperText: loadMode == ExerciseLoadMode.external
                ? null
                : 'Optional',
            errorMaxLines: 2,
          ),
          validator: (value) => _validateWeight(value, language),
        ),
      ],
    ];
  }
}

Future<bool> _confirmDiscard(
  BuildContext context, {
  required String title,
  required String message,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Keep editing', 'Weiter bearbeiten')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Discard', 'Verwerfen')),
          ),
        ],
      ),
    ) ??
    false;

String _formatTarget(
  PlannedSetTarget target,
  ExerciseLoadMode loadMode,
  AppLanguage language,
) => formatWorkoutMeasurements(
  reps: target.reps,
  weightKg: target.weightKg,
  durationSeconds: target.durationSeconds,
  distanceKm: target.distanceKm,
  loadMode: loadMode,
  language: language,
);

bool _sameTarget(PlannedSetTarget first, PlannedSetTarget second) =>
    first.reps == second.reps &&
    first.weightKg == second.weightKg &&
    first.durationSeconds == second.durationSeconds &&
    first.distanceKm == second.distanceKm;

int? _positiveInt(String? value) {
  final number = int.tryParse(value?.trim() ?? '', radix: 10);
  return number != null && number > 0 ? number : null;
}

String? _validateCount(
  String? value, [
  AppLanguage language = AppLanguage.english,
]) => _positiveInt(value) == null
    ? language.text(
        'Enter a whole number of 1 or more.',
        'Gib eine ganze Zahl ab 1 ein.',
      )
    : null;

String? _validateDuration(
  String? value, [
  AppLanguage language = AppLanguage.english,
]) => _positiveInt(value) == null
    ? language.text(
        'Enter a duration of at least 1 second.',
        'Gib eine Dauer ab 1 Sekunde ein.',
      )
    : null;

String? _validateDistance(
  String? value, [
  AppLanguage language = AppLanguage.english,
]) => (_parseNonnegativeDecimal(value ?? '') ?? 0) <= 0
    ? language.text(
        'Enter a distance greater than zero.',
        'Gib eine Strecke größer als 0 ein.',
      )
    : null;

String? _validateWeight(
  String? value, [
  AppLanguage language = AppLanguage.english,
]) {
  final text = value?.trim() ?? '';
  return text.isEmpty || _parseNonnegativeDecimal(text) != null
      ? null
      : language.text(
          'Enter a weight of zero or more.',
          'Gib ein Gewicht ab 0 ein.',
        );
}

double? _parseNonnegativeDecimal(String value) {
  final number = double.tryParse(value.trim().replaceAll(',', '.'));
  return number != null && number.isFinite && number >= 0 ? number : null;
}
