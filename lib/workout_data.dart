import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'app_language.dart';
import 'exercise_tracking.dart';
import 'local_fitness_storage.dart';
import 'training_plan_data.dart';

class WorkoutSet {
  const WorkoutSet({
    required this.id,
    this.reps,
    this.weightKg,
    this.durationSeconds,
    this.distanceKm,
    this.completed = false,
    this.previousReps,
    this.previousWeightKg,
    this.previousDurationSeconds,
    this.previousDistanceKm,
  });

  final String id;
  final int? reps;
  final double? weightKg;
  final int? durationSeconds;
  final double? distanceKm;
  final bool completed;
  final int? previousReps;
  final double? previousWeightKg;
  final int? previousDurationSeconds;
  final double? previousDistanceKm;

  factory WorkoutSet._fromJson(Object? value, PlanExerciseSource source) {
    final json = _record(value);
    final completed = json['completed'];
    if (completed is! bool) throw _invalidWorkout;

    final set = WorkoutSet(
      id: _text(json['id']),
      reps: _optionalPositiveInteger(json['reps']),
      weightKg: _weight(json['weightKg']),
      durationSeconds: _optionalPositiveInteger(json['durationSeconds']),
      distanceKm: _distance(json['distanceKm']),
      completed: completed,
      previousReps: _optionalPositiveInteger(json['previousReps']),
      previousWeightKg: _weight(json['previousWeightKg']),
      previousDurationSeconds: _optionalPositiveInteger(
        json['previousDurationSeconds'],
      ),
      previousDistanceKm: _distance(json['previousDistanceKm']),
    );
    source.validateMeasurements(
      reps: set.reps,
      weightKg: set.weightKg,
      durationSeconds: set.durationSeconds,
      distanceKm: set.distanceKm,
      allowMissingTimedMetrics: !completed,
    );
    final tracking = source.tracking;
    if ((!tracking.usesReps && set.previousReps != null) ||
        (!tracking.usesWeight && set.previousWeightKg != null) ||
        (!tracking.usesDuration && set.previousDurationSeconds != null) ||
        (!tracking.usesDistance && set.previousDistanceKm != null)) {
      throw _invalidWorkout;
    }
    return set;
  }

  Map<String, Object?> _toJson() => {
    'id': id,
    'reps': reps,
    'weightKg': weightKg,
    'completed': completed,
    'previousReps': previousReps,
    'previousWeightKg': previousWeightKg,
    if (durationSeconds != null) 'durationSeconds': durationSeconds,
    if (distanceKm != null) 'distanceKm': distanceKm,
    if (previousDurationSeconds != null)
      'previousDurationSeconds': previousDurationSeconds,
    if (previousDistanceKm != null) 'previousDistanceKm': previousDistanceKm,
  };
}

class WorkoutExercise {
  const WorkoutExercise({
    required this.id,
    required this.source,
    required this.sets,
  });

  final String id;
  final PlanExerciseSource source;
  final List<WorkoutSet> sets;

  factory WorkoutExercise._fromJson(Object? value) {
    final json = _record(value);
    final source = PlanExerciseSource.fromJson(json['source']);
    return WorkoutExercise(
      id: _text(json['id']),
      source: source,
      sets: _readList(
        json['sets'],
        (value) => WorkoutSet._fromJson(value, source),
      ),
    );
  }

  Map<String, Object?> _toJson() => {
    'id': id,
    'source': source.toJson(),
    'sets': sets.map((set) => set._toJson()).toList(),
  };

  WorkoutExercise _withSets(Iterable<WorkoutSet> updated) =>
      WorkoutExercise(id: id, source: source, sets: List.unmodifiable(updated));

  WorkoutExercise _withCopiedSet(WorkoutSet original) => _withSets([
    ...sets,
    WorkoutSet(
      id: newTrainingPlanId(),
      reps: original.reps,
      weightKg: original.weightKg,
      durationSeconds: original.durationSeconds,
      distanceKm: original.distanceKm,
    ),
  ]);
}

