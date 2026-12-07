import 'package:material_ui/material_ui.dart';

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
  final _form = GlobalKey<FormState>();
  final _scroll = ScrollController();
  late final _name = TextEditingController(text: widget.initialPlan?.name);
  late final _planId = widget.initialPlan?.id ?? newTrainingPlanId();
  late final _days = <TrainingDay>[...?widget.initialPlan?.days];
  bool _saving = false;
  bool _editingExercise = false;

  bool get _busy => _saving || _editingExercise;

  @override
  void dispose() {
    _name.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_busy) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      if (_scroll.hasClients) {
        await _scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
      if (mounted) _form.currentState?.validate();
      return;
    }

    final plan = TrainingPlan(
      id: _planId,
      name: name,
      days: List.unmodifiable(_days),
    );
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await widget.store.save(plan);
      if (mounted) Navigator.of(context).pop(plan);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Trainingsplan konnte nicht gespeichert werden.'),
        ),
      );
    }
  }

  Future<void> _editDayName([int? index]) async {
    final day = index == null ? null : _days[index];
    final name = await showDialog<String>(
      context: context,
      builder: (context) => _DayNameDialog(initialName: day?.name),
    );
    if (!mounted || name == null) return;

    if (index == null) {
      setState(
        () => _days.add(TrainingDay(id: newTrainingPlanId(), name: name)),
      );
    } else {
      _updateDay(index, name: name);
    }
  }

  void _updateDay(int index, {String? name, List<PlannedExercise>? exercises}) {
    final day = _days[index];
    setState(() {
      _days[index] = TrainingDay(
        id: day.id,
        name: name ?? day.name,
        exercises: exercises ?? day.exercises,
      );
    });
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

      final exercise = await showDialog<PlannedExercise>(
        context: context,
        builder: (context) =>
            _ExerciseTargetsDialog(source: source, initial: existing),
      );
      if (!mounted || exercise == null) return;

      final entries = [...day.exercises];
      if (exerciseIndex == null) {
        entries.add(exercise);
      } else {
        entries[exerciseIndex] = exercise;
      }
      _updateDay(dayIndex, exercises: List.unmodifiable(entries));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Übung konnte nicht ausgewählt werden.')),
      );
    } finally {
      if (mounted) setState(() => _editingExercise = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(
            widget.initialPlan == null
                ? 'Neuer Trainingsplan'
                : 'Trainingsplan bearbeiten',
          ),
        ),
        body: SafeArea(
          top: false,
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: Form(
                key: _form,
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    TextFormField(
                      controller: _name,
                      enabled: !_busy,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(labelText: 'Planname'),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Gib dem Plan einen Namen.'
                          : null,
                    ),
                    const SizedBox(height: 16),
                    for (var index = 0; index < _days.length; index++)
                      _dayCard(context, index),
                    OutlinedButton.icon(
                      onPressed: _busy ? null : () => _editDayName(),
                      icon: const Icon(Icons.add_rounded),
                      label: const Text('Trainingstag hinzufügen'),
                    ),
                  ],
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
                  onPressed: _busy ? null : _save,
                  child: Text(_saving ? 'Speichert …' : 'Plan speichern'),
                ),
              ),
            ),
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
                    day.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Trainingstag umbenennen',
                  onPressed: _busy ? null : () => _editDayName(index),
                  icon: const Icon(Icons.edit_outlined),
                ),
                IconButton(
                  tooltip: 'Trainingstag entfernen',
                  onPressed: _busy
                      ? null
                      : () => setState(() => _days.removeAt(index)),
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
              label: const Text('Übung oder Gerät hinzufügen'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _exerciseTile(TrainingDay day, int dayIndex, int exerciseIndex) {
    final exercise = day.exercises[exerciseIndex];
    final sets = exercise.sets == 1 ? '1 Satz' : '${exercise.sets} Sätze';
    final loadMode = exercise.source.loadMode;
    final defaultTarget = exercise.defaultSetTarget;
    final measures = _formatTarget(defaultTarget, loadMode);
    final individualTargets = exercise.setTargets?.indexed.where(
      (entry) => !_sameTarget(entry.$2, defaultTarget),
    );
    final description = [
      measures.isEmpty ? sets : '$sets · $measures',
      if (individualTargets != null)
        for (final (index, target) in individualTargets.take(3))
          'Satz ${index + 1} · ${_formatTarget(target, loadMode)}',
      if (individualTargets != null && individualTargets.skip(3).isNotEmpty)
        'Weitere Satzvorgaben',
    ].join('\n');
    return ListTile(
      key: ValueKey(exercise.id),
      title: Text(exercise.source.name),
      subtitle: Text(description),
      onTap: _busy ? null : () => _editExercise(dayIndex, exerciseIndex),
      trailing: IconButton(
        tooltip: 'Übung entfernen',
        onPressed: _busy
            ? null
            : () {
                final entries = [...day.exercises]..removeAt(exerciseIndex);
                _updateDay(dayIndex, exercises: List.unmodifiable(entries));
              },
        icon: const Icon(Icons.close_rounded),
      ),
    );
  }
}

class _DayNameDialog extends StatefulWidget {
  const _DayNameDialog({this.initialName});

  final String? initialName;

  @override
  State<_DayNameDialog> createState() => _DayNameDialogState();
}

class _DayNameDialogState extends State<_DayNameDialog> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState?.validate() ?? false) {
      Navigator.of(context).pop(_name.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) {
    final adding = widget.initialName == null;
    return AlertDialog(
      title: Text(
        adding ? 'Trainingstag hinzufügen' : 'Trainingstag umbenennen',
      ),
      scrollable: true,
      content: Form(
        key: _form,
        child: TextFormField(
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _submit(),
          decoration: const InputDecoration(
            labelText: 'Name des Trainingstags',
          ),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Gib dem Trainingstag einen Namen.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(adding ? 'Hinzufügen' : 'Übernehmen'),
        ),
      ],
    );
  }
}

