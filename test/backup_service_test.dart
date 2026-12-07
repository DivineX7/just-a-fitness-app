import 'dart:convert';
import 'dart:io';

import 'package:fitness_app/backup_codec.dart';
import 'package:fitness_app/backup_service.dart';
import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/local_fitness_storage.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory sourceDirectory;
  late Directory targetDirectory;

  setUp(() async {
    sourceDirectory = await Directory.systemTemp.createTemp(
      'fitness-backup-source-',
    );
    addTearDown(() => sourceDirectory.delete(recursive: true));
    targetDirectory = await Directory.systemTemp.createTemp(
      'fitness-backup-target-',
    );
    addTearDown(() => targetDirectory.delete(recursive: true));
  });

  test('imports one selected plan with only the devices it needs', () async {
    final devices = _devices(sourceDirectory);
    final kept = await devices.add(
      name: 'Latzug links',
      exerciseId: 'lat-pulldown',
    );
    final omitted = await devices.add(
      name: 'Latzug rechts',
      exerciseId: 'lat-pulldown',
    );
    final selected = _planFor(kept, id: 'selection');
    await _plans(sourceDirectory).save(selected);
    await _plans(sourceDirectory).save(_planFor(omitted, id: 'other'));
    await _recordWorkout(
      _workouts(sourceDirectory),
      selected,
      reps: 8,
      kg: 52.75,
    );
    await _plans(targetDirectory)
        .save(const TrainingPlan(id: 'selection', name: 'Lokaler Plan'));

    final exported = await _backup(sourceDirectory)
        .create(BackupKind.plan, planId: selected.id);
    final target = _backup(targetDirectory);
    final preview = await target.read(exported.code);
    expect(preview.kind, BackupKind.plan);
    expect(preview.plans.map((plan) => plan.id), [selected.id]);
    expect(preview.devices.map((device) => device.id), [kept.id]);
    expect(preview.workouts.history, isEmpty);
    expect(await _devices(targetDirectory).load(), isEmpty);

    final imported = await target.restore(preview);
    expect(imported.plans, 1);
    expect(imported.devices, 1);
    expect(imported.workouts, 0);
    expect((await target.restore(preview)).changed, isFalse);
    final plans = await _plans(targetDirectory).load();
    expect(plans, hasLength(2));
    expect(plans.first.name, 'Lokaler Plan');
    final copy = plans.last;
    expect(copy.id, isNot(selected.id));
    expect(copy.days.single.id, isNot(selected.days.single.id));
    final exercise = copy.days.single.exercises.single;
    expect(exercise.id, isNot(selected.days.single.exercises.single.id));
    expect(exercise.source.deviceId, kept.id);
    expect(exercise.targetWeightKg, 50.5);
    expect((await _workouts(targetDirectory).load()).history, isEmpty);
  });

  test('restores a full code, then adds photos from a file backup', () async {
    final photo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOQr4kDAAG3APqGADOGAAAAAElFTkSuQmCC',
    );
    final device = await _devices(sourceDirectory).add(
      name: 'Latzug mit Foto',
      manufacturer: 'Technogym',
      notes: 'Sitzstufe 4',
      exerciseId: 'lat-pulldown',
      photoBytes: photo,
    );
    final plan = _planFor(device);
    await _plans(sourceDirectory).save(plan);
    final workouts = _workouts(sourceDirectory);
    final recorded = await _recordWorkout(workouts, plan, reps: 8, kg: 52.75);
    final active = await workouts.start(day: plan.days.single, planId: plan.id);
    final source = _backup(sourceDirectory);
    final code = await source.create(BackupKind.training);
    final file = await source.create(BackupKind.withPhotos);
    expect(code.photoCount, 0);
    expect(file.photoCount, 1);

    final target = _backup(targetDirectory);
    final preview = await target.read(code.code);
    expect(preview.photos, isEmpty);
    expect(await _plans(targetDirectory).load(), isEmpty);
    final restored = await target.restore(preview);
    expect(restored.plans, 1);
    expect(restored.devices, 1);
    expect(restored.workouts, 1);
    expect(restored.activeWorkout, isTrue);
    expect(restored.photos, 0);
    expect((await _devices(targetDirectory).load()).single.photoPath, isNull);
    final restoredPlan = (await _plans(targetDirectory).load()).single;
    expect(restoredPlan.id, plan.id);
    expect(restoredPlan.days.single.id, plan.days.single.id);
    expect(
      restoredPlan.days.single.exercises.single.source.deviceId,
      device.id,
    );
    final workoutsAfter = await _workouts(targetDirectory).load();
    expect(workoutsAfter.active?.id, active.id);
    expect(workoutsAfter.active?.dayId, plan.days.single.id);
    final logged = workoutsAfter.history.single;
    expect(logged.id, recorded.id);
    expect(logged.planId, plan.id);
    final exercise = logged.exercises.single;
    expect(exercise.source.deviceId, device.id);
    expect(exercise.sets.single.reps, 8);
    expect(exercise.sets.single.weightKg, 52.75);

    final withPhoto = await target.read(file.code);
    final attached = await target.restore(withPhoto);
    expect(attached.photos, 1);
    expect(attached.devices + attached.plans + attached.workouts, 0);
    final restoredDevice = (await _devices(targetDirectory).load()).single;
    expect(restoredDevice.id, device.id);
    expect(restoredDevice.notes, 'Sitzstufe 4');
    final photoFile = File(restoredDevice.photoPath!);
    expect(photoFile.parent.absolute.path, targetDirectory.absolute.path);
    expect(await photoFile.readAsBytes(), orderedEquals(photo));
    expect((await target.restore(withPhoto)).changed, isFalse);
  });

  test('keeps ongoing and completed workouts when merging a code', () async {
    final incomingDevice = await _devices(sourceDirectory)
        .add(name: 'Studio A');
    final localDevice = await _devices(targetDirectory).add(name: 'Studio B');
    final incomingPlan = _planFor(incomingDevice, id: 'remote');
    final localPlan = _planFor(localDevice, id: 'local');
    await _plans(sourceDirectory).save(incomingPlan);
    await _plans(targetDirectory).save(localPlan);
    final incoming = await _recordWorkout(
      _workouts(sourceDirectory),
      incomingPlan,
      reps: 9,
      kg: 25,
    );
    final targetWorkouts = _workouts(targetDirectory);
    final existing = await _recordWorkout(
      targetWorkouts,
      localPlan,
      reps: 10,
      kg: 30,
    );
    final active = await targetWorkouts.start(
      day: localPlan.days.single,
      planId: localPlan.id,
    );

    final source = _backup(sourceDirectory);
    final target = _backup(targetDirectory);
    final incomingCode = await source.create(BackupKind.training);
    final merged = await target.restore(await target.read(incomingCode.code));
    expect(merged.workouts, 1);
    expect(merged.activeWorkout, isFalse);
    final after = await targetWorkouts.load();
    expect(after.active?.id, active.id);
    expect(
      after.history.map((session) => session.id),
      unorderedEquals([existing.id, incoming.id]),
    );
    expect(
      (await _plans(targetDirectory).load()).map((plan) => plan.id),
      unorderedEquals(['local', 'remote']),
    );

    await _workouts(sourceDirectory)
        .start(day: incomingPlan.days.single, planId: incomingPlan.id);
    final conflictingCode = await source.create(BackupKind.training);
    final conflictingPreview = await target.read(conflictingCode.code);
    await expectLater(target.restore(conflictingPreview), throwsStateError);
    expect((await targetWorkouts.load()).active?.id, active.id);
    expect((await targetWorkouts.load()).history, hasLength(2));
  });

  test('rejects a damaged checksum before any import', () async {
    final code = (await _backup(sourceDirectory).create(BackupKind.training))
        .code;
    final last = code.endsWith('0') ? '1' : '0';
    await expectLater(
      _backup(targetDirectory)
          .read('${code.substring(0, code.length - 1)}$last'),
      throwsFormatException,
    );
    expect(await _plans(targetDirectory).load(), isEmpty);
    expect(await _devices(targetDirectory).load(), isEmpty);
    expect((await _workouts(targetDirectory).load()).history, isEmpty);
  });

  test(
    'copies FIT3 custom exercises and all assignments of a plan device',
    () async {
      final devices = _devices(sourceDirectory);
      final standalone = await devices.addCustomExercise(
        name: 'Eigenes Intervall',
        tracking: ExerciseTracking.time,
        notes: 'Nach dem zweiten Satz wechseln.',
      );
      final assigned = await devices.addCustomExercise(name: 'Sitzend ziehen');
      final unrelated = await devices.addCustomExercise(name: 'Nicht im Plan');
      final device = await devices.add(
        name: 'Doppelseil',
        exerciseIds: ['lat-pulldown', assigned.id],
      );
      final linkedPlan = _planFor(device);
      final plan = TrainingPlan(
        id: linkedPlan.id,
        name: linkedPlan.name,
        days: [
          TrainingDay(
            id: linkedPlan.days.single.id,
            name: 'Intervall',
            exercises: [
              ...linkedPlan.days.single.exercises,
              PlannedExercise(
                id: 'custom-interval',
                source: PlanExerciseSource(
                  name: standalone.name,
                  exerciseId: standalone.id,
                  tracking: standalone.tracking,
                  loadMode: standalone.loadMode,
                ),
                sets: 2,
                targetDurationSeconds: 30,
              ),
            ],
          ),
        ],
      );
      await _plans(sourceDirectory).save(plan);

      final source = _backup(sourceDirectory);
      final target = _backup(targetDirectory);
      final code = await source.create(BackupKind.plan, planId: plan.id);
      expect(code.code, startsWith('FIT3.'));
      expect(
        () => BackupCodec.decode(code.code.replaceFirst('FIT3.', 'FIT2.')),
        throwsFormatException,
      );
      final preview = await target.read(code.code);
      expect(
        preview.customExercises.map((exercise) => exercise.id),
        unorderedEquals([standalone.id, assigned.id]),
      );
      expect(preview.devices.single.exerciseIds, ['lat-pulldown', assigned.id]);
      final result = await target.restore(preview);
      expect(result.customExercises, 2);
      expect(result.devices, 1);
      final restored = (await _plans(targetDirectory).load()).single;
      expect(
        restored.days.single.exercises.last.source.exerciseId,
        standalone.id,
      );
      expect(restored.days.single.exercises.last.targetDurationSeconds, 30);
      final storedDevice = (await _devices(targetDirectory).load()).single;
      expect(storedDevice.exerciseIds, ['lat-pulldown', assigned.id]);
      final storedExercises = await _devices(targetDirectory)
          .loadCustomExercises();
      expect(storedExercises.first.notes, standalone.notes);
      expect((await target.restore(preview)).changed, isFalse);

      final fullCode = await source.create(BackupKind.training);
      final fullPreview = await target.read(fullCode.code);
      expect(
        fullPreview.customExercises.map((exercise) => exercise.id),
        contains(unrelated.id),
      );
      final merged = await target.restore(fullPreview);
      expect(merged.customExercises, 1);
      expect(merged.devices, 0);
      expect(
        await _devices(targetDirectory).loadCustomExercises(),
        hasLength(3),
      );
    },
  );

  test(
    'keeps per-set targets when restoring a plan or the entire backup',
    () async {
      final devices = _devices(sourceDirectory);
      final custom = await devices.addCustomExercise(name: 'Pausiertes Ziehen');
      final device = await devices.add(
        name: 'Kabelzug',
        exerciseIds: ['lat-pulldown', custom.id],
      );
      final plan = _planFor(
        device,
        setTargets: const [
          PlannedSetTarget(reps: 12, weightKg: 6.25),
          PlannedSetTarget(reps: 8, weightKg: 10),
          PlannedSetTarget(reps: 6),
        ],
      );
      await _plans(sourceDirectory).save(plan);

      final source = _backup(sourceDirectory);
      final target = _backup(targetDirectory);
      for (final kind in [BackupKind.plan, BackupKind.training]) {
        final exported = await source.create(kind, planId: plan.id);
        expect(exported.code, startsWith('FIT4.'));
        for (final obsoletePrefix in ['FIT1.', 'FIT2.', 'FIT3.']) {
          expect(
            () => BackupCodec.decode(
              exported.code.replaceFirst('FIT4.', obsoletePrefix),
            ),
            throwsFormatException,
          );
        }
        final preview = await target.read(exported.code);
        expect(preview.customExercises.single.id, custom.id);
        expect((await target.restore(preview)).plans, 1);
        expect((await target.restore(preview)).changed, isFalse);
      }

      final restoredPlans = await _plans(targetDirectory).load();
      expect(restoredPlans, hasLength(2));
      expect(restoredPlans.map((entry) => entry.id), contains(plan.id));
      for (final restored in restoredPlans) {
        final exercise = restored.days.single.exercises.single;
        expect(exercise.sets, 3);
        expect(exercise.setTargets!.map((target) => target.reps), [12, 8, 6]);
        expect(exercise.setTargets!.map((target) => target.weightKg), [
          6.25,
          10.0,
          null,
        ]);
        expect(exercise.source.deviceId, device.id);
      }
    },
  );

  test(
    'recovers a published import after only its first file was installed',
    () async {
      final device = await _devices(sourceDirectory).add(name: 'Studio A');
      final plan = _planFor(device);
      final done = await _recordWorkout(
        _workouts(sourceDirectory),
        plan,
        reps: 7,
        kg: 48.5,
      );
      final stage = Directory(
        '${targetDirectory.path}${Platform.pathSeparator}.fitness-import',
      );
      await stage.create();
      await localDataFile(
        stage,
        'devices.json',
      ).writeAsBytes(DeviceStore.encodeSnapshot([device]));
      await localDataFile(
        stage,
        'workouts.json',
      ).writeAsBytes(WorkoutStore.encodeSnapshot(WorkoutData(history: [done])));
      await localDataFile(
        stage,
        'commit.json',
      ).writeAsString(jsonEncode(['devices.json', 'workouts.json']));
      await localDataFile(
        stage,
        'devices.json',
      ).rename(localDataFile(targetDirectory, 'devices.json').path);

      final recovered = await _workouts(targetDirectory).load();
      expect(recovered.history.single.id, done.id);
      expect(
        recovered.history.single.exercises.single.source.deviceId,
        device.id,
      );
      expect((await _devices(targetDirectory).load()).single.id, device.id);
      expect(await stage.exists(), isFalse);
    },
  );
}