class WorkoutSession {
  const WorkoutSession({
    required this.id,
    required this.name,
    this.planId,
    this.dayId,
    required this.startedAt,
    this.completedAt,
    this.exercises = const [],
    this.restSeconds = 0,
    this.restEndsAt,
  });

  final String id;
  final String name;
  final String? planId;
  final String? dayId;
  final DateTime startedAt;
  final DateTime? completedAt;
  final List<WorkoutExercise> exercises;
  final int restSeconds;
  final DateTime? restEndsAt;

  String get displayName => nameFor(AppLanguage.english);

  String nameFor(AppLanguage language) {
    if (dayId == null &&
        (name == 'Free workout' || name == 'Freies Training')) {
      return language.text('Free workout', 'Freies Training');
    }
    if (planId == null || dayId == null) return name;
    final suffix = _plannedSessionSuffix.firstMatch(name);
    if (suffix == null) return name;
    final number = suffix.group(1);
    final label = language.text('Session $number', 'Einheit $number');
    return '${name.substring(0, suffix.start)} · $label';
  }

  static final _plannedSessionSuffix = RegExp(
    r' · (?:Session|Einheit) ([1-9][0-9]*)$',
  );

  factory WorkoutSession.fromJson(Object? value) {
    final json = _record(value);
    final restSeconds = json['restSeconds'];
    if (restSeconds is! int || restSeconds < 0) throw _invalidWorkout;

    return WorkoutSession(
      id: _text(json['id']),
      name: _text(json['name']),
      planId: _optionalText(json['planId']),
      dayId: _optionalText(json['dayId']),
      startedAt: _dateTime(json['startedAt']),
      completedAt: _optionalDateTime(json['completedAt']),
      exercises: _readList(json['exercises'], WorkoutExercise._fromJson),
      restSeconds: restSeconds,
      restEndsAt: _optionalDateTime(json['restEndsAt']),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'planId': planId,
    'dayId': dayId,
    'startedAt': startedAt.toIso8601String(),
    'completedAt': completedAt?.toIso8601String(),
    'exercises': exercises.map((exercise) => exercise._toJson()).toList(),
    'restSeconds': restSeconds,
    'restEndsAt': restEndsAt?.toIso8601String(),
  };

  WorkoutSession _updated({
    Iterable<WorkoutExercise>? exercises,
    DateTime? completedAt,
    int? restSeconds,
    DateTime? restEndsAt,
    bool clearCompletion = false,
    bool clearRest = false,
  }) => WorkoutSession(
    id: id,
    name: name,
    planId: planId,
    dayId: dayId,
    startedAt: startedAt,
    completedAt: clearCompletion ? null : completedAt ?? this.completedAt,
    exercises: exercises == null
        ? this.exercises
        : List.unmodifiable(exercises),
    restSeconds: restSeconds ?? this.restSeconds,
    restEndsAt: clearRest ? null : restEndsAt ?? this.restEndsAt,
  );
}

class WorkoutData {
  const WorkoutData({this.active, this.history = const []});

  final WorkoutSession? active;
  final List<WorkoutSession> history;
}

bool sameWorkoutSource(PlanExerciseSource first, PlanExerciseSource second) =>
    first.exerciseId == second.exerciseId && first.deviceId == second.deviceId;

bool _sameMeasurementSource(
  PlanExerciseSource first,
  PlanExerciseSource second,
) =>
    sameWorkoutSource(first, second) &&
    first.tracking == second.tracking &&
    first.loadMode == second.loadMode;

List<WorkoutSet> completedSetsForSource(
  WorkoutSession session,
  PlanExerciseSource source,
) => [
  for (final exercise in session.exercises)
    if (_sameMeasurementSource(exercise.source, source))
      ...exercise.sets.where((set) => set.completed),
];

class WorkoutStore {
  WorkoutStore({
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? clock,
  }) : _storage = LocalFitnessStorage(directoryProvider: directoryProvider),
       _clock = clock ?? DateTime.now;

  static const _version = 1;

  final LocalFitnessStorage _storage;
  final DateTime Function() _clock;

  DateTime get _now => _clock().toUtc();