class _ExerciseTargetsDialog extends StatefulWidget {
  const _ExerciseTargetsDialog({required this.source, this.initial});

  final PlanExerciseSource source;
  final PlannedExercise? initial;

  @override
  State<_ExerciseTargetsDialog> createState() => _ExerciseTargetsDialogState();
}

class _ExerciseTargetsDialogState extends State<_ExerciseTargetsDialog> {
  final _form = GlobalKey<FormState>();
  late final _sets = TextEditingController(
    text: (widget.initial?.sets ?? 3).toString(),
  );
  late final _inputs = _TargetInputs(
    widget.source,
    widget.initial?.defaultSetTarget ??
        PlannedSetTarget(
          reps: widget.source.tracking.usesReps ? 10 : null,
          durationSeconds: widget.source.tracking.usesDistance ? null : 30,
        ),
  );
  late Map<int, PlannedSetTarget> _individual = {
    for (final (index, target)
        in widget.initial?.setTargets?.indexed ??
            const <(int, PlannedSetTarget)>[])
      if (!_sameTarget(target, widget.initial!.defaultSetTarget)) index: target,
  };
  late bool _useIndividualTargets = widget.initial?.setTargets != null;

  @override
  void dispose() {
    _sets.dispose();
    _inputs.dispose();
    super.dispose();
  }

