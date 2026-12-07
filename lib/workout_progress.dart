import 'exercise_tracking.dart';
import 'workout_data.dart';

enum WorkoutProgressMetric { volume, reps, duration, distance }

class ExerciseProgress {
  const ExerciseProgress({required this.percent, required this.metric});

  final double percent;
  final WorkoutProgressMetric metric;
}

class WorkoutProgress {
  const WorkoutProgress._({
    required this.overallPercent,
    required this.exerciseChanges,
    required this.reps,
    required this.sets,
    required this.exercises,
    required this.repsDelta,
    required this.setsDelta,
    required this.exercisesDelta,
    required this.referenceWorkout,
    required this.matchedExercises,
  });

  final double? overallPercent;
  final Map<String, ExerciseProgress> exerciseChanges;
  final int reps;
  final int sets;
  final int exercises;
  final int? repsDelta;
  final int? setsDelta;
  final int? exercisesDelta;
  final WorkoutSession? referenceWorkout;
  final int matchedExercises;
}

WorkoutProgress analyzeWorkoutProgress(
  WorkoutSession session,
  Iterable<WorkoutSession> history,
) {
  final current = _WorkoutTotals(session);
  final cutoff = session.completedAt ?? session.startedAt;
  final earlierSessions = [
    for (final entry in history)
      if (entry.id != session.id &&
          (entry.completedAt?.isBefore(cutoff) ?? false))
        entry,
  ]..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  final exerciseChanges = <String, ExerciseProgress>{};
  _WorkoutTotals? reference;
  var matchedExercises = 0;
  double? overallPercent;

  if (current.groups.isNotEmpty) {
    for (final earlier in earlierSessions) {
      final candidate = _WorkoutTotals(earlier);
      final comparisons = <ExerciseProgress>[];
      for (final entry in current.groups.entries) {
        final previous = candidate.groups[entry.key];
        if (previous == null) continue;
        final change = _compareGroup(
          entry.key,
          entry.value.sets,
          previous.sets,
        );
        if (change == null) continue;
        exerciseChanges.putIfAbsent(entry.value.firstId, () => change);
        comparisons.add(change);
      }

      if (comparisons.isEmpty) continue;
      final sameDay = session.dayId != null && earlier.dayId == session.dayId;
      if (reference == null ||
          (sameDay && reference.session.dayId != session.dayId)) {
        reference = candidate;
        matchedExercises = comparisons.length;
        // Average comparable percentage changes, keeping raw units separate.
        final average = comparisons.fold<double>(
          0,
          (total, change) => total + change.percent / comparisons.length,
        );
        overallPercent = average.isFinite ? average : null;
      }
      if (exerciseChanges.length == current.groups.length &&
          (session.dayId == null || reference.session.dayId == session.dayId)) {
        break;
      }
    }
  }

  return WorkoutProgress._(
    overallPercent: overallPercent,
    exerciseChanges: Map.unmodifiable(exerciseChanges),
    reps: current.reps,
    sets: current.sets,
    exercises: current.exercises,
    repsDelta: reference == null ? null : current.reps - reference.reps,
    setsDelta: reference == null ? null : current.sets - reference.sets,
    exercisesDelta: reference == null
        ? null
        : current.exercises - reference.exercises,
    referenceWorkout: reference?.session,
    matchedExercises: matchedExercises,
  );
}

typedef _ExerciseKey = ({
  String? exerciseId,
  String? deviceId,
  ExerciseTracking tracking,
  ExerciseLoadMode loadMode,
});

class _ExerciseGroup {
  _ExerciseGroup(this.firstId);

  final String firstId;
  final sets = <WorkoutSet>[];
}

class _WorkoutTotals {
  _WorkoutTotals(this.session) {
    for (final exercise in session.exercises) {
      final completed = exercise.sets.where((set) => set.completed).toList();
      if (completed.isEmpty) continue;
      final source = exercise.source;
      exercises++;
      sets += completed.length;
      if (source.tracking.usesReps) {
        for (final set in completed) {
          final count = set.reps ?? 0;
          if (count > 0) reps += count;
        }
      }
      if (source.exerciseId == null && source.deviceId == null) continue;
      final key = (
        exerciseId: source.exerciseId,
        deviceId: source.deviceId,
        tracking: source.tracking,
        loadMode: source.loadMode,
      );
      groups
          .putIfAbsent(key, () => _ExerciseGroup(exercise.id))
          .sets
          .addAll(completed);
    }
  }

  final WorkoutSession session;
  final groups = <_ExerciseKey, _ExerciseGroup>{};
  int reps = 0;
  int sets = 0;
  int exercises = 0;
}

ExerciseProgress? _compareGroup(
  _ExerciseKey key,
  List<WorkoutSet> current,
  List<WorkoutSet> previous,
) {
  if (key.tracking == ExerciseTracking.weightReps &&
      key.loadMode == ExerciseLoadMode.external) {
    const metric = WorkoutProgressMetric.volume;
    final currentVolume = _metricTotal(metric, current);
    final previousVolume = _metricTotal(metric, previous);
    if (currentVolume != null && previousVolume != null && previousVolume > 0) {
      return _percentChange(metric, currentVolume, previousVolume);
    }
  }

  final metric = switch (key.tracking) {
    ExerciseTracking.weightReps ||
    ExerciseTracking.bodyweightReps => WorkoutProgressMetric.reps,
    ExerciseTracking.time ||
    ExerciseTracking.timeWeight => WorkoutProgressMetric.duration,
    ExerciseTracking.distanceTime => WorkoutProgressMetric.distance,
  };
  final currentValue = _metricTotal(metric, current);
  final previousValue = _metricTotal(metric, previous);
  if (currentValue == null || previousValue == null || previousValue <= 0) {
    return null;
  }
  return _percentChange(metric, currentValue, previousValue);
}

double? _metricTotal(WorkoutProgressMetric metric, List<WorkoutSet> sets) {
  var total = 0.0;
  for (final set in sets) {
    final value = switch (metric) {
      WorkoutProgressMetric.volume => _setVolume(set),
      WorkoutProgressMetric.reps => set.reps,
      WorkoutProgressMetric.duration => set.durationSeconds,
      WorkoutProgressMetric.distance => set.distanceKm,
    };
    if (value == null ||
        !value.isFinite ||
        value < 0 ||
        (value == 0 && metric != WorkoutProgressMetric.volume)) {
      return null;
    }
    total += value;
  }
  return total.isFinite ? total : null;
}

double? _setVolume(WorkoutSet set) {
  final reps = set.reps;
  final weight = set.weightKg;
  return reps != null && reps > 0 && weight != null ? weight * reps : null;
}

ExerciseProgress? _percentChange(
  WorkoutProgressMetric metric,
  double current,
  double previous,
) {
  final percent = (current - previous) / previous * 100;
  return percent.isFinite
      ? ExerciseProgress(percent: percent, metric: metric)
      : null;
}