  Future<WorkoutData> load() => _storage.run(readSnapshot);

  Future<WorkoutSession> start({
    TrainingDay? day,
    String? planId,
    String? sessionName,
  }) {
    return _change((data) {
      if (data.active != null) {
        throw StateError('A workout is already in progress.');
      }

      final dayId = _optionalText(day?.id);
      final session = WorkoutSession(
        id: newTrainingPlanId(),
        name: day == null ? 'Free workout' : _text(sessionName ?? day.name),
        planId: day == null ? null : _optionalText(planId),
        dayId: dayId,
        startedAt: _now,
        exercises: List.unmodifiable([
          for (final planned in day?.exercises ?? const <PlannedExercise>[])
            _plannedWorkoutExercise(data.history, dayId, planned),
        ]),
      );
      return (
        data: WorkoutData(active: session, history: data.history),
        value: session,
      );
    });
  }

  Future<WorkoutSession> addExercise(
    String sessionId,
    PlanExerciseSource source,
  ) => _updateActive(
    sessionId,
    (data, session) => session._updated(
      exercises: [
        ...session.exercises,
        _newExercise(data.history, session.dayId, source),
      ],
    ),
  );

  Future<WorkoutSession> addSet(String sessionId, String exerciseId) =>
      _updateActive(
        sessionId,
        (data, session) => session._updated(
          exercises: _replaceExercise(
            session,
            exerciseId,
            (exercise) => [
              exercise.sets.isEmpty
                  ? _newExercise(
                      data.history,
                      session.dayId,
                      exercise.source,
                      id: exercise.id,
                    )
                  : exercise._withCopiedSet(exercise.sets.last),
            ],
          ),
        ),
      );

  Future<WorkoutSession> removeSet(
    String sessionId,
    String exerciseId,
    String setId,
  ) => _updateActive(sessionId, (_, session) {
    final exercises = _replaceExercise(session, exerciseId, (exercise) {
      final sets = [...exercise.sets];
      final index = sets.indexWhere((set) => set.id == setId);
      if (index < 0) throw StateError('Set not found.');
      sets.removeAt(index);
      return [exercise._withSets(sets)];
    });
    return _afterRemoval(session, exercises);
  });

  Future<WorkoutSession> removeExercise(String sessionId, String exerciseId) =>
      _updateActive(sessionId, (_, session) {
        final exercises = _replaceExercise(session, exerciseId, (_) => []);
        return _afterRemoval(session, exercises);
      });

  Future<WorkoutSession> copyCurrentSet(
    String sessionId,
    String exerciseId,
    String sourceSetId, {
    int? reps,
    double? weightKg,
    int? durationSeconds,
    double? distanceKm,
    bool useDraftValues = false,
  }) => _updateActive(sessionId, (_, session) {
    final exercises = _replaceExercise(session, exerciseId, (exercise) {
      final original = exercise.sets.firstWhere(
        (set) => set.id == sourceSetId,
        orElse: () => throw StateError('Set not found.'),
      );
      if (!useDraftValues) return [exercise._withCopiedSet(original)];
      if (original.completed) {
        throw StateError('This set has already been saved.');
      }
      exercise.source.validateMeasurements(
        reps: reps,
        weightKg: weightKg,
        durationSeconds: durationSeconds,
        distanceKm: distanceKm,
        allowMissingTimedMetrics: true,
      );
      return [
        exercise._withCopiedSet(
          WorkoutSet(
            id: original.id,
            reps: reps,
            weightKg: weightKg,
            durationSeconds: durationSeconds,
            distanceKm: distanceKm,
          ),
        ),
      ];
    });
    return session._updated(exercises: exercises);
  });

  Future<WorkoutSession> copyLastSet(String sessionId, String exerciseId) =>
      _updateActive(sessionId, (_, session) {
        final exercises = _replaceExercise(session, exerciseId, (exercise) {
          final saved = exercise.sets.lastWhere(
            (set) => set.completed,
            orElse: () => throw StateError('No set has been saved yet.'),
          );
          return [exercise._withCopiedSet(saved)];
        });
        return session._updated(exercises: exercises);
      });

