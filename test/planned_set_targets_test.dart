import 'dart:io';

import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  Future<Directory> location() async => directory;
  TrainingPlanStore plans() => TrainingPlanStore(directoryProvider: location);
  WorkoutStore workouts() => WorkoutStore(directoryProvider: location);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('fitness-plan-sets-');
    addTearDown(() => directory.delete(recursive: true));
  });

  test('restores individual plan targets and starts training with those values plus history', () async {
    await plans().save(
      _plan(const [
        PlannedExercise(id: 'press', source: _press, sets: 2, reps: 10),
        PlannedExercise(
          id: 'run',
          source: _run,
          sets: 2,
          targetDurationSeconds: 300,
          targetDistanceKm: 0.8,
        ),
      ]),
    );
    final oldDay = (await plans().load()).single.days.single;
    expect(oldDay.exercises.first.setTargets, isNull);

    final previous = await workouts().start(day: oldDay, planId: 'mixed');
    final press = previous.exercises.first;
    final run = previous.exercises.last;
    await workouts().saveSet(
      previous.id,
      press.id,
      press.sets.first.id,
      reps: 9,
      weightKg: 45,
    );
    await workouts().saveSet(
      previous.id,
      press.id,
      press.sets.last.id,
      reps: 8,
      weightKg: 50,
    );
    await workouts().saveMeasuredSet(
      previous.id,
      run.id,
      run.sets.first.id,
      durationSeconds: 300,
      distanceKm: 0.8,
    );
    await workouts().finish(previous.id);

    await plans().save(_plan(_individualExercises));
    final day = (await plans().load()).single.days.single;
    final pressTargets = day.exercises.first.setTargets!;
    final runTargets = day.exercises.last.setTargets!;
    expect(pressTargets.map((set) => (set.reps, set.weightKg)), [
      (12, 6.25),
      (6, 10.0),
      (8, null),
    ]);
    expect(runTargets.map((set) => (set.durationSeconds, set.distanceKm)), [
      (240, 0.65),
      (420, 1.2),
    ]);

    final session = await workouts().start(day: day, planId: 'mixed');
    final resumed = (await workouts().load()).active!;
    expect(resumed.id, session.id);
    final pressSets = resumed.exercises.first.sets;
    final runSets = resumed.exercises.last.sets;
    expect(
      pressSets.map(
        (set) =>
            (set.reps, set.weightKg, set.previousReps, set.previousWeightKg),
      ),
      [(12, 6.25, 9, 45.0), (6, 10.0, 8, 50.0), (8, null, 8, 50.0)],
    );
    expect(
      runSets.map(
        (set) => (
          set.durationSeconds,
          set.distanceKm,
          set.previousDurationSeconds,
          set.previousDistanceKm,
        ),
      ),
      [(240, 0.65, 300, 0.8), (420, 1.2, 300, 0.8)],
    );
    expect([...pressSets, ...runSets].every((set) => !set.completed), isTrue);
  });

  test(
    'rejects invalid individual targets without changing a saved plan',
    () async {
      await plans().save(_plan(_individualExercises));
      for (final targets in const [
        [PlannedSetTarget(reps: 10)],
        [
          PlannedSetTarget(reps: 10),
          PlannedSetTarget(reps: 8, distanceKm: 1.2),
        ],
      ]) {
        await expectLater(
          plans().save(
            _plan([
              PlannedExercise(
                id: 'press',
                source: _press,
                sets: 2,
                reps: 10,
                setTargets: targets,
              ),
            ]),
          ),
          throwsFormatException,
        );
      }

      final restored =
          (await plans().load()).single.days.single.exercises.first;
      expect(restored.setTargets!.map((set) => set.weightKg), [
        6.25,
        10.0,
        null,
      ]);
    },
  );
}

TrainingPlan _plan(List<PlannedExercise> exercises) => TrainingPlan(
  id: 'mixed',
  name: 'Studioplan',
  days: [
    TrainingDay(id: 'mixed-day', name: 'Ganzkörper', exercises: exercises),
  ],
);

const _press = PlanExerciseSource(
  name: 'Bankdrücken',
  exerciseId: 'bench-press',
);
const _run = PlanExerciseSource(
  name: 'Laufband',
  exerciseId: 'treadmill',
  tracking: ExerciseTracking.distanceTime,
);

const _individualExercises = [
  PlannedExercise(
    id: 'press',
    source: _press,
    sets: 3,
    reps: 10,
    targetWeightKg: 30,
    setTargets: [
      PlannedSetTarget(reps: 12, weightKg: 6.25),
      PlannedSetTarget(reps: 6, weightKg: 10),
      PlannedSetTarget(reps: 8),
    ],
  ),
  PlannedExercise(
    id: 'run',
    source: _run,
    sets: 2,
    targetDurationSeconds: 300,
    targetDistanceKm: 0.8,
    setTargets: [
      PlannedSetTarget(durationSeconds: 240, distanceKm: 0.65),
      PlannedSetTarget(durationSeconds: 420, distanceKm: 1.2),
    ],
  ),
];
