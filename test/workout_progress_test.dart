import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:fitness_app/workout_progress.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'compares latest exercise and whole matching training day separately',
    () {
      const plank = PlanExerciseSource(
        name: 'Plank',
        exerciseId: 'plank',
        tracking: ExerciseTracking.time,
      );
      final sameDay = _session('same-day', 1, [
        _exercise('old-press', _press, [
          _reps(10, weight: 50),
          _reps(5, weight: 50),
        ]),
        _exercise('old-plank', plank, [_seconds(120)]),
        _exercise('old-side-plank', _sidePlank, [_seconds(30)]),
      ], dayId: 'push');
      final latest = _session('latest', 2, [
        _exercise('latest-press', _press, [_reps(10, weight: 60)]),
      ], dayId: 'mixed');
      final current = _session('current', 3, [
        _exercise('press-1', _press, [_reps(10, weight: 60)]),
        _exercise('press-2', _press, [_reps(5, weight: 60)]),
        _exercise('plank-1', plank, [_seconds(60)]),
        _exercise('new-source', _newSource, [_reps(8)]),
        _exercise('draft', _newSource, [
          const WorkoutSet(id: 'draft', reps: 20),
        ]),
      ], dayId: 'push');

      final progress = analyzeWorkoutProgress(current, [
        sameDay,
        latest,
        current,
      ]);

      expect(progress.referenceWorkout, sameDay);
      expect(progress.matchedExercises, 2);
      expect(progress.overallPercent, closeTo(-15, 0.0001));
      expect(
        progress.exerciseChanges.keys,
        unorderedEquals(['press-1', 'plank-1']),
      );
      expect(progress.exerciseChanges['press-1']!.percent, closeTo(50, 0.0001));
      expect(
        progress.exerciseChanges['press-1']!.metric,
        WorkoutProgressMetric.volume,
      );
      expect(
        progress.exerciseChanges['plank-1']!.percent,
        closeTo(-50, 0.0001),
      );
      expect(
        progress.exerciseChanges['plank-1']!.metric,
        WorkoutProgressMetric.duration,
      );
      expect((progress.reps, progress.sets, progress.exercises), (23, 4, 4));
      expect(
        (progress.repsDelta, progress.setsDelta, progress.exercisesDelta),
        (8, 0, 1),
      );
    },
  );

  test(
    'uses the unit of each group and falls back from unavailable volume',
    () {
      const zeroWeighted = PlanExerciseSource(
        name: 'Heben',
        exerciseId: 'lift',
      );
      const assisted = PlanExerciseSource(
        name: 'Klimmzug mit Unterstützung',
        exerciseId: 'pull',
        loadMode: ExerciseLoadMode.assisted,
      );
      const bodyweight = PlanExerciseSource(
        name: 'Liegestütz',
        exerciseId: 'push',
        tracking: ExerciseTracking.bodyweightReps,
        loadMode: ExerciseLoadMode.bodyweight,
      );
      const weightedTime = PlanExerciseSource(
        name: 'Halten',
        exerciseId: 'hold',
        tracking: ExerciseTracking.timeWeight,
      );
      const distance = PlanExerciseSource(
        name: 'Laufband',
        exerciseId: 'treadmill',
        tracking: ExerciseTracking.distanceTime,
      );
      final previous = _session('previous', 1, [
        _exercise('p-press', _press, [_reps(10, weight: 50)]),
        _exercise('p-lift', zeroWeighted, [_reps(10, weight: 0)]),
        _exercise('p-pull', assisted, [_reps(10, weight: 40)]),
        _exercise('p-push', bodyweight, [_reps(10)]),
        _exercise('p-hold', weightedTime, [_seconds(20, weight: 10)]),
        _exercise('p-run', distance, [_run(100, 1)]),
      ]);
      final current = _session('current', 2, [
        _exercise('press', _press, [_reps(12)]),
        _exercise('lift', zeroWeighted, [_reps(9, weight: 20)]),
        _exercise('pull', assisted, [_reps(8, weight: 15)]),
        _exercise('push', bodyweight, [_reps(15, weight: 5)]),
        _exercise('hold', weightedTime, [_seconds(30, weight: 5)]),
        _exercise('run', distance, [_run(150, 2)]),
      ]);

      final progress = analyzeWorkoutProgress(current, [previous]);

      expect(progress.referenceWorkout, previous);
      expect(progress.matchedExercises, 6);
      final changes = progress.exerciseChanges;
      for (final (id, percent, metric) in [
        ('press', 20, WorkoutProgressMetric.reps),
        ('lift', -10, WorkoutProgressMetric.reps),
        ('pull', -20, WorkoutProgressMetric.reps),
        ('push', 50, WorkoutProgressMetric.reps),
        ('hold', 50, WorkoutProgressMetric.duration),
        ('run', 100, WorkoutProgressMetric.distance),
      ]) {
        expect(changes[id]!.percent, closeTo(percent, 0.0001), reason: id);
        expect(changes[id]!.metric, metric, reason: id);
      }
      expect(progress.overallPercent, closeTo(190 / 6, 0.0001));
    },
  );

  test('excludes mismatched, current, equal-time and future records', () {
    final current = _session('current', 3, [
      _exercise('press', _press, [_reps(10, weight: 50)]),
    ]);
    final invalid = [
      _session('current', 1, [
        _exercise('self', _press, [_reps(8, weight: 40)]),
      ]),
      _session('future', 4, [
        _exercise('future', _press, [_reps(8, weight: 40)]),
      ]),
      _session('equal-time', 3, [
        _exercise('equal', _press, [_reps(8, weight: 40)]),
      ]),
      _session('device-mismatch', 2, [
        _exercise(
          'generic-press',
          const PlanExerciseSource(name: 'Drücken', exerciseId: 'press'),
          [_reps(8, weight: 40)],
        ),
      ]),
      _session('tracking-mismatch', 2, [
        _exercise(
          'time-press',
          const PlanExerciseSource(
            name: 'Drücken',
            exerciseId: 'press',
            deviceId: 'device-a',
            tracking: ExerciseTracking.time,
          ),
          [_seconds(60)],
        ),
      ]),
      _session('load-mismatch', 2, [
        _exercise(
          'supported-press',
          const PlanExerciseSource(
            name: 'Drücken',
            exerciseId: 'press',
            deviceId: 'device-a',
            loadMode: ExerciseLoadMode.assisted,
          ),
          [_reps(8, weight: 40)],
        ),
      ]),
      WorkoutSession(
        id: 'ongoing',
        name: 'Ongoing',
        startedAt: DateTime.utc(2026, 12, 1),
        exercises: [
          _exercise('open', _press, [_reps(8, weight: 40)]),
        ],
      ),
    ];

    final progress = analyzeWorkoutProgress(current, invalid);

    expect(progress.overallPercent, isNull);
    expect(progress.referenceWorkout, isNull);
    expect(progress.exerciseChanges, isEmpty);
    expect(progress.matchedExercises, 0);
    expect((progress.reps, progress.sets, progress.exercises), (10, 1, 1));
    expect(
      (progress.repsDelta, progress.setsDelta, progress.exercisesDelta),
      (null, null, null),
    );
  });

  test('ignores a newer nonpositive baseline and nonfinite change', () {
    const distance = PlanExerciseSource(
      name: 'Laufband',
      exerciseId: 'treadmill',
      tracking: ExerciseTracking.distanceTime,
    );
    final older = _session('older', 1, [
      _exercise('older-run', distance, [_run(80, 1)]),
    ]);
    final newest = _session('invalid', 2, [
      _exercise('invalid-run', distance, [_run(80, 0)]),
    ]);
    final current = _session('current', 3, [
      _exercise('run', distance, [_run(100, 2)]),
    ], dayId: 'run');
    final progress = analyzeWorkoutProgress(current, [older, newest]);
    expect(progress.referenceWorkout, older);
    expect(progress.overallPercent, closeTo(100, 0.0001));

    final tinyBaseline = _session('tiny', 1, [
      _exercise('tiny-run', distance, [_run(100, double.minPositive)]),
    ]);
    final nonfinite = analyzeWorkoutProgress(current, [tinyBaseline]);
    expect(nonfinite.overallPercent, isNull);
    expect(nonfinite.exerciseChanges, isEmpty);
  });
}