  Future<WorkoutSession> copySet(
    String sessionId,
    String exerciseId, {
    required String sourceSessionId,
    required String sourceSetId,
  }) => _updateActive(sessionId, (data, session) {
    final sourceSession = sourceSessionId == session.id
        ? session
        : data.history.firstWhere(
            (item) => item.id == sourceSessionId,
            orElse: () => throw StateError('Workout not found.'),
          );
    final exercises = _replaceExercise(session, exerciseId, (exercise) {
      final saved = completedSetsForSource(sourceSession, exercise.source)
          .firstWhere(
            (set) => set.id == sourceSetId,
            orElse: () => throw StateError('This set is unavailable.'),
          );
      return [exercise._withCopiedSet(saved)];
    });
    return session._updated(exercises: exercises);
  });

  Future<WorkoutSession> saveSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int reps,
    double? weightKg,
  }) => _saveMetrics(
    sessionId,
    exerciseId,
    setId,
    reps: reps,
    weightKg: weightKg,
  );

  Future<WorkoutSession> saveMeasuredSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int durationSeconds,
    double? distanceKm,
    double? weightKg,
  }) => _saveMetrics(
    sessionId,
    exerciseId,
    setId,
    durationSeconds: durationSeconds,
    distanceKm: distanceKm,
    weightKg: weightKg,
  );

  Future<WorkoutSession> _saveMetrics(
    String sessionId,
    String exerciseId,
    String setId, {
    int? reps,
    double? weightKg,
    int? durationSeconds,
    double? distanceKm,
  }) => _change((data) {
    final isActive = data.active?.id == sessionId;
    final historyIndex = isActive
        ? -1
        : data.history.indexWhere((item) => item.id == sessionId);
    if (!isActive && historyIndex < 0) {
      throw StateError('Workout not found.');
    }
    final session = isActive ? data.active! : data.history[historyIndex];
    var startRest = false;
    final exercises = _replaceExercise(session, exerciseId, (exercise) {
      final sets = [...exercise.sets];
      final index = sets.indexWhere((set) => set.id == setId);
      if (index < 0) throw StateError('Set not found.');
      final old = sets[index];
      if (!old.completed && !isActive) {
        throw StateError('This set has not been completed.');
      }
      exercise.source.validateMeasurements(
        reps: reps,
        weightKg: weightKg,
        durationSeconds: durationSeconds,
        distanceKm: distanceKm,
      );
      startRest = !old.completed && session.restSeconds > 0;
      sets[index] = WorkoutSet(
        id: old.id,
        reps: reps,
        weightKg: weightKg,
        durationSeconds: durationSeconds,
        distanceKm: distanceKm,
        completed: true,
        previousReps: old.previousReps,
        previousWeightKg: old.previousWeightKg,
        previousDurationSeconds: old.previousDurationSeconds,
        previousDistanceKm: old.previousDistanceKm,
      );
      return [exercise._withSets(sets)];
    });

    final updated = session._updated(
      exercises: exercises,
      restEndsAt: startRest
          ? _now.add(Duration(seconds: session.restSeconds))
          : null,
    );
    if (isActive) {
      return (
        data: WorkoutData(active: updated, history: data.history),
        value: updated,
      );
    }
    final history = [...data.history]..[historyIndex] = updated;
    return (
      data: WorkoutData(
        active: data.active,
        history: List.unmodifiable(history),
      ),
      value: updated,
    );
  });

  Future<WorkoutSession> swapExercise(
    String sessionId,
    String exerciseId,
    PlanExerciseSource source,
  ) => _updateActive(sessionId, (data, session) {
    final replacementSource = PlanExerciseSource.fromJson(source.toJson());
    final exercises = _replaceExercise(session, exerciseId, (exercise) {
      if (_sameMeasurementSource(exercise.source, replacementSource)) {
        return [exercise];
      }

      final pending = exercise.sets.where((set) => !set.completed).toList();
      if (pending.isEmpty) {
        throw StateError('All sets for this exercise are complete.');
      }

      final completed = exercise.sets.where((set) => set.completed).toList();
      final previous = _previousSets(
        data.history,
        session.dayId,
        replacementSource,
      );
      final tracking = replacementSource.tracking;
      final sameTracking = tracking == exercise.source.tracking;
      final replacement = WorkoutExercise(
        id: completed.isEmpty ? exercise.id : newTrainingPlanId(),
        source: replacementSource,
        sets: List.unmodifiable([
          for (var index = 0; index < pending.length; index++)
            _suggestedSet(
              previous,
              index,
              reps: tracking.usesReps ? pending[index].reps ?? 10 : null,
              durationSeconds: sameTracking
                  ? pending[index].durationSeconds
                  : _defaultDuration(tracking),
              distanceKm: sameTracking ? pending[index].distanceKm : null,
            ),
        ]),
      );
      return [
        if (completed.isNotEmpty) exercise._withSets(completed),
        replacement,
      ];
    });
    return session._updated(exercises: exercises);
  });

  Future<WorkoutSession> setRestSeconds(String sessionId, int seconds) =>
      _updateActive(sessionId, (_, session) {
        if (seconds < 0) throw ArgumentError.value(seconds, 'seconds');
        return session._updated(restSeconds: seconds, clearRest: seconds == 0);
      });

  Future<WorkoutSession> adjustRest(
    String sessionId, {
    int seconds = 0,
    bool skip = false,
  }) => _updateActive(sessionId, (_, session) {
    final deadline = session.restEndsAt;
    if (skip) return session._updated(clearRest: true);
    if (deadline == null || seconds == 0) return session;
    final now = _now;
    final base = deadline.isAfter(now) ? deadline : now;
    final adjusted = base.add(Duration(seconds: seconds));
    return session._updated(
      restEndsAt: adjusted,
      clearRest: !adjusted.isAfter(now),
    );
  });

  Future<WorkoutSession> finish(String sessionId) => _change((data) {
    final active = _requireActive(data, sessionId);
    final exercises = [
      for (final exercise in active.exercises)
        if (exercise.sets.any((set) => set.completed))
          exercise._withSets(exercise.sets.where((set) => set.completed)),
    ];
    if (exercises.isEmpty) {
      throw StateError('Save at least one set first.');
    }

    final finished = active._updated(
      exercises: exercises,
      completedAt: _now,
      clearRest: true,
    );
    return (
      data: WorkoutData(
        history: _newestCompletedFirst([finished, ...data.history]),
      ),
      value: finished,
    );
  });

  Future<WorkoutSession> updateCompletionTime(
    String sessionId,
    DateTime completedAt,
  ) => _change((data) {
    final index = _completedWorkoutIndex(data, sessionId);
    final workout = data.history[index];
    if (completedAt.isBefore(workout.startedAt)) {
      throw ArgumentError('The workout cannot end before it starts.');
    }

    final updated = workout._updated(completedAt: completedAt.toUtc());
    final history = [...data.history]..[index] = updated;
    return (
      data: WorkoutData(
        active: data.active,
        history: _newestCompletedFirst(history),
      ),
      value: updated,
    );
  });

  Future<void> deleteCompletedWorkout(String sessionId) =>
      _change<void>((data) {
        final history = [...data.history]
          ..removeAt(_completedWorkoutIndex(data, sessionId));
        return (
          data: WorkoutData(
            active: data.active,
            history: List.unmodifiable(history),
          ),
          value: null,
        );
      });

  Future<WorkoutSession> reopenWorkout(String sessionId) => _change((data) {
    if (data.active != null) {
      throw StateError('A workout is already in progress.');
    }

    final history = [...data.history];
    final reopened = history
        .removeAt(_completedWorkoutIndex(data, sessionId))
        ._updated(clearCompletion: true, clearRest: true);
    return (
      data: WorkoutData(active: reopened, history: List.unmodifiable(history)),
      value: reopened,
    );
  });

  Future<void> discard(String sessionId) async {
    await _change((data) {
      _requireActive(data, sessionId);
      return (data: WorkoutData(history: data.history), value: null);
    });
  }

  Future<WorkoutSession> _updateActive(
    String sessionId,
    WorkoutSession Function(WorkoutData, WorkoutSession) update,
  ) => _change((data) {
    final updated = update(data, _requireActive(data, sessionId));
    return (
      data: WorkoutData(active: updated, history: data.history),
      value: updated,
    );
  });

  Future<T> _change<T>(
    ({WorkoutData data, T value}) Function(WorkoutData) update,
  ) => _storage.run((directory) async {
    final result = update(await readSnapshot(directory));
    await writeLocalData(
      localDataFile(directory, 'workouts.json'),
      encodeSnapshot(result.data),
    );
    return result.value;
  });

  static Uint8List encodeSnapshot(WorkoutData data) => utf8.encode(
    jsonEncode({
      'version': _version,
      'active': data.active?.toJson(),
      'history': data.history.map((session) => session.toJson()).toList(),
    }),
  );

  static Future<WorkoutData> readSnapshot(Directory directory) async {
    final file = localDataFile(directory, 'workouts.json');
    if (!await file.exists()) return const WorkoutData();
    final json = _record(jsonDecode(await file.readAsString()));
    if (json['version'] != _version) {
      throw const FormatException('Unknown workout data version.');
    }

    final active = json['active'] == null
        ? null
        : WorkoutSession.fromJson(json['active']);
    final history = _readList(json['history'], WorkoutSession.fromJson);
    if (active?.completedAt != null ||
        history.any((session) => session.completedAt == null)) {
      throw _invalidWorkout;
    }
    return WorkoutData(active: active, history: history);
  }
}

