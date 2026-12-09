import 'package:material_ui/material_ui.dart';

import 'active_workout_page.dart' show showWorkoutSetCorrection;
import 'app_language.dart';
import 'device_data.dart';
import 'exercise_catalog.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';
import 'workout_measurements.dart';
import 'workout_progress.dart';
import 'workout_progress_panel.dart';

Future<List<WorkoutHistoryEntry>> loadWorkoutHistory(
  List<WorkoutSession> history, {
  DeviceStore? deviceStore,
}) async {
  if (history.isEmpty) return const [];
  if (deviceStore == null) return _buildHistory(history);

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
    return _buildHistory(
      history,
      sourceInfo: (source) {
        final device = deviceById[source.deviceId];
        final exerciseId = source.exerciseId;
        final custom = customById[exerciseId];
        final exercise = catalog.find(exerciseId);
        String nameFor(AppLanguage language) {
          if (device == null) {
            return (source.deviceId == null ? custom?.name : null) ??
                source.nameFor(language);
          }
          final exerciseName = custom?.name ?? exercise?.nameFor(language);
          if (exerciseName != null &&
              exerciseId != null &&
              (device.exerciseIds.length != 1 ||
                  !device.exerciseIds.contains(exerciseId))) {
            return '$exerciseName · ${device.name}';
          }
          return device.name;
        }

        return (
          englishName: nameFor(AppLanguage.english),
          germanName: nameFor(AppLanguage.german),
          searchLabels: [
            ?device?.name,
            ?device?.manufacturer,
            ?device?.model,
            ?custom?.name,
            ?exercise?.englishName,
            ?exercise?.name,
            ?exercise?.equipment,
            ?exercise?.displayEquipment,
            ...?exercise?.aliases,
            ?custom?.equipment,
          ],
        );
      },
    );
  } catch (_) {
    return _buildHistory(history);
  }
}

class WorkoutHistoryTile extends StatelessWidget {
  const WorkoutHistoryTile({
    super.key,
    required this.entry,
    required this.history,
    required this.store,
    required this.onChanged,
    this.onResumed,
  });

  final WorkoutHistoryEntry entry;
  final List<WorkoutSession> history;
  final WorkoutStore store;
  final VoidCallback onChanged;
  final ValueChanged<WorkoutSession>? onResumed;

  Future<void> _open(BuildContext context) async {
    final resumed = await Navigator.of(context).push<WorkoutSession>(
      MaterialPageRoute(
        builder: (_) => _WorkoutHistoryDetailPage(
          entry: entry,
          history: history,
          store: store,
          onChanged: onChanged,
        ),
      ),
    );
    if (resumed == null) return;
    onChanged();
    onResumed?.call(resumed);
  }

  @override
  Widget build(BuildContext context) {
    final language = context.appLanguage;
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        leading: const Icon(Icons.history_rounded),
        title: Text(entry.session.nameFor(language)),
        subtitle: Text(
          '${formatWorkoutDateTime(entry._completedAt, language: language)}\n${entry._summary(language)}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => _open(context),
      ),
    );
  }
}

class WorkoutHistoryPage extends StatefulWidget {
  const WorkoutHistoryPage({
    super.key,
    required this.store,
    this.deviceStore,
    this.onChanged,
  });

  final WorkoutStore store;
  final DeviceStore? deviceStore;
  final VoidCallback? onChanged;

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

  void _onChanged() {
    if (!mounted) return;
    _reloadHistory();
    widget.onChanged?.call();
  }

  void _onResumed(WorkoutSession session) {
    if (!mounted) return;
    final navigator = Navigator.of(context);
    if (ModalRoute.of(context)?.isCurrent == true && navigator.canPop()) {
      navigator.pop(session);
    }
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
      appBar: AppBar(
        title: Text(context.t('Workout history', 'Trainingsverlauf')),
      ),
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
                    title: Text(
                      context.t(
                        'Could not load workout history.',
                        'Der Trainingsverlauf konnte nicht geladen werden.',
                      ),
                    ),
                    trailing: TextButton(
                      onPressed: _reloadHistory,
                      child: Text(context.t('Try again', 'Erneut versuchen')),
                    ),
                  );
                }
                if (!snapshot.hasData) return const CircularProgressIndicator();
                final entries = snapshot.requireData;
                if (entries.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.t(
                        'Completed workouts will appear here.',
                        'Abgeschlossene Trainings erscheinen hier.',
                      ),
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
    final history = [for (final entry in entries) entry.session];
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
              labelText: context.t('Search history', 'Verlauf durchsuchen'),
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: context.t('Clear search', 'Suche löschen'),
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
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      context.t(
                        'No matching workouts.',
                        'Keine passenden Trainings.',
                      ),
                    ),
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
                      history: history,
                      store: widget.store,
                      onChanged: _onChanged,
                      onResumed: _onResumed,
                    ),
                  ),
                ),
        ),
      ],
    );
  }
}