  Future<void> _editIndividualTargets() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final count = _positiveInt(_sets.text)!;
    final defaults = _inputs.target;
    FocusScope.of(context).unfocus();
    final targets = await Navigator.of(context)
        .push<Map<int, PlannedSetTarget>>(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => _IndividualTargetsPage(
              source: widget.source,
              count: count,
              defaults: defaults,
              initial: _individual,
            ),
          ),
        );
    if (mounted && targets != null) {
      setState(() {
        _individual = targets;
        _useIndividualTargets = true;
      });
    }
  }

  void _resetIndividualTargets() {
    setState(() {
      _individual.clear();
      _useIndividualTargets = false;
    });
  }

  void _submit() {
    if (!(_form.currentState?.validate() ?? false)) return;
    final count = _positiveInt(_sets.text)!;
    final target = _inputs.target;
    Navigator.of(context).pop(
      PlannedExercise(
        id: widget.initial?.id ?? newTrainingPlanId(),
        source: widget.source,
        sets: count,
        reps: target.reps,
        targetDurationSeconds: target.durationSeconds,
        targetDistanceKm: target.distanceKm,
        targetWeightKg: target.weightKg,
        setTargets: _useIndividualTargets
            ? List.unmodifiable([
                for (var index = 0; index < count; index++)
                  _individual[index] ?? target,
              ])
            : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final count = _positiveInt(_sets.text) ?? 0;
    final individualCount = _individual.keys
        .where((index) => index < count)
        .length;
    return AlertDialog(
      title: Text(widget.source.name),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _sets,
              keyboardType: TextInputType.number,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(labelText: 'Sätze'),
              validator: _validateCount,
              onChanged: (_) => setState(() {}),
            ),
            ..._inputs.fields(_submit, leadingSpacing: true),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: _editIndividualTargets,
              icon: const Icon(Icons.tune_rounded),
              label: const Text('Zielwerte je Satz'),
            ),
            if (_useIndividualTargets) ...[
              Text(switch (individualCount) {
                0 => 'Satzvorgaben aktiv',
                1 => '1 Satz angepasst',
                _ => '$individualCount Sätze angepasst',
              }, style: Theme.of(context).textTheme.bodySmall),
              TextButton(
                onPressed: _resetIndividualTargets,
                child: const Text('Satzvorgaben zurücksetzen'),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(
            widget.initial == null
                ? 'Übung hinzufügen'
                : 'Zielwerte übernehmen',
          ),
        ),
      ],
    );
  }
}

class _IndividualTargetsPage extends StatefulWidget {
  const _IndividualTargetsPage({
    required this.source,
    required this.count,
    required this.defaults,
    required this.initial,
  });

  final PlanExerciseSource source;
  final int count;
  final PlannedSetTarget defaults;
  final Map<int, PlannedSetTarget> initial;

  @override
  State<_IndividualTargetsPage> createState() => _IndividualTargetsPageState();
}

class _IndividualTargetsPageState extends State<_IndividualTargetsPage> {
  late final _targets = {
    for (final entry in widget.initial.entries)
      if (entry.key < widget.count) entry.key: entry.value,
  };

  Future<void> _editSet(int index) async {
    final target = await showDialog<PlannedSetTarget>(
      context: context,
      builder: (_) => _SingleTargetDialog(
        source: widget.source,
        number: index + 1,
        initial: _targets[index] ?? widget.defaults,
      ),
    );
    if (!mounted || target == null) return;
    setState(() {
      if (_sameTarget(target, widget.defaults)) {
        _targets.remove(index);
      } else {
        _targets[index] = target;
      }
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Zielwerte je Satz')),
    body: SafeArea(
      top: false,
      bottom: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 12, 32, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.source.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Diese Zielwerte werden beim Trainingsstart übernommen.',
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                sliver: SliverList.builder(
                  itemCount: widget.count,
                  itemBuilder: (context, index) => Card.filled(
                    child: ListTile(
                      title: Text('Satz ${index + 1}'),
                      subtitle: Text(
                        _formatTarget(
                          _targets[index] ?? widget.defaults,
                          widget.source.loadMode,
                        ),
                      ),
                      trailing: const Icon(Icons.edit_outlined),
                      onTap: () => _editSet(index),
                    ),
                  ),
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
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _targets),
              child: const Text('Satzvorgaben übernehmen'),
            ),
          ),
        ),
      ),
    ),
  );
}

class _SingleTargetDialog extends StatefulWidget {
  const _SingleTargetDialog({
    required this.source,
    required this.number,
    required this.initial,
  });

  final PlanExerciseSource source;
  final int number;
  final PlannedSetTarget initial;

  @override
  State<_SingleTargetDialog> createState() => _SingleTargetDialogState();
}

class _SingleTargetDialogState extends State<_SingleTargetDialog> {
  final _form = GlobalKey<FormState>();
  late final _inputs = _TargetInputs(widget.source, widget.initial);

  @override
  void dispose() {
    _inputs.dispose();
    super.dispose();
  }