WorkoutSession _requireActive(WorkoutData data, String sessionId) {
  final active = data.active;
  if (active == null || active.id != sessionId) {
    throw StateError('This workout is no longer active.');
  }
  return active;
}

int _completedWorkoutIndex(WorkoutData data, String sessionId) {
  final index = data.history.indexWhere((workout) => workout.id == sessionId);
  if (index < 0) {
    throw StateError('Completed workout not found.');
  }
  return index;
}

List<WorkoutSession> _newestCompletedFirst(List<WorkoutSession> history) {
  final ordered = history.indexed.toList()
    ..sort((first, second) {
      final byCompletion = second.$2.completedAt!.compareTo(
        first.$2.completedAt!,
      );
      return byCompletion != 0 ? byCompletion : first.$1.compareTo(second.$1);
    });
  return List.unmodifiable(ordered.map((entry) => entry.$2));
}

List<WorkoutExercise> _replaceExercise(
  WorkoutSession session,
  String exerciseId,
  List<WorkoutExercise> Function(WorkoutExercise) replace,
) {
  final index = session.exercises.indexWhere((entry) => entry.id == exerciseId);
  if (index < 0) throw StateError('Exercise not found.');
  return [
    ...session.exercises.take(index),
    ...replace(session.exercises[index]),
    ...session.exercises.skip(index + 1),
  ];
}