enum _WorkoutHistoryAction { editCompletion, resume, delete }

class _WorkoutHistoryDetailPage extends StatefulWidget {
  const _WorkoutHistoryDetailPage({
    required this.entry,
    required this.history,
    required this.store,
    required this.onChanged,
  });

  final WorkoutHistoryEntry entry;
  final List<WorkoutSession> history;
  final WorkoutStore store;
  final VoidCallback onChanged;

  @override
  State<_WorkoutHistoryDetailPage> createState() =>
      _WorkoutHistoryDetailPageState();
}

class _WorkoutHistoryDetailPageState extends State<_WorkoutHistoryDetailPage> {
  late WorkoutSession _session = widget.entry.session;
  late WorkoutProgress _progress = analyzeWorkoutProgress(
    _session,
    widget.history,
  );
  bool _busy = false;

  Future<void> _runAction(
    Future<void> Function() action,
    String failure,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      final message = switch (error) {
        StateError(:final message)
            when context.appLanguage == AppLanguage.english =>
          message,
        StateError(message: 'A workout is already in progress.') =>
          'Es läuft bereits ein Training.',
        StateError(message: 'Completed workout not found.') =>
          'Das abgeschlossene Training wurde nicht gefunden.',
        StateError(message: 'Set not found.') =>
          'Der Satz wurde nicht gefunden.',
        StateError(message: 'This set has not been completed.') =>
          'Dieser Satz ist noch nicht abgeschlossen.',
        _ => failure,
      };
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _update(WorkoutSession session) {
    if (mounted) {
      final progress = analyzeWorkoutProgress(session, widget.history);
      setState(() {
        _session = session;
        _progress = progress;
      });
    }
    widget.onChanged();
  }

  Future<void> _correctSet(
    WorkoutExercise exercise,
    WorkoutSet set,
    int number,
  ) => _runAction(
    () async {
      final source = exercise.source;
      final values = await showWorkoutSetCorrection(
        context,
        set: set,
        number: number,
        tracking: source.tracking,
        loadMode: source.loadMode,
      );
      if (!mounted || values == null) return;
      _update(
        await saveWorkoutSetValues(
          widget.store,
          _session.id,
          exercise.id,
          set.id,
          source.tracking,
          values,
        ),
      );
    },
    context.t(
      'Could not save the set.',
      'Der Satz konnte nicht gespeichert werden.',
    ),
  );

  Future<void> _editCompletion() => _runAction(
    () async {
      final timestamp = await showDialog<DateTime>(
        context: context,
        builder: (context) => _CompletionTimeDialog(
          startedAt: _session.startedAt,
          completedAt: _session.completedAt ?? _session.startedAt,
        ),
      );
      if (!mounted || timestamp == null) return;
      _update(await widget.store.updateCompletionTime(_session.id, timestamp));
    },
    context.t(
      'Could not save the completion time.',
      'Die Abschlusszeit konnte nicht gespeichert werden.',
    ),
  );

  Future<void> _deleteWorkout() => _runAction(
    () async {
      final name = _session.nameFor(context.appLanguage);
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: Text(context.t('Delete workout?', 'Training löschen?')),
          content: Text(
            context.t(
              '“$name” and its sets will be deleted from your history.',
              '„$name“ und alle zugehörigen Sätze werden aus deinem Verlauf gelöscht.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.t('Cancel', 'Abbrechen')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
              ),
              child: Text(context.t('Delete workout', 'Training löschen')),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      await widget.store.deleteCompletedWorkout(_session.id);
      widget.onChanged();
      if (mounted) Navigator.of(context).pop();
    },
    context.t(
      'Could not delete the workout.',
      'Das Training konnte nicht gelöscht werden.',
    ),
  );

  Future<void> _resumeWorkout() => _runAction(
    () async {
      final updated = await widget.store.reopenWorkout(_session.id);
      if (mounted) Navigator.of(context).pop(updated);
    },
    context.t(
      'Could not resume the workout.',
      'Das Training konnte nicht fortgesetzt werden.',
    ),
  );

  void _handleAction(_WorkoutHistoryAction action) {
    switch (action) {
      case _WorkoutHistoryAction.editCompletion:
        _editCompletion();
      case _WorkoutHistoryAction.resume:
        _resumeWorkout();
      case _WorkoutHistoryAction.delete:
        _deleteWorkout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.appLanguage;
    final entry = WorkoutHistoryEntry._(_session, widget.entry._sources);
    final exercises = entry._completedExercises;
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_session.nameFor(language)),
          actions: [
            PopupMenuButton<_WorkoutHistoryAction>(
              enabled: !_busy,
              tooltip: language.text('Workout options', 'Trainingsoptionen'),
              onSelected: _handleAction,
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _WorkoutHistoryAction.editCompletion,
                  child: Text(
                    language.text(
                      'Edit completion time',
                      'Abschlusszeit bearbeiten',
                    ),
                  ),
                ),
                PopupMenuItem(
                  value: _WorkoutHistoryAction.resume,
                  child: Text(
                    language.text('Resume workout', 'Training fortsetzen'),
                  ),
                ),
                PopupMenuItem(
                  value: _WorkoutHistoryAction.delete,
                  child: Text(
                    language.text('Delete workout', 'Training löschen'),
                  ),
                ),
              ],
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 680),
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                itemCount: exercises.length + 1,
                itemBuilder: (context, index) {
                  if (index == 0) {
                    final date = formatWorkoutDateTime(
                      entry._completedAt,
                      language: language,
                    );
                    final completed = language.text(
                      'Completed on $date',
                      'Abgeschlossen am $date',
                    );
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                          child: Text(
                            '$completed\n${entry._summary(language)}',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        WorkoutProgressPanel(progress: _progress),
                        const SizedBox(height: 12),
                      ],
                    );
                  }
                  final exercise = exercises[index - 1];
                  return _exerciseCard(
                    entry._nameOf(exercise, language),
                    exercise,
                    language,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _exerciseCard(
    String name,
    WorkoutExercise exercise,
    AppLanguage language,
  ) {
    final sets = exercise.sets.where((set) => set.completed).toList();
    final change = _progress.exerciseChanges[exercise.id];
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(name),
            titleTextStyle: Theme.of(context).textTheme.titleMedium,
          ),
          if (change != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: ExerciseProgressLabel(change: change),
            ),
          const Divider(height: 1, indent: 16, endIndent: 16),
          for (final (index, set) in sets.indexed)
            InkWell(
              onTap: _busy ? null : () => _correctSet(exercise, set, index + 1),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          language.text(
                            'Set ${index + 1}',
                            'Satz ${index + 1}',
                          ),
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                        Text(
                          formatWorkoutSet(
                            set,
                            loadMode: exercise.source.loadMode,
                            language: language,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      language.text('Edit', 'Korrigieren'),
                      style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: _busy
                            ? null
                            : Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CompletionTimeDialog extends StatefulWidget {
  const _CompletionTimeDialog({
    required this.startedAt,
    required this.completedAt,
  });

  final DateTime startedAt;
  final DateTime completedAt;

  @override
  State<_CompletionTimeDialog> createState() => _CompletionTimeDialogState();
}

class _CompletionTimeDialogState extends State<_CompletionTimeDialog> {
  late final _original = widget.completedAt.toLocal();
  late DateTime _date = _original;
  late final _hour = TextEditingController(text: _twoDigits(_original.hour));
  late final _minute = TextEditingController(
    text: _twoDigits(_original.minute),
  );
  String? _error;

  @override
  void dispose() {
    _hour.dispose();
    _minute.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    FocusScope.of(context).unfocus();
    final start = widget.startedAt.toLocal();
    final now = DateTime.now();
    final first = _original.isBefore(start) ? _original : start;
    final last = _original.isAfter(now) ? _original : now;
    final date = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: first,
      lastDate: last,
      helpText: context.t('Choose completion date', 'Abschlussdatum wählen'),
      cancelText: context.t('Cancel', 'Abbrechen'),
      confirmText: context.t('Apply', 'Übernehmen'),
    );
    if (!mounted || date == null) return;
    setState(() {
      _date = date;
      _error = null;
    });
  }

  void _save() {
    final hour = int.tryParse(_hour.text.trim(), radix: 10);
    final minute = int.tryParse(_minute.text.trim(), radix: 10);
    if (hour == null ||
        hour < 0 ||
        hour > 23 ||
        minute == null ||
        minute < 0 ||
        minute > 59) {
      setState(() {
        _error = context.t(
          'Enter an hour from 00 to 23 and a minute from 00 to 59.',
          'Gib eine Stunde von 00 bis 23 und eine Minute von 00 bis 59 ein.',
        );
      });
      return;
    }

    final selected = DateTime(_date.year, _date.month, _date.day, hour, minute);
    if (selected.hour != hour || selected.minute != minute) {
      setState(() {
        _error = context.t(
          'That time is unavailable on the selected date.',
          'Diese Uhrzeit ist am gewählten Datum nicht verfügbar.',
        );
      });
      return;
    }
    if (DateUtils.isSameDay(_original, selected) &&
        hour == _original.hour &&
        minute == _original.minute) {
      Navigator.pop(context);
      return;
    }

    final start = widget.startedAt.toLocal();
    final startsInSelectedMinute =
        DateUtils.isSameDay(start, selected) &&
        hour == start.hour &&
        minute == start.minute;
    final timestamp = startsInSelectedMinute ? start : selected;
    if (timestamp.isBefore(start) || timestamp.isAfter(DateTime.now())) {
      setState(() {
        _error = context.t(
          'Choose a time between the workout start and now.',
          'Wähle eine Uhrzeit zwischen Trainingsbeginn und jetzt.',
        );
      });
      return;
    }
    Navigator.pop(context, timestamp.toUtc());
  }

  Widget _timeField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textInputAction: controller == _hour
          ? TextInputAction.next
          : TextInputAction.done,
      decoration: InputDecoration(labelText: label),
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final fieldWidth = MediaQuery.textScalerOf(context).scale(56) + 36;
    final date = formatWorkoutDate(_date, language: context.appLanguage);
    return AlertDialog(
      scrollable: true,
      title: Text(
        context.t('Edit completion time', 'Abschlusszeit bearbeiten'),
      ),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OutlinedButton.icon(
            onPressed: _pickDate,
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(context.t('Date: $date', 'Datum: $date')),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: fieldWidth,
                child: _timeField(_hour, context.t('Hour', 'Stunde')),
              ),
              SizedBox(width: fieldWidth, child: _timeField(_minute, 'Minute')),
            ],
          ),
          if (_error case final error?) ...[
            const SizedBox(height: 8),
            Text(
              error,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(context.t('Cancel', 'Abbrechen')),
        ),
        FilledButton(
          onPressed: _save,
          child: Text(context.t('Save', 'Speichern')),
        ),
      ],
    );
  }
}

typedef _SourceInfo = ({
  String englishName,
  String germanName,
  List<String> searchLabels,
});

class WorkoutHistoryEntry {
  WorkoutHistoryEntry._(this.session, this._sources);

  final WorkoutSession session;
  final Map<String, _SourceInfo> _sources;

  DateTime get _completedAt => session.completedAt ?? session.startedAt;

  late final _completedExercises = session.exercises
      .where((exercise) => exercise.sets.any((set) => set.completed))
      .toList();

  String _summary(AppLanguage language) {
    final exercises = _completedExercises.length;
    final sets = _completedExercises.fold<int>(
      0,
      (total, exercise) =>
          total + exercise.sets.where((set) => set.completed).length,
    );
    final exerciseLabel = exercises == 1
        ? language.text('1 exercise', '1 Übung')
        : language.text('$exercises exercises', '$exercises Übungen');
    final setLabel = sets == 1
        ? language.text('1 set', '1 Satz')
        : language.text('$sets sets', '$sets Sätze');
    return '$exerciseLabel · $setLabel';
  }

  String _nameOf(WorkoutExercise exercise, AppLanguage language) {
    final source = _sources[exercise.id];
    return source == null
        ? exercise.source.nameFor(language)
        : language.text(source.englishName, source.germanName);
  }

  late final _searchText = normalizeCatalogSearch(
    {
      session.name,
      for (final language in AppLanguage.values) ...[
        session.nameFor(language),
        formatWorkoutDateTime(_completedAt, language: language),
        formatWorkoutDate(session.startedAt, language: language),
      ],
      for (final exercise in _completedExercises) ...[
        exercise.source.name,
        for (final language in AppLanguage.values) _nameOf(exercise, language),
        ...?_sources[exercise.id]?.searchLabels,
      ],
    }.join(' '),
  );

  bool _matches(List<String> terms) => terms.every(_searchText.contains);
}

List<WorkoutHistoryEntry> _buildHistory(
  List<WorkoutSession> history, {
  _SourceInfo Function(PlanExerciseSource)? sourceInfo,
}) {
  final entries = [
    for (final session in history)
      WorkoutHistoryEntry._(session, {
        if (sourceInfo != null)
          for (final exercise in session.exercises)
            exercise.id: sourceInfo(exercise.source),
      }),
  ];
  return entries..sort((a, b) => b._completedAt.compareTo(a._completedAt));
}

String _twoDigits(int number) => number.toString().padLeft(2, '0');
