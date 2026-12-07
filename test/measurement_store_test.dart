import 'dart:io';

import 'package:fitness_app/backup_codec.dart';
import 'package:fitness_app/backup_service.dart';
import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late WorkoutStore store;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('fitness-measurements-');
    addTearDown(() => directory.delete(recursive: true));
    store = WorkoutStore(directoryProvider: () async => directory);
  });

  test(
    'saves, copies and corrects timed sets without mixing legacy reps',
    () async {
      final old = await _startExercise(store, _legacyPlank);
      final oldExercise = old.exercises.single;
      await store.saveSet(
        old.id,
        oldExercise.id,
        oldExercise.sets.single.id,
        reps: 12,
      );
      await store.finish(old.id);

      final current = await _startExercise(store, _plank);
      final exercise = current.exercises.single;
      final initial = exercise.sets.single;
      expect(initial.reps, isNull);
      expect(initial.previousReps, isNull);
      expect(initial.durationSeconds, 30);
      expect(initial.previousDurationSeconds, isNull);
      await expectLater(
        store.saveSet(current.id, exercise.id, initial.id, reps: 40),
        throwsFormatException,
      );

      await store.setRestSeconds(current.id, 60);
      final saved = await store.saveMeasuredSet(
        current.id,
        exercise.id,
        initial.id,
        durationSeconds: 42,
      );
      expect(saved.restEndsAt, isNotNull);
      await store.copyLastSet(current.id, exercise.id);
      final resumed = await store.load();
      final copied = resumed.active!.exercises.single.sets.last;
      expect(copied.id, isNot(initial.id));
      expect(copied.durationSeconds, 42);
      expect(copied.completed, isFalse);

      await store.finish(current.id);
      await store.saveMeasuredSet(
        current.id,
        exercise.id,
        initial.id,
        durationSeconds: 45,
      );
      final next = await _startExercise(store, _plank);
      final nextExercise = next.exercises.single;
      expect(nextExercise.sets.single.durationSeconds, 45);
      expect(nextExercise.sets.single.previousDurationSeconds, 45);
      final withCopy = await store.copySet(
        next.id,
        nextExercise.id,
        sourceSessionId: current.id,
        sourceSetId: initial.id,
      );
      expect(withCopy.exercises.single.sets.last.durationSeconds, 45);
      expect(
        (await store.load()).history.last.exercises.single.sets.single.reps,
        12,
      );
    },
  );

  test(
    'keeps elapsed time and distance when swapping or adding sets',
    () async {
      final day = TrainingDay(
        id: 'cardio',
        name: 'Cardio',
        exercises: [_distanceTarget],
      );
      final session = await store.start(day: day);
      final exercise = session.exercises.single;
      expect(exercise.sets, hasLength(2));
      expect(exercise.sets.first.durationSeconds, 420);
      expect(exercise.sets.first.distanceKm, 1.2);

      final first = exercise.sets.first.id;
      await expectLater(
        store.saveMeasuredSet(
          session.id,
          exercise.id,
          first,
          durationSeconds: 420,
        ),
        throwsFormatException,
      );
      await expectLater(
        store.saveMeasuredSet(
          session.id,
          exercise.id,
          first,
          durationSeconds: 420,
          distanceKm: 0,
        ),
        throwsFormatException,
      );
      await expectLater(
        store.saveMeasuredSet(
          session.id,
          exercise.id,
          first,
          durationSeconds: 420,
          distanceKm: 1.2,
          weightKg: 20,
        ),
        throwsFormatException,
      );
      await store.saveMeasuredSet(
        session.id,
        exercise.id,
        first,
        durationSeconds: 435,
        distanceKm: 1.25,
      );

      final swapped = await store.swapExercise(
        session.id,
        exercise.id,
        _elliptical,
      );
      expect(swapped.exercises, hasLength(2));
      expect(swapped.exercises.first.sets.single.durationSeconds, 435);
      expect(swapped.exercises.first.sets.single.distanceKm, 1.25);
      expect(swapped.exercises.first.sets.single.completed, isTrue);
      final replacement = swapped.exercises.last;
      expect(replacement.sets.single.durationSeconds, 420);
      expect(replacement.sets.single.distanceKm, 1.2);
      expect(replacement.sets.single.completed, isFalse);
      final expanded = await store.addSet(session.id, replacement.id);
      expect(expanded.exercises.last.sets.last.durationSeconds, 420);
      expect(expanded.exercises.last.sets.last.distanceKm, 1.2);
    },
  );

  test(
    'round-trips measured plan targets and saved workouts through FIT2',
    () async {
      final planStore = TrainingPlanStore(
        directoryProvider: () async => directory,
      );
      final day = TrainingDay(
        id: 'timed',
        name: 'Zeittraining',
        exercises: [
          _distanceTarget,
          const PlannedExercise(
            id: 'planned-hold',
            source: _weightedHold,
            sets: 1,
            targetDurationSeconds: 40,
            targetWeightKg: 10,
          ),
        ],
      );
      final plan = TrainingPlan(
        id: 'measured',
        name: 'Mit Messwerten',
        days: [day],
      );
      await planStore.save(plan);
      final persisted = (await planStore.load()).single;
      expect(persisted.days.single.exercises.first.targetDistanceKm, 1.2);
      expect(persisted.days.single.exercises.last.targetDurationSeconds, 40);
      final session = await store.start(
        day: persisted.days.single,
        planId: plan.id,
      );
      final run = session.exercises.first;
      final hold = session.exercises.last;
      await store.saveMeasuredSet(
        session.id,
        run.id,
        run.sets.first.id,
        durationSeconds: 450,
        distanceKm: 1.25,
      );
      await store.saveMeasuredSet(
        session.id,
        hold.id,
        hold.sets.first.id,
        durationSeconds: 41,
        weightKg: 12.5,
      );
      await store.finish(session.id);

      final source = BackupService(directoryProvider: () async => directory);
      final targetDirectory = await Directory.systemTemp.createTemp(
        'fitness-measurement-restore-',
      );
      addTearDown(() => targetDirectory.delete(recursive: true));
      final target = BackupService(
        directoryProvider: () async => targetDirectory,
      );
      final exported = await source.create(BackupKind.training);
      expect(exported.code, startsWith('FIT2.'));
      expect(
        () => BackupCodec.decode(exported.code.replaceFirst('FIT2.', 'FIT1.')),
        throwsFormatException,
      );
      await target.restore(await target.read(exported.code));
      final restored = await WorkoutStore(
        directoryProvider: () async => targetDirectory,
      ).load();
      final sets = restored.history.single.exercises
          .map((exercise) => exercise.sets.single)
          .toList();
      expect(
        (sets.first.reps, sets.first.durationSeconds, sets.first.distanceKm),
        (null, 450, 1.25),
      );
      expect(
        (sets.last.reps, sets.last.durationSeconds, sets.last.weightKg),
        (null, 41, 12.5),
      );

      final planOnly = await source.create(BackupKind.plan, planId: plan.id);
      expect(planOnly.code, startsWith('FIT2.'));
      await target.restore(await target.read(planOnly.code));
      final targetPlans = await TrainingPlanStore(
        directoryProvider: () async => targetDirectory,
      ).load();
      final copy = targetPlans.singleWhere((plan) => plan.id != persisted.id);
      expect(copy.days.single.exercises.first.targetDistanceKm, 1.2);
      expect(copy.days.single.exercises.first.targetDurationSeconds, 420);
      expect(copy.days.single.exercises.last.targetWeightKg, 10);
      expect(copy.days.single.exercises.last.targetDurationSeconds, 40);
    },
  );

  test('keeps FIT1 repetition plans importable', () async {
    const plan = TrainingPlan(
      id: 'legacy',
      name: 'Wie bisher',
      days: [
        TrainingDay(
          id: 'day',
          name: 'Montag',
          exercises: [
            PlannedExercise(
              id: 'exercise',
              source: _legacyPlank,
              sets: 3,
              reps: 10,
              targetWeightKg: 9.5,
            ),
          ],
        ),
      ],
    );
    final code = BackupCodec.encode(
      const BackupPayload(kind: BackupKind.plan, plans: [plan], devices: []),
    );
    expect(code, startsWith('FIT1.'));
    final decoded = BackupCodec.decode(code)
        .plans
        .single
        .days
        .single
        .exercises
        .single;
    expect(decoded.source.tracking, ExerciseTracking.weightReps);
    expect(decoded.reps, 10);
    expect(decoded.targetWeightKg, 9.5);
    expect(decoded.targetDurationSeconds, isNull);
    expect(decoded.targetDistanceKm, isNull);
  });
}

Future<WorkoutSession> _startExercise(
  WorkoutStore store,
  PlanExerciseSource source,
) async {
  final session = await store.start();
  return store.addExercise(session.id, source);
}

const _legacyPlank = PlanExerciseSource(name: 'Plank', exerciseId: 'plank');
const _plank = PlanExerciseSource(
  name: 'Plank',
  exerciseId: 'plank',
  tracking: ExerciseTracking.time,
  loadMode: ExerciseLoadMode.bodyweight,
);
const _treadmill = PlanExerciseSource(
  name: 'Laufband',
  exerciseId: 'treadmill',
  tracking: ExerciseTracking.distanceTime,
);
const _elliptical = PlanExerciseSource(
  name: 'Crosstrainer',
  exerciseId: 'elliptical',
  tracking: ExerciseTracking.distanceTime,
);
const _weightedHold = PlanExerciseSource(
  name: 'Kurzhantel halten',
  exerciseId: 'weighted-hold',
  tracking: ExerciseTracking.timeWeight,
);
const _distanceTarget = PlannedExercise(
  id: 'planned-run',
  source: _treadmill,
  sets: 2,
  targetDurationSeconds: 420,
  targetDistanceKm: 1.2,
);