WorkoutSession _afterRemoval(
  WorkoutSession session,
  List<WorkoutExercise> exercises,
) {
  bool hasSavedSets(WorkoutExercise exercise) =>
      exercise.sets.any((set) => set.completed);

  return session._updated(
    exercises: exercises,
    clearRest:
        session.restEndsAt != null &&
        session.exercises.any(hasSavedSets) &&
        !exercises.any(hasSavedSets),
  );
}

WorkoutExercise _plannedWorkoutExercise(
  List<WorkoutSession> history,
  String? dayId,
  PlannedExercise planned,
) {
  planned.validateTargets();
  return _newExercise(
    history,
    dayId,
    planned.source,
    count: planned.sets,
    reps: planned.reps,
    weightKg: planned.targetWeightKg,
    durationSeconds: planned.targetDurationSeconds,
    distanceKm: planned.targetDistanceKm,
    setTargets: planned.setTargets,
  );
}

WorkoutExercise _newExercise(
  List<WorkoutSession> history,
  String? dayId,
  PlanExerciseSource source, {
  String? id,
  int count = 1,
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
  List<PlannedSetTarget>? setTargets,
}) {
  final checkedSource = PlanExerciseSource.fromJson(source.toJson());
  final previous = _previousSets(history, dayId, checkedSource);
  final tracking = checkedSource.tracking;
  return WorkoutExercise(
    id: id ?? newTrainingPlanId(),
    source: checkedSource,
    sets: List.unmodifiable([
      for (var index = 0; index < count; index++)
        _suggestedSet(
          previous,
          index,
          reps: tracking.usesReps ? reps ?? 10 : null,
          weightKg: weightKg,
          durationSeconds: durationSeconds ?? _defaultDuration(tracking),
          distanceKm: distanceKm,
          plannedTarget: setTargets?[index],
        ),
    ]),
  );
}

