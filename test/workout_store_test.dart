import 'dart:io';

import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  late DateTime now;

  WorkoutStore store() =>
      WorkoutStore(directoryProvider: () async => directory, clock: () => now);

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('fitness-workout-store-');
    now = DateTime.utc(2026, 12, 5, 10);
    addTearDown(() => directory.delete(recursive: true));
  });

  test(
    'resumes an offline workout, preserves timer and stores corrections',
    () async {
      var session = await store().start(
        day: _day('push', _firstPress),
        planId: 'plan',
      );
      expect(session.planId, 'plan');
      expect(session.dayId, 'push');
      expect(session.startedAt, now);
      expect(session.exercises.single.sets.map((set) => set.reps), [10, 10]);
      expect(session.exercises.single.sets.map((set) => set.weightKg), [
        30,
        30,
      ]);
      expect(session.exercises.single.sets.first.previousReps, isNull);

      await store().setRestSeconds(session.id, 90);
      final exercise = session.exercises.single;
      final first = exercise.sets.first;
      session = await store().saveSet(
        session.id,
        exercise.id,
        first.id,
        reps: 8,
        weightKg: 32.5,
      );
      final deadline = now.add(const Duration(seconds: 90));
      expect(session.restEndsAt, deadline);

      now = now.add(const Duration(seconds: 10));
      final resumed = (await store().load()).active!;
      expect(resumed.id, session.id);
      expect(resumed.restEndsAt, deadline);
      expect(resumed.restSeconds, 90);
      expect(resumed.exercises.single.sets.first.completed, isTrue);
      expect(resumed.exercises.single.sets.last.completed, isFalse);
      expect(resumed.exercises.single.sets.first.weightKg, 32.5);

      final adjusted = await store().adjustRest(session.id, seconds: 15);
      session = await store().saveSet(
        session.id,
        exercise.id,
        first.id,
        reps: 9,
        weightKg: 33.5,
      );
      expect(session.restEndsAt, adjusted.restEndsAt);
      expect(session.restEndsAt, deadline.add(const Duration(seconds: 15)));
      final skipped = await store().adjustRest(session.id, skip: true);
      expect(skipped.restEndsAt, isNull);
      expect(skipped.restSeconds, 90);

      final finished = await store().finish(session.id);
      expect(finished.completedAt, now);
      expect(finished.restEndsAt, isNull);
      expect(finished.exercises.single.sets.single.reps, 9);
      expect(finished.exercises.single.sets.single.weightKg, 33.5);

      final updatedHistory = await store().saveSet(
        session.id,
        exercise.id,
        first.id,
        reps: 10,
        weightKg: 33.5,
      );
      expect(updatedHistory.completedAt, now);
      final reloaded = await store().load();
      expect(reloaded.active, isNull);
      expect(reloaded.history.single.exercises.single.sets.single.reps, 10);
    },
  );

  test(
    'prefills from the same day and exact device before other history',
    () async {
      await _recordWorkout(
        store(),
        _day('push-a', _firstPress),
        reps: 6,
        weight: 40,
      );
      now = now.add(const Duration(days: 1));
      await _recordWorkout(
        store(),
        _day('push-b', _firstPress),
        reps: 8,
        weight: 50,
      );
      now = now.add(const Duration(days: 1));
      await _recordWorkout(
        store(),
        _day('push-a', _secondPress),
        reps: 12,
        weight: 65,
      );

      const renamedDevice = PlanExerciseSource(
        name: 'Beinpresse am Fenster',
        exerciseId: 'leg-press',
        deviceId: 'machine-one',
      );
      final sameDay = await store().start(day: _day('push-a', renamedDevice));
      final firstSet = sameDay.exercises.single.sets.first;
      expect(firstSet.reps, 6);
      expect(firstSet.weightKg, 40);
      expect(firstSet.previousReps, 6);
      expect(firstSet.previousWeightKg, 40);
      await store().discard(sameDay.id);

      final otherDay = await store().start(day: _day('push-c', renamedDevice));
      expect(otherDay.exercises.single.sets.first.weightKg, 50);
      await store().discard(otherDay.id);

      final generic = await store().start(day: _day('push-a', _genericPress));
      final genericSet = generic.exercises.single.sets.first;
      expect(genericSet.weightKg, 30);
      expect(genericSet.previousWeightKg, isNull);
    },
  );

  test('swap keeps completed sets on their original device', () async {
    await _recordWorkout(
      store(),
      _day('push-b', _secondPress),
      reps: 7,
      weight: 60,
    );
    now = now.add(const Duration(days: 1));

    var session = await store().start(day: _day('push-a', _firstPress));
    final firstExercise = session.exercises.single;
    await store().saveSet(
      session.id,
      firstExercise.id,
      firstExercise.sets.first.id,
      reps: 8,
      weightKg: 35,
    );
    session = await store().swapExercise(
      session.id,
      firstExercise.id,
      _secondPress,
    );

    expect(session.exercises.map((exercise) => exercise.source.deviceId), [
      _firstPress.deviceId,
      _secondPress.deviceId,
    ]);
    final originalSet = session.exercises.first.sets.single;
    expect(originalSet.completed, isTrue);
    expect(originalSet.weightKg, 35);

    final replacement = session.exercises.last;
    final replacementSet = replacement.sets.single;
    expect(replacementSet.completed, isFalse);
    expect(replacementSet.weightKg, 60);
    expect(replacementSet.previousWeightKg, 60);
    await store().saveSet(
      session.id,
      replacement.id,
      replacementSet.id,
      reps: 9,
      weightKg: 58,
    );

    session = await store().addSet(session.id, replacement.id);
    final addedSet = session.exercises.last.sets.last;
    expect(addedSet.reps, 9);
    expect(addedSet.weightKg, 58);
    session = await store().swapExercise(
      session.id,
      replacement.id,
      _genericPress,
    );
    expect(session.exercises.last.sets.single.weightKg, isNull);

    await store().finish(session.id);
    final history = (await store().load()).history.first;
    expect(history.exercises.map((exercise) => exercise.source.deviceId), [
      _firstPress.deviceId,
      _secondPress.deviceId,
    ]);
    expect(history.exercises.map((exercise) => exercise.sets.single.weightKg), [
      35,
      58,
    ]);
  });

  test(
    'serializes competing starts and can add a free exercise and extra set',
    () async {
      final initial = store().start();
      await expectLater(store().start(), throwsStateError);
      var session = await initial;
      expect(session.name, 'Free workout');
      final legacy = WorkoutSession.fromJson({
        ...session.toJson(),
        'name': 'Freies Training',
      });
      expect(legacy.displayName, 'Free workout');
      expect(legacy.toJson()['name'], 'Freies Training');
      expect(session.exercises, isEmpty);
      await expectLater(store().finish(session.id), throwsStateError);

      session = await store().addExercise(session.id, _firstPress);
      final exercise = session.exercises.single;
      final set = exercise.sets.single;
      expect(set.reps, 10);
      expect(set.weightKg, isNull);
      expect(set.completed, isFalse);
      await expectLater(
        store().saveSet(session.id, exercise.id, set.id, reps: 0),
        throwsFormatException,
      );

      session = await store().addSet(session.id, exercise.id);
      expect(session.exercises.single.sets, hasLength(2));
      expect(session.exercises.single.sets.first.completed, isFalse);
      await store().discard(session.id);
      expect((await store().load()).active, isNull);
    },
  );

  test('copies the last completed set as a separate editable set', () async {
    final day = _day('push', _firstPress);
    await _recordWorkout(store(), day, reps: 10, weight: 40);
    now = now.add(const Duration(days: 1));

    final session = await store().start(day: day);
    final exercise = session.exercises.single;
    final original = exercise.sets.first;
    final planned = exercise.sets.last;
    await expectLater(
      store().copyLastSet(session.id, exercise.id),
      throwsStateError,
    );

    await store().setRestSeconds(session.id, 90);
    final saved = await store().saveSet(
      session.id,
      exercise.id,
      original.id,
      reps: 8,
      weightKg: 37.5,
    );
    now = now.add(const Duration(seconds: 10));
    await store().copyLastSet(session.id, exercise.id);

    final resumed = (await store().load()).active!;
    final sets = resumed.exercises.single.sets;
    final copy = sets.last;
    expect(sets.map((set) => set.id), [original.id, planned.id, copy.id]);
    expect(sets.map((set) => set.id).toSet(), hasLength(3));
    expect(sets.map((set) => set.completed), [true, false, false]);
    expect(sets.map((set) => set.reps), [8, 10, 8]);
    expect(sets.map((set) => set.weightKg), [37.5, 40, 37.5]);
    expect(copy.previousReps, isNull);
    expect(copy.previousWeightKg, isNull);
    expect(resumed.restEndsAt, saved.restEndsAt);

    await store().saveSet(
      session.id,
      exercise.id,
      copy.id,
      reps: 7,
      weightKg: copy.weightKg,
    );
    await store().finish(session.id);
    final history = (await store().load()).history.first;
    final completed = history.exercises.single.sets;
    expect(completed.map((set) => set.id), [original.id, copy.id]);
    expect(completed.map((set) => set.reps), [8, 7]);
    expect(completed.map((set) => set.weightKg), [37.5, 37.5]);
  });

  test(
    'adds a set from the last current row even with conflicting history',
    () async {
      final day = _day('push', _firstPress);
      await _recordWorkout(store(), day, reps: 12, weight: 55);
      now = now.add(const Duration(days: 1));

      final session = await store().start(day: day);
      final exercise = session.exercises.single;
      final last = exercise.sets.last;
      expect((last.reps, last.weightKg), (12, 55.0));

      await store().setRestSeconds(session.id, 90);
      final saved = await store().saveSet(
        session.id,
        exercise.id,
        last.id,
        reps: 6,
      );
      final updated = await store().addSet(session.id, exercise.id);
      final sets = updated.exercises.single.sets;

      expect(sets.map((set) => (set.reps, set.weightKg, set.completed)), [
        (12, 55.0, false),
        (6, null, true),
        (6, null, false),
      ]);
      expect(sets.map((set) => set.id).toSet(), hasLength(3));
      expect(updated.restEndsAt, saved.restEndsAt);
      expect(
        (await store().load()).active!.exercises.single.sets.last.id,
        sets.last.id,
      );
    },
  );

  test('copies a chosen row only from its exact active exercise', () async {
    var session = await store().start(day: _day('push', _firstPress));
    session = await store().addExercise(session.id, _firstPress);
    final exercise = session.exercises.first;
    final duplicate = session.exercises.last;
    final first = exercise.sets.first;
    final second = exercise.sets.last;
    await store().saveSet(
      session.id,
      exercise.id,
      first.id,
      reps: 5,
      weightKg: 20,
    );

    await expectLater(
      store().copyCurrentSet(session.id, duplicate.id, first.id),
      throwsStateError,
    );
    await store().copyCurrentSet(session.id, exercise.id, first.id);
    await store().copyCurrentSet(
      session.id,
      exercise.id,
      second.id,
      reps: 7,
      useDraftValues: true,
    );

    final reloaded = (await store().load()).active!;
    expect(reloaded.exercises.last.sets.single.id, duplicate.sets.single.id);
    final sets = reloaded.exercises.first.sets;
    expect(sets.map((set) => (set.reps, set.weightKg, set.completed)), [
      (5, 20.0, true),
      (10, 30.0, false),
      (5, 20.0, false),
      (7, null, false),
    ]);
    expect(sets.map((set) => set.id).toSet(), hasLength(4));
  });

  test(
    'copies an unfinished timed row with only the entered measurements',
    () async {
      final session = await store().start();
      final withTreadmill = await store().addExercise(
        session.id,
        const PlanExerciseSource(
          name: 'Laufband',
          exerciseId: 'treadmill',
          tracking: ExerciseTracking.distanceTime,
          loadMode: ExerciseLoadMode.bodyweight,
        ),
      );
      final treadmill = withTreadmill.exercises.single;
      final original = treadmill.sets.single;
      await expectLater(
        store().copyCurrentSet(
          session.id,
          treadmill.id,
          original.id,
          durationSeconds: 240,
          distanceKm: -1,
          useDraftValues: true,
        ),
        throwsFormatException,
      );
      final updated = await store().copyCurrentSet(
        session.id,
        treadmill.id,
        original.id,
        durationSeconds: 240,
        useDraftValues: true,
      );
      final sets = updated.exercises.single.sets;
      expect(
        sets.map((set) => (set.durationSeconds, set.distanceKm, set.completed)),
        [(null, null, false), (240, null, false)],
      );
      expect(sets.last.id, isNot(original.id));
    },
  );

  test('copies a selected set from the current or a past workout', () async {
    final day = _day('push', _firstPress);
    await _recordWorkout(store(), day, reps: 11, weight: 0);
    now = now.add(const Duration(days: 1));
    await _recordWorkout(
      store(),
      _day('push', _secondPress),
      reps: 12,
      weight: 60,
    );
    final history = (await store().load()).history;
    final archived = history.last;
    final wrongDevice = history.first;
    final archivedSet = completedSetsForSource(archived, _firstPress).single;
    expect(completedSetsForSource(wrongDevice, _firstPress), isEmpty);

    final session = await store().start(day: day);
    final exercise = session.exercises.single;
    final earlier = exercise.sets.first;
    final later = exercise.sets.last;
    await store().saveSet(session.id, exercise.id, earlier.id, reps: 6);
    await store().saveSet(
      session.id,
      exercise.id,
      later.id,
      reps: 5,
      weightKg: 38,
    );
    final withOpenSet = await store().addSet(session.id, exercise.id);
    final open = withOpenSet.exercises.single.sets.last;
    expect(
      completedSetsForSource(withOpenSet, _firstPress).map((set) => set.id),
      [earlier.id, later.id],
    );

    await expectLater(
      store().copySet(
        session.id,
        exercise.id,
        sourceSessionId: session.id,
        sourceSetId: open.id,
      ),
      throwsStateError,
    );
    await expectLater(
      store().copySet(
        session.id,
        exercise.id,
        sourceSessionId: wrongDevice.id,
        sourceSetId: wrongDevice.exercises.single.sets.single.id,
      ),
      throwsStateError,
    );

    final fromEarlier = await store().copySet(
      session.id,
      exercise.id,
      sourceSessionId: session.id,
      sourceSetId: earlier.id,
    );
    final copyOfEarlier = fromEarlier.exercises.single.sets.last;
    final fromArchive = await store().copySet(
      session.id,
      exercise.id,
      sourceSessionId: archived.id,
      sourceSetId: archivedSet.id,
    );
    final copyOfArchived = fromArchive.exercises.single.sets.last;

    final reloaded = await store().load();
    final sets = reloaded.active!.exercises.single.sets;
    expect(sets.map((set) => set.id), [
      earlier.id,
      later.id,
      open.id,
      copyOfEarlier.id,
      copyOfArchived.id,
    ]);
    expect(sets.map((set) => set.id).toSet(), hasLength(5));
    expect(sets.map((set) => (set.reps, set.weightKg, set.completed)), [
      (6, null, true),
      (5, 38.0, true),
      (open.reps, open.weightKg, false),
      (6, null, false),
      (11, 0.0, false),
    ]);
    final archivedOriginal = reloaded.history.last.exercises.single.sets.single;
    expect(archivedOriginal.id, archivedSet.id);
    expect(archivedOriginal.reps, 11);
    expect(archivedOriginal.weightKg, 0);
    expect(archivedOriginal.completed, isTrue);
  });

  test(
    'removes sets from the active exercise and can add to it after reloading',
    () async {
      final day = _day('push', _firstPress);
      await _recordWorkout(store(), day, reps: 12, weight: 40);
      final archived = (await store().load()).history.single;
      final archivedExercise = archived.exercises.single;
      final archivedSet = archivedExercise.sets.single;
      now = now.add(const Duration(days: 1));

      final session = await store().start(day: day);
      final exercise = session.exercises.single;
      final first = exercise.sets.first;
      final second = exercise.sets.last;
      await store().setRestSeconds(session.id, 60);
      final saved = await store().saveSet(
        session.id,
        exercise.id,
        first.id,
        reps: 8,
        weightKg: 35,
      );

      await expectLater(
        store().removeSet(archived.id, archivedExercise.id, archivedSet.id),
        throwsStateError,
      );
      final withoutOpenSet = await store().removeSet(
        session.id,
        exercise.id,
        second.id,
      );
      expect(withoutOpenSet.exercises.single.sets.single.id, first.id);
      expect(withoutOpenSet.restEndsAt, saved.restEndsAt);
      expect(withoutOpenSet.restEndsAt, isNotNull);

      await store().removeSet(session.id, exercise.id, first.id);
      final reloaded = await store().load();
      expect(reloaded.history.single.toJson(), archived.toJson());
      final empty = reloaded.active!;
      expect(empty.id, session.id);
      expect(empty.exercises.single.id, exercise.id);
      expect(empty.exercises.single.sets, isEmpty);
      expect(empty.restEndsAt, isNull);
      expect(empty.restSeconds, 60);
      await expectLater(store().finish(session.id), throwsStateError);

      final restored = await store().addSet(session.id, exercise.id);
      expect(restored.exercises.single.id, exercise.id);
      final replacement = restored.exercises.single.sets.single;
      expect(replacement.id, isNot(first.id));
      expect(replacement.completed, isFalse);
      expect((replacement.reps, replacement.weightKg), (12, 40.0));
      expect(
        (replacement.previousReps, replacement.previousWeightKg),
        (12, 40.0),
      );
    },
  );

  test('removes exact exercise instances and retains the plan', () async {
    final day = _day('push', _firstPress);
    final plan = TrainingPlan(id: 'plan', name: 'Beintraining', days: [day]);
    final planStore = TrainingPlanStore(
      directoryProvider: () async => directory,
    );
    await planStore.save(plan);
    var session = await store().start(day: day, planId: plan.id);
    session = await store().addExercise(session.id, _firstPress);
    final planned = session.exercises.first;
    final extra = session.exercises.last;

    await store().setRestSeconds(session.id, 90);
    await store().saveSet(
      session.id,
      planned.id,
      planned.sets.first.id,
      reps: 8,
      weightKg: 30,
    );
    final saved = await store().saveSet(
      session.id,
      extra.id,
      extra.sets.single.id,
      reps: 6,
      weightKg: 40,
    );
    await expectLater(
      store().removeSet(session.id, extra.id, planned.sets.first.id),
      throwsStateError,
    );

    final retained = await store().removeExercise(session.id, planned.id);
    expect(retained.exercises.single.id, extra.id);
    expect(retained.exercises.single.sets.single.weightKg, 40);
    expect(retained.restEndsAt, saved.restEndsAt);
    await expectLater(
      store().removeExercise(session.id, planned.id),
      throwsStateError,
    );
    await store().removeExercise(session.id, extra.id);

    final empty = (await store().load()).active!;
    expect(empty.id, session.id);
    expect(empty.planId, plan.id);
    expect(empty.exercises, isEmpty);
    expect(empty.restEndsAt, isNull);
    expect(empty.restSeconds, 90);
    expect((await planStore.load()).single.toJson(), plan.toJson());

    final resumed = await store().addExercise(session.id, _secondPress);
    expect(resumed.exercises.single.source.deviceId, _secondPress.deviceId);
    expect(resumed.exercises.single.sets.single.completed, isFalse);
  });

  test('changes the completion time and persists the new order', () async {
    await _recordWorkout(store(), _day('push', _firstPress), reps: 8);
    final first = (await store().load()).history.single;
    now = now.add(const Duration(hours: 1));
    await _recordWorkout(store(), _day('push', _firstPress), reps: 9);
    final second = (await store().load()).history.first;
    final correctedTime = now.add(const Duration(minutes: 10));

    final updated = await store().updateCompletionTime(
      first.id,
      correctedTime.toLocal(),
    );
    expect(updated.completedAt, correctedTime);
    expect(updated.completedAt!.isUtc, isTrue);
    expect(updated.startedAt, first.startedAt);
    expect(updated.toJson()['exercises'], first.toJson()['exercises']);
    await expectLater(
      store().updateCompletionTime(
        first.id,
        first.startedAt.subtract(const Duration(seconds: 1)),
      ),
      throwsArgumentError,
    );

    final reloaded = await store().load();
    expect(reloaded.history.map((workout) => workout.id), [
      first.id,
      second.id,
    ]);
    expect(reloaded.history.first.completedAt, correctedTime);
  });

  test('deletes only the selected completed training', () async {
    await _recordWorkout(store(), _day('push', _firstPress), reps: 8);
    final first = (await store().load()).history.single;
    now = now.add(const Duration(days: 1));
    await _recordWorkout(store(), _day('push', _firstPress), reps: 9);
    final second = (await store().load()).history.first;
    final active = await store().start();

    await store().deleteCompletedWorkout(first.id);
    await expectLater(
      store().deleteCompletedWorkout(active.id),
      throwsStateError,
    );
    await expectLater(
      store().deleteCompletedWorkout(first.id),
      throwsStateError,
    );

    final reloaded = await store().load();
    expect(reloaded.active!.toJson(), active.toJson());
    expect(reloaded.history.single.toJson(), second.toJson());
  });

  test('moves a completed training to active and finishes it once', () async {
    final session = await store().start(
      day: _day('push', _firstPress),
      planId: 'plan',
    );
    final exercise = session.exercises.single;
    final originalSet = exercise.sets.first;
    await store().setRestSeconds(session.id, 90);
    await store().saveSet(
      session.id,
      exercise.id,
      originalSet.id,
      reps: 8,
      weightKg: 32.5,
    );
    now = now.add(const Duration(minutes: 30));
    final finished = await store().finish(session.id);
    final active = await store().start();

    await expectLater(store().reopenWorkout(finished.id), throwsStateError);
    final unchanged = await store().load();
    expect(unchanged.active!.id, active.id);
    expect(unchanged.history.single.toJson(), finished.toJson());
    await store().discard(active.id);

    final reopened = await store().reopenWorkout(finished.id);
    expect(reopened.id, finished.id);
    expect(reopened.name, finished.name);
    expect(reopened.planId, 'plan');
    expect(reopened.dayId, 'push');
    expect(reopened.startedAt, finished.startedAt);
    expect(reopened.completedAt, isNull);
    expect(reopened.restEndsAt, isNull);
    expect(reopened.restSeconds, 90);
    expect(reopened.exercises.single.id, exercise.id);
    expect(reopened.toJson()['exercises'], finished.toJson()['exercises']);
    final reloaded = await store().load();
    expect(reloaded.active!.toJson(), reopened.toJson());
    expect(reloaded.history, isEmpty);

    final extended = await store().addSet(reopened.id, exercise.id);
    final newSet = extended.exercises.single.sets.last;
    await store().saveSet(reopened.id, exercise.id, newSet.id, reps: 7);
    now = now.add(const Duration(minutes: 30));
    await store().finish(reopened.id);
    final history = await store().load();
    expect(history.active, isNull);
    expect(history.history.single.id, finished.id);
    expect(history.history.single.completedAt, now);
    expect(
      history.history.single.exercises.single.sets.map((set) => set.reps),
      [8, 7],
    );
  });
}

const _firstPress = PlanExerciseSource(
  name: 'Beinpresse links',
  exerciseId: 'leg-press',
  deviceId: 'machine-one',
);

const _secondPress = PlanExerciseSource(
  name: 'Beinpresse rechts',
  exerciseId: 'leg-press',
  deviceId: 'machine-two',
);

const _genericPress = PlanExerciseSource(
  name: 'Beinpresse',
  exerciseId: 'leg-press',
);

TrainingDay _day(String id, PlanExerciseSource source) => TrainingDay(
  id: id,
  name: 'Beine',
  exercises: [
    PlannedExercise(
      id: 'planned-press',
      source: source,
      sets: 2,
      reps: 10,
      targetWeightKg: 30,
    ),
  ],
);

Future<void> _recordWorkout(
  WorkoutStore store,
  TrainingDay day, {
  required int reps,
  double? weight,
}) async {
  final session = await store.start(day: day);
  final exercise = session.exercises.single;
  await store.saveSet(
    session.id,
    exercise.id,
    exercise.sets.first.id,
    reps: reps,
    weightKg: weight,
  );
  await store.finish(session.id);
}
