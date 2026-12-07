import 'package:material_ui/material_ui.dart';

import 'active_workout_page.dart' show showWorkoutSetCorrection;
import 'device_data.dart';
import 'exercise_catalog.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';
import 'workout_measurements.dart';

Future<List<WorkoutHistoryEntry>> loadWorkoutHistory(
  List<WorkoutSession> history, {
  DeviceStore? deviceStore,
}) async {
  if (history.isEmpty) return const [];
  if (deviceStore == null) return _groupHistory(history).values.toList();

  try {
    final (devices, customExercises, catalog) = await (
      deviceStore.load(),
      deviceStore.loadCustomExercises(),
      ExerciseCatalog.load(),
    ).wait;
    final deviceById = {for (final device in devices) device.id: device};
    final customById = {
      for (final exercise in customExercises) exercise.id: exercise,
    };
    return _groupHistory(
      history,
      sourceInfo: (source) {
        final device = deviceById[source.deviceId];
        final exerciseId = source.exerciseId;
        final custom = customById[exerciseId];
        final exercise = catalog.find(exerciseId);
        final exerciseName = custom?.name ?? exercise?.name;
        final String name;
        if (device == null) {
          name = source.deviceId == null
              ? custom?.name ?? source.name
              : source.name;
        } else if (exerciseName != null &&
            exerciseId != null &&
            (device.exerciseIds.length != 1 ||
                !device.exerciseIds.contains(exerciseId))) {
          name = '$exerciseName · ${device.name}';
        } else {
          name = device.name;
        }
        return (
          name: name,
          searchLabels: [
            ?device?.name,
            ?device?.manufacturer,
            ?device?.model,
            ?exerciseName,
            ?exercise?.englishName,
            ?exercise?.equipment,
            ...?exercise?.aliases,
            ?custom?.equipment,
          ],
        );
      },
    ).values.toList();
  } catch (_) {
    return _groupHistory(history).values.toList();
  }
}

class WorkoutHistoryTile extends StatelessWidget {
  const WorkoutHistoryTile({
    super.key,
    required this.entry,
    required this.store,
    required this.onCorrected,
  });

  final WorkoutHistoryEntry entry;
  final WorkoutStore store;
  final VoidCallback onCorrected;

  @override
  Widget build(BuildContext context) {
    final count = entry.workoutsCount;
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: Tooltip(
          message: entry._sourceType,
          child: Icon(
            entry._key.deviceId != null
                ? Icons.precision_manufacturing_outlined
                : Icons.fitness_center_rounded,
          ),
        ),
        title: Text(entry.name),
        subtitle: Text(
          '${entry._latestValues}\n'
          '${_localDate(entry.latestAt)} · $count Training${count == 1 ? '' : 's'}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (_) => _SourceHistoryPage(
              source: entry,
              store: store,
              onCorrected: onCorrected,
            ),
          ),
        ),
      ),
    );
  }
}

class WorkoutHistoryPage extends StatefulWidget {
  const WorkoutHistoryPage({
    super.key,
    required this.store,
    this.deviceStore,
    this.onCorrected,
  });

  final WorkoutStore store;
  final DeviceStore? deviceStore;
  final VoidCallback? onCorrected;

  @override
  State<WorkoutHistoryPage> createState() => _WorkoutHistoryPageState();
}