BackupService _backup(Directory directory) =>
    BackupService(directoryProvider: () async => directory);

DeviceStore _devices(Directory directory) =>
    DeviceStore(directoryProvider: () async => directory);

TrainingPlanStore _plans(Directory directory) =>
    TrainingPlanStore(directoryProvider: () async => directory);

WorkoutStore _workouts(Directory directory) =>
    WorkoutStore(directoryProvider: () async => directory);

TrainingPlan _planFor(
  StudioDevice device, {
  String id = 'plan',
  List<PlannedSetTarget>? setTargets,
}) => TrainingPlan(
  id: id,
  name: device.name,
  days: [
    TrainingDay(
      id: '$id-day',
      name: 'Oberkörper',
      exercises: [
        PlannedExercise(
          id: '$id-exercise',
          source: PlanExerciseSource(
            name: device.name,
            deviceId: device.id,
            exerciseId: device.exerciseId,
          ),
          sets: setTargets?.length ?? 2,
          reps: 10,
          targetWeightKg: 50.5,
          setTargets: setTargets,
        ),
      ],
    ),
  ],
);

Future<WorkoutSession> _recordWorkout(
  WorkoutStore store,
  TrainingPlan plan, {
  required int reps,
  required double kg,
}) async {
  final active = await store.start(day: plan.days.single, planId: plan.id);
  final exercise = active.exercises.single;
  await store.saveSet(
    active.id,
    exercise.id,
    exercise.sets.first.id,
    reps: reps,
    weightKg: kg,
  );
  return store.finish(active.id);
}