int? _defaultDuration(ExerciseTracking tracking) =>
    tracking.usesDuration && !tracking.usesDistance ? 30 : null;

List<WorkoutSet> _previousSets(
  List<WorkoutSession> history,
  String? dayId,
  PlanExerciseSource source,
) {
  List<WorkoutSet> mostRecent = const [];
  for (final session in history) {
    final matches = completedSetsForSource(session, source);
    if (matches.isEmpty) continue;
    if (dayId == null || session.dayId == dayId) return matches;
    if (mostRecent.isEmpty) mostRecent = matches;
  }
  return mostRecent;
}

WorkoutSet _suggestedSet(
  List<WorkoutSet> previous,
  int index, {
  int? reps,
  double? weightKg,
  int? durationSeconds,
  double? distanceKm,
  PlannedSetTarget? plannedTarget,
}) {
  final past = previous.isEmpty
      ? null
      : previous[index < previous.length ? index : previous.length - 1];
  if (plannedTarget != null) {
    reps = plannedTarget.reps;
    weightKg = plannedTarget.weightKg;
    durationSeconds = plannedTarget.durationSeconds;
    distanceKm = plannedTarget.distanceKm;
  } else if (past != null) {
    reps = past.reps;
    weightKg = past.weightKg;
    durationSeconds = past.durationSeconds;
    distanceKm = past.distanceKm;
  }
  return WorkoutSet(
    id: newTrainingPlanId(),
    reps: reps,
    weightKg: weightKg,
    durationSeconds: durationSeconds,
    distanceKm: distanceKm,
    previousReps: past?.reps,
    previousWeightKg: past?.weightKg,
    previousDurationSeconds: past?.durationSeconds,
    previousDistanceKm: past?.distanceKm,
  );
}

const _invalidWorkout = FormatException('The saved workout data is invalid.');

Map<String, Object?> _record(Object? value) {
  if (value is! Map<String, Object?>) throw _invalidWorkout;
  return value;
}

List<T> _readList<T>(Object? value, T Function(Object?) decode) {
  if (value is! List<Object?>) throw _invalidWorkout;
  return List.unmodifiable(value.map(decode));
}

String _text(Object? value) {
  if (value is! String || value.trim().isEmpty) throw _invalidWorkout;
  return value.trim();
}

String? _optionalText(Object? value) => value == null ? null : _text(value);

int _positiveInteger(Object? value) {
  if (value is! int || value < 1) {
    throw const FormatException('Sets and reps must be positive.');
  }
  return value;
}

int? _optionalPositiveInteger(Object? value) =>
    value == null ? null : _positiveInteger(value);

double? _weight(Object? value) {
  if (value == null) return null;
  if (value is! num || !value.isFinite || value < 0) {
    throw const FormatException('Invalid weight.');
  }
  return value.toDouble();
}

double? _distance(Object? value) {
  if (value == null) return null;
  if (value is! num || !value.isFinite || value <= 0) {
    throw const FormatException('Invalid distance.');
  }
  return value.toDouble();
}

DateTime _dateTime(Object? value) {
  final parsed = DateTime.tryParse(_text(value));
  if (parsed == null) throw _invalidWorkout;
  return parsed;
}

DateTime? _optionalDateTime(Object? value) =>
    value == null ? null : _dateTime(value);