class _WorkoutHistoryPageState extends State<WorkoutHistoryPage> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  late Future<List<WorkoutHistoryEntry>> _history = _loadHistory();

  Future<List<WorkoutHistoryEntry>> _loadHistory() async => loadWorkoutHistory(
    (await widget.store.load()).history,
    deviceStore: widget.deviceStore,
  );

  void _reloadHistory() {
    if (!mounted) return;
    setState(() {
      _history = _loadHistory();
    });
  }

  void _onCorrected() {
    _reloadHistory();
    widget.onCorrected?.call();
  }

  void _updateSearch() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(() {});
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Trainingsverlauf')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 680),
            child: FutureBuilder<List<WorkoutHistoryEntry>>(
              future: _history,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return ListTile(
                    title: const Text(
                      'Der Verlauf konnte nicht geladen werden.',
                    ),
                    trailing: TextButton(
                      onPressed: _reloadHistory,
                      child: const Text('Erneut versuchen'),
                    ),
                  );
                }
                if (!snapshot.hasData) return const CircularProgressIndicator();
                final entries = snapshot.requireData;
                if (entries.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Hier erscheinen deine abgeschlossenen Trainings.',
                    ),
                  );
                }
                return _results(entries);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _results(List<WorkoutHistoryEntry> entries) {
    final query = normalizeCatalogSearch(_search.text);
    final terms = query.split(' ');
    final matches = query.isEmpty
        ? entries
        : entries.where((entry) => entry._matches(terms)).toList();
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _search,
            onChanged: (_) => _updateSearch(),
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            decoration: InputDecoration(
              labelText: 'Verlauf durchsuchen',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Suche leeren',
                      icon: const Icon(Icons.clear_rounded),
                      onPressed: () {
                        _search.clear();
                        _updateSearch();
                      },
                    ),
            ),
          ),
        ),
        Expanded(
          child: matches.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Keine passenden Einträge im Verlauf.'),
                  ),
                )
              : Scrollbar(
                  controller: _scroll,
                  child: ListView.builder(
                    controller: _scroll,
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    itemCount: matches.length,
                    itemBuilder: (context, index) => WorkoutHistoryTile(
                      entry: matches[index],
                      store: widget.store,
                      onCorrected: _onCorrected,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

class _SourceHistoryPage extends StatefulWidget {
  const _SourceHistoryPage({
    required this.source,
    required this.store,
    required this.onCorrected,
  });

  final WorkoutHistoryEntry source;
  final WorkoutStore store;
  final VoidCallback onCorrected;

  @override
  State<_SourceHistoryPage> createState() => _SourceHistoryPageState();
}

class _SourceHistoryPageState extends State<_SourceHistoryPage> {
  late final _workouts = [...widget.source._workouts];
  bool _correcting = false;

  Future<void> _correctSet(int workoutIndex, int setIndex) async {
    if (_correcting) return;
    final workout = _workouts[workoutIndex];
    final entry = workout.sets[setIndex];
    final onCorrected = widget.onCorrected;
    setState(() => _correcting = true);
    try {
      final correction = await showWorkoutSetCorrection(
        context,
        set: entry.set,
        number: setIndex + 1,
        tracking: entry.source.tracking,
        loadMode: entry.source.loadMode,
      );
      if (!mounted || correction == null) return;
      final updated = await saveWorkoutSetValues(
        widget.store,
        workout.session.id,
        entry.exerciseEntryId,
        entry.set.id,
        entry.source.tracking,
        correction,
      );
      if (mounted) {
        final refreshed = _groupHistory([updated])[widget.source._key];
        if (refreshed != null) {
          setState(() => _workouts[workoutIndex] = refreshed._workouts.single);
        }
      }
      onCorrected();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Der Satz konnte nicht gespeichert werden.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _correcting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return PopScope(
      canPop: !_correcting,
      child: Scaffold(
        appBar: AppBar(title: Text(widget.source.name)),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: _workouts.length,
                itemBuilder: (context, workoutIndex) {
                  final workout = _workouts[workoutIndex];
                  return Card.filled(
                    color: colors.surfaceContainerLow,
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      children: [
                        ListTile(
                          title: Text(workout.session.name),
                          titleTextStyle: theme.textTheme.titleMedium,
                          subtitle: Text(
                            _localDateTime(workout.session.startedAt),
                          ),
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16),
                        for (var i = 0; i < workout.sets.length; i++)
                          ListTile(
                            title: Text('Satz ${i + 1}'),
                            subtitle: Text(
                              formatWorkoutSet(
                                workout.sets[i].set,
                                loadMode: workout.sets[i].source.loadMode,
                              ),
                            ),
                            trailing: Text(
                              'Korrigieren',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: _correcting ? null : colors.primary,
                              ),
                            ),
                            onTap: _correcting
                                ? null
                                : () => _correctSet(workoutIndex, i),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

typedef _SourceKey = ({String? exerciseId, String? deviceId});
typedef _RecordedSet = ({
  String exerciseEntryId,
  PlanExerciseSource source,
  WorkoutSet set,
});
typedef _HistoryWorkout = ({WorkoutSession session, List<_RecordedSet> sets});

class WorkoutHistoryEntry {
  WorkoutHistoryEntry._(
    this._key, {
    required this.name,
    this._searchLabels = const [],
  });

  final _SourceKey _key;
  final List<String> _searchLabels;
  final String name;
  final _workouts = <_HistoryWorkout>[];

  int get workoutsCount => _workouts.length;
  DateTime get latestAt => _workouts.first.session.startedAt;

  String get _sourceType => _key.deviceId != null
      ? 'Eigenes Gerät'
      : CustomExercise.isId(_key.exerciseId)
      ? 'Eigene Übung'
      : 'Katalogübung';

  String get _latestValues {
    final latest = _workouts.first.sets.last;
    return formatWorkoutSet(latest.set, loadMode: latest.source.loadMode);
  }

  late final _searchText = normalizeCatalogSearch(
    {
      name,
      _sourceType,
      ..._searchLabels,
      for (final workout in _workouts) ...[
        workout.session.name,
        _localDate(workout.session.startedAt),
        for (final item in workout.sets) item.source.name,
      ],
    }.join(' '),
  );

  bool _matches(List<String> terms) => terms.every(_searchText.contains);
}

typedef _SourceInfo = ({String name, List<String> searchLabels});

Map<_SourceKey, WorkoutHistoryEntry> _groupHistory(
  List<WorkoutSession> history, {
  _SourceInfo Function(PlanExerciseSource)? sourceInfo,
}) {
  final sources = <_SourceKey, WorkoutHistoryEntry>{};
  final ordered = [...history]
    ..sort(
      (a, b) => (b.completedAt ?? b.startedAt).compareTo(
        a.completedAt ?? a.startedAt,
      ),
    );
  for (final session in ordered) {
    for (final exercise in session.exercises) {
      final recorded = [
        for (final set in exercise.sets)
          if (set.completed)
            (exerciseEntryId: exercise.id, source: exercise.source, set: set),
      ];
      if (recorded.isEmpty) continue;
      final key = (
        exerciseId: exercise.source.exerciseId,
        deviceId: exercise.source.deviceId,
      );
      final source = sources.putIfAbsent(key, () {
        final info = sourceInfo?.call(exercise.source);
        return WorkoutHistoryEntry._(
          key,
          name: info?.name ?? exercise.source.name,
          searchLabels: info?.searchLabels ?? const [],
        );
      });
      if (source._workouts.isEmpty ||
          source._workouts.last.session.id != session.id) {
        source._workouts.add((session: session, sets: <_RecordedSet>[]));
      }
      source._workouts.last.sets.addAll(recorded);
    }
  }
  return sources;
}

String _localDate(DateTime value) {
  final date = value.toLocal();
  return '${_twoDigits(date.day)}.${_twoDigits(date.month)}.${date.year}';
}

String _localDateTime(DateTime value) {
  final date = value.toLocal();
  return '${_localDate(date)} · ${_twoDigits(date.hour)}:${_twoDigits(date.minute)} Uhr';
}

String _twoDigits(int number) => number.toString().padLeft(2, '0');
