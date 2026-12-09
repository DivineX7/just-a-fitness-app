import 'package:flutter/rendering.dart' show SliverConstraints;
import 'package:material_ui/material_ui.dart';

import 'active_workout_page.dart';
import 'app_language.dart';
import 'device_data.dart';
import 'training_plan_data.dart';
import 'training_plan_editor.dart';
import 'workout_data.dart';
import 'workout_history_page.dart';

class TrainingPage extends StatefulWidget {
  const TrainingPage({
    super.key,
    required this.planStore,
    required this.workoutStore,
    this.deviceStore,
    required this.selectExercise,
    required this.openPlans,
    required this.visible,
    this.selectReplacement,
  });

  final TrainingPlanStore planStore;
  final WorkoutStore workoutStore;
  final DeviceStore? deviceStore;
  final Future<PlanExerciseSource?> Function(BuildContext) selectExercise;
  final Future<PlanExerciseSource?> Function(BuildContext, PlanExerciseSource)?
  selectReplacement;
  final VoidCallback openPlans;
  final bool visible;

  @override
  State<TrainingPage> createState() => _TrainingPageState();
}

class _TrainingPageState extends State<TrainingPage> {
  List<TrainingPlan> _plans = [];
  List<WorkoutSession> _history = const [];
  List<WorkoutHistoryEntry> _historyEntries = const [];
  WorkoutSession? _active;
  bool _loading = true;
  bool _workoutLoadFailed = false;
  bool _planLoadFailed = false;
  bool _opening = false;
  int _workoutLoadRevision = 0;

  @override
  void initState() {
    super.initState();
    if (widget.visible) _loadOverview();
  }