  void _submit() {
    if (_form.currentState?.validate() ?? false) {
      Navigator.pop(context, _inputs.target);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Satz ${widget.number} bearbeiten'),
    scrollable: true,
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: _inputs.fields(_submit),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Abbrechen'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Satz übernehmen')),
    ],
  );
}

class _TargetInputs {
  _TargetInputs(this._source, PlannedSetTarget target)
    : _reps = TextEditingController(text: target.reps?.toString()),
      _duration = TextEditingController(
        text: target.durationSeconds?.toString(),
      ),
      _distance = TextEditingController(
        text: workoutDecimalText(target.distanceKm),
      ),
      _weight = TextEditingController(
        text: workoutDecimalText(target.weightKg),
      );

  final PlanExerciseSource _source;
  final TextEditingController _reps;
  final TextEditingController _duration;
  final TextEditingController _distance;
  final TextEditingController _weight;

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

  List<Widget> fields(VoidCallback submit, {bool leadingSpacing = false}) {
    final tracking = _source.tracking;
    final loadMode = _source.loadMode;
    final moreThanMainValue = tracking.usesDistance || tracking.usesWeight;
    return [
      if (leadingSpacing) const SizedBox(height: 12),
      if (tracking.usesReps)
        TextFormField(
          controller: _reps,
          keyboardType: TextInputType.number,
          textInputAction: moreThanMainValue
              ? TextInputAction.next
              : TextInputAction.done,
          onFieldSubmitted: moreThanMainValue ? null : (_) => submit(),
          decoration: const InputDecoration(labelText: 'Wiederholungen'),
          validator: _validateCount,
        ),
      if (tracking.usesDuration)
        TextFormField(
          controller: _duration,
          keyboardType: TextInputType.number,
          textInputAction: moreThanMainValue
              ? TextInputAction.next
              : TextInputAction.done,
          onFieldSubmitted: moreThanMainValue ? null : (_) => submit(),
          decoration: const InputDecoration(
            labelText: 'Zielzeit (s)',
            errorMaxLines: 2,
          ),
          validator: (value) => _positiveInt(value) == null
              ? 'Gib eine Dauer ab 1 Sekunde ein.'
              : null,
        ),
      if (tracking.usesDistance) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _distance,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: tracking.usesWeight
              ? TextInputAction.next
              : TextInputAction.done,
          onFieldSubmitted: tracking.usesWeight ? null : (_) => submit(),
          decoration: const InputDecoration(
            labelText: 'Zielstrecke (km)',
            errorMaxLines: 2,
          ),
          validator: (value) =>
              (_parseNonnegativeDecimal(value ?? '') ?? 0) <= 0
              ? 'Gib eine Strecke größer als 0 ein.'
              : null,
        ),
      ],
      if (tracking.usesWeight) ...[
        const SizedBox(height: 12),
        TextFormField(
          controller: _weight,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => submit(),
          decoration: InputDecoration(
            labelText: loadMode == ExerciseLoadMode.external
                ? 'Zielgewicht (kg, optional)'
                : loadMode.weightLabel,
            helperText: loadMode == ExerciseLoadMode.external
                ? null
                : 'Optional',
            errorMaxLines: 2,
          ),
          validator: (value) {
            final text = value?.trim() ?? '';
            return text.isEmpty || _parseNonnegativeDecimal(text) != null
                ? null
                : 'Gib ein Gewicht ab 0 ein.';
          },
        ),
      ],
    ];
  }
}

String _formatTarget(PlannedSetTarget target, ExerciseLoadMode loadMode) =>
    formatWorkoutMeasurements(
      reps: target.reps,
      weightKg: target.weightKg,
      durationSeconds: target.durationSeconds,
      distanceKm: target.distanceKm,
      loadMode: loadMode,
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

String? _validateCount(String? value) =>
    _positiveInt(value) == null ? 'Gib eine ganze Zahl ab 1 ein.' : null;

double? _parseNonnegativeDecimal(String value) {
  final number = double.tryParse(value.trim().replaceAll(',', '.'));
  return number != null && number.isFinite && number >= 0 ? number : null;
}