const _press = PlanExerciseSource(
  name: 'Drücken',
  exerciseId: 'press',
  deviceId: 'device-a',
);
const _sidePlank = PlanExerciseSource(
  name: 'Side Plank',
  exerciseId: 'side-plank',
  tracking: ExerciseTracking.time,
);
const _newSource = PlanExerciseSource(name: 'Burpees', exerciseId: 'burpees');

WorkoutSession _session(
  String id,
  int day,
  List<WorkoutExercise> exercises, {
  String? dayId,
}) => WorkoutSession(
  id: id,
  name: id,
  dayId: dayId,
  startedAt: DateTime.utc(2026, 12, day, 10),
  completedAt: DateTime.utc(2026, 12, day, 11),
  exercises: exercises,
);

WorkoutExercise _exercise(
  String id,
  PlanExerciseSource source,
  List<WorkoutSet> sets,
) => WorkoutExercise(id: id, source: source, sets: sets);

WorkoutSet _reps(int reps, {double? weight}) =>
    WorkoutSet(id: 'set', reps: reps, weightKg: weight, completed: true);

WorkoutSet _seconds(int seconds, {double? weight}) => WorkoutSet(
  id: 'set',
  durationSeconds: seconds,
  weightKg: weight,
  completed: true,
);

WorkoutSet _run(int seconds, double distance) => WorkoutSet(
  id: 'run',
  durationSeconds: seconds,
  distanceKm: distance,
  completed: true,
);