  @override
  void didUpdateWidget(TrainingPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible && !oldWidget.visible) {
      _loading = true;
      _loadOverview();
    }
  }

  Future<void> _loadOverview() async {
    await Future.wait([_loadPlans(), _loadWorkout()]);
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadPlans() async {
    try {
      final plans = await widget.planStore.load();
      if (!mounted) return;
      setState(() {
        _plans = plans;
        _planLoadFailed = false;
      });
    } catch (_) {
      if (mounted) setState(() => _planLoadFailed = true);
    }
  }

  Future<void> _loadWorkout() async {
    final revision = ++_workoutLoadRevision;
    try {
      final data = await widget.workoutStore.load();
      final entries = await loadWorkoutHistory(
        data.history,
        deviceStore: widget.deviceStore,
      );
      if (!mounted || revision != _workoutLoadRevision) return;
      setState(() {
        _active = data.active;
        _history = data.history;
        _historyEntries = entries;
        _workoutLoadFailed = false;
      });
    } catch (_) {
      if (mounted && revision == _workoutLoadRevision) {
        setState(() => _workoutLoadFailed = true);
      }
    }
  }

  Future<void> _openWorkout({
    TrainingPlan? plan,
    int dayIndex = 0,
    WorkoutSession? active,
  }) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final sessionName = plan == null || plan.days.length == 1
          ? plan?.name
          : '${plan.name} · ${trainingDayLabel(dayIndex)}';
      final session =
          active ??
          await widget.workoutStore.start(
            day: plan?.days[dayIndex],
            planId: plan?.id,
            sessionName: sessionName,
          );
      if (!mounted) return;
      _workoutLoadRevision++;
      setState(() {
        _active = session;
        _history = _history.where((item) => item.id != session.id).toList();
        _historyEntries = _historyEntries
            .where((entry) => entry.session.id != session.id)
            .toList();
      });
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ActiveWorkoutPage(
            store: widget.workoutStore,
            initialSession: session,
            selectExercise: widget.selectExercise,
            selectReplacement: widget.selectReplacement,
            history: _history,
          ),
        ),
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t(
                'Could not open the workout.',
                'Training konnte nicht geöffnet werden.',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) await _loadWorkout();
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openHistory() async {
    final resumed = await Navigator.of(context).push<WorkoutSession>(
      MaterialPageRoute(
        builder: (_) => WorkoutHistoryPage(
          store: widget.workoutStore,
          deviceStore: widget.deviceStore,
          onChanged: _loadWorkout,
        ),
      ),
    );
    if (mounted && resumed != null) await _openWorkout(active: resumed);
  }

  Future<void> _createPlan() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final saved = await TrainingPlanEditor.open(
        context,
        store: widget.planStore,
        selectExercise: widget.selectExercise,
      );
      if (mounted && saved != null) await _loadPlans();
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Widget _plannedDays(TrainingPlan plan) {
    final language = context.appLanguage;
    final multipleDays = plan.days.length > 1;
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (multipleDays)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                plan.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          for (final (index, day) in plan.days.indexed)
            if (day.exercises.isNotEmpty)
              ListTile(
                leading: const Icon(Icons.play_arrow_rounded),
                title: Text(
                  multipleDays
                      ? trainingDayLabel(index, language: language)
                      : plan.name,
                ),
                subtitle: Text(
                  multipleDays
                      ? day.exercises
                            .map(
                              (exercise) => exercise.source.nameFor(language),
                            )
                            .join(' · ')
                      : day.exercises.length == 1
                      ? language.text('1 exercise', '1 Übung')
                      : language.text(
                          '${day.exercises.length} exercises',
                          '${day.exercises.length} Übungen',
                        ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                onTap: _opening
                    ? null
                    : () => _openWorkout(plan: plan, dayIndex: index),
              ),
        ],
      ),
    );
  }

  Widget _loadError(String title) {
    return ListTile(
      title: Text(title),
      trailing: TextButton(
        onPressed: () {
          setState(() => _loading = true);
          _loadOverview();
        },
        child: Text(context.t('Try again', 'Erneut versuchen')),
      ),
    );
  }

  List<Widget> _startOptions(BuildContext context) {
    final availablePlans = _plans.where(
      (plan) => plan.days.any((day) => day.exercises.isNotEmpty),
    );
    final canStartPlanned = !_planLoadFailed && availablePlans.isNotEmpty;
    final active = _active;

    return [
      if (active != null)
        Card.filled(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  active.nameFor(context.appLanguage),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(context.t('Workout in progress', 'Laufendes Training')),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: _opening
                      ? null
                      : () => _openWorkout(active: active),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    context.t('Resume workout', 'Training fortsetzen'),
                  ),
                ),
              ],
            ),
          ),
        )
      else ...[
        if (canStartPlanned) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(
              context.t('Start from a plan', 'Training aus Plan starten'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final plan in availablePlans) _plannedDays(plan),
          OutlinedButton.icon(
            onPressed: _opening ? null : () => _openWorkout(),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              context.t('Start free workout', 'Freies Training starten'),
            ),
          ),
        ] else ...[
          FilledButton.icon(
            onPressed: _opening ? null : () => _openWorkout(),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(
              context.t('Start free workout', 'Freies Training starten'),
            ),
          ),
          const SizedBox(height: 8),
        ],
        if (_planLoadFailed)
          _loadError(
            context.t(
              'Could not load workout plans.',
              'Trainingspläne konnten nicht geladen werden.',
            ),
          )
        else if (_plans.isEmpty)
          OutlinedButton.icon(
            onPressed: _opening ? null : _createPlan,
            icon: const Icon(Icons.add_rounded),
            label: Text(
              context.t('Create workout plan', 'Trainingsplan erstellen'),
            ),
          )
        else if (!canStartPlanned)
          OutlinedButton(
            onPressed: widget.openPlans,
            child: Text(
              context.t('Edit workout plans', 'Trainingspläne bearbeiten'),
            ),
          ),
      ],
    ];
  }

  Widget _historyPreview(BuildContext context, SliverConstraints constraints) {
    final text = MediaQuery.textScalerOf(context);
    final headerHeight = 24 + text.scale(24);
    final rowHeight = 32 + text.scale(58);
    final heightBelowPlans =
        constraints.viewportMainAxisExtent - constraints.precedingScrollExtent;
    final limit = ((heightBelowPlans - headerHeight) / rowHeight).floor().clamp(
      1,
      3,
    );
    final showMore = _historyEntries.length > limit;

    return SliverList.list(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  context.t('History', 'Verlauf'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              if (showMore)
                IconButton.outlined(
                  tooltip: context.t(
                    'Open full history',
                    'Gesamten Verlauf öffnen',
                  ),
                  onPressed: _openHistory,
                  icon: const Icon(Icons.add_rounded),
                ),
            ],
          ),
        ),
        if (_historyEntries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              context.t(
                'Your completed workouts will appear here.',
                'Hier erscheinen deine abgeschlossenen Trainings.',
              ),
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
        for (final entry in _historyEntries.take(limit))
          WorkoutHistoryTile(
            entry: entry,
            history: _history,
            store: widget.workoutStore,
            onChanged: _loadWorkout,
            onResumed: (session) => _openWorkout(active: session),
          ),
      ],
    );
  }

  Widget _overview(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_workoutLoadFailed) {
      return _loadError(
        context.t(
          'Could not load workout data.',
          'Trainingsdaten konnten nicht geladen werden.',
        ),
      );
    }

    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          sliver: SliverList.list(children: _startOptions(context)),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          sliver: SliverLayoutBuilder(builder: _historyPreview),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(context.t('Workout', 'Training')),
        actions: const [AppLanguageButton()],
      ),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: _overview(context),
          ),
        ),
      ),
    );
  }
}
