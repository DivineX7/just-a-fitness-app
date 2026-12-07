import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/local_fitness_storage.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'finds exercises by German and English names, equipment and aliases',
    () {
      Iterable<String> results(String query) => starterExercises
          .where((exercise) => exercise.matches(query))
          .map((exercise) => exercise.id);

      expect(results('Latzug'), contains('lat-pulldown'));
      expect(results('Lat Pulldown'), contains('lat-pulldown'));
      expect(results('Kabelzug'), contains('lat-pulldown'));
      expect(results('PEC deck'), contains('machine-chest-fly'));
      expect(results('Bankdruecken'), contains('barbell-bench-press'));
      expect(results('unbekanntes Studio-Gerät'), isEmpty);
    },
  );

  test('restores own devices and stored photos from a fresh store', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fitness-device-store-',
    );
    addTearDown(() => directory.delete(recursive: true));
    Future<Directory> location() async => directory;

    final photo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGOQr4kDAAG3APqGADOGAAAAAElFTkSuQmCC',
    );
    final store = DeviceStore(directoryProvider: location);
    final saved = await Future.wait([
      store.add(
        name: '  Latzug – Studio A  ',
        manufacturer: ' Technogym ',
        model: 'Selection 900',
        exerciseId: 'lat-pulldown',
        notes: 'Sitz auf Stufe 4',
        photoBytes: photo,
      ),
      store.add(name: 'Latzug – Studio B', exerciseId: 'lat-pulldown'),
    ]);

    final restored = await DeviceStore(directoryProvider: location).load();
    expect(
      restored.map((device) => device.id),
      saved.map((device) => device.id),
    );
    expect(restored.first.id, isNot(restored.last.id));

    final photographedDevice = restored.first;
    expect(photographedDevice.name, 'Latzug – Studio A');
    expect(photographedDevice.manufacturer, 'Technogym');
    expect(photographedDevice.model, 'Selection 900');
    expect(photographedDevice.exerciseId, 'lat-pulldown');
    expect(photographedDevice.notes, 'Sitz auf Stufe 4');
    expect(photographedDevice.matches('technogym 900'), isTrue);
    expect(photographedDevice.photoPath, endsWith('.png'));
    expect(
      await File(photographedDevice.photoPath!).readAsBytes(),
      orderedEquals(photo),
    );
    expect(restored.last.photoPath, isNull);
  });

  test(
    'renames a legacy device and keeps its history across photo changes',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'fitness-device-edit-',
      );
      addTearDown(() => directory.delete(recursive: true));
      Future<Directory> location() async => directory;
      const id = 'aabbccddeeffaabbccddeeffaabbccdd';
      await localDataFile(directory, 'devices.json').writeAsString(
        jsonEncode({
          'version': 1,
          'devices': [
            {'id': id, 'name': 'Alter Latzug', 'exerciseId': 'lat-pulldown'},
          ],
        }),
      );

      final store = DeviceStore(directoryProvider: location);
      final before = (await store.load()).single;
      expect(before.exerciseIds, ['lat-pulldown']);
      final workouts = WorkoutStore(directoryProvider: location);
      final active = await workouts.start();
      final added = await workouts.addExercise(
        active.id,
        PlanExerciseSource(
          name: before.name,
          exerciseId: before.exerciseId,
          deviceId: before.id,
        ),
      );
      final firstExercise = added.exercises.single;
      await workouts.saveSet(
        active.id,
        firstExercise.id,
        firstExercise.sets.single.id,
        reps: 6,
        weightKg: 20,
      );
      await workouts.finish(active.id);

      final own = await store.addCustomExercise(
        name: '  Rudern mit Griffeinsatz  ',
        equipment: 'Einsatz',
        tracking: ExerciseTracking.time,
      );
      final photo = Uint8List.fromList([0, 1, 2]);
      final renamed = await store.update(
        id: id,
        name: 'Neuer Name',
        exerciseIds: ['lat-pulldown', own.id, 'lat-pulldown'],
        photoBytes: photo,
      );
      expect(renamed.id, before.id);
      expect(renamed.exerciseIds, ['lat-pulldown', own.id]);
      expect(
        await File(renamed.photoPath!).readAsBytes(),
        orderedEquals(photo),
      );

      final replacement = Uint8List.fromList([3, 4, 5]);
      final edited = await store.update(
        id: id,
        name: renamed.name,
        photoBytes: replacement,
      );
      final savedPhoto = File(edited.photoPath!);
      expect(await savedPhoto.readAsBytes(), orderedEquals(replacement));
      await store.update(id: id, name: edited.name, removePhoto: true);
      expect(await savedPhoto.exists(), isFalse);

      final fresh = DeviceStore(directoryProvider: location);
      final loaded = (await fresh.load()).single;
      expect(loaded.name, 'Neuer Name');
      expect(loaded.exerciseIds, ['lat-pulldown', own.id]);
      expect(loaded.photoPath, isNull);
      final ownLoaded = (await fresh.loadCustomExercises()).single;
      expect(ownLoaded.matches('rudern einsatz'), isTrue);
      expect(ownLoaded.tracking, ExerciseTracking.time);

      final next = await workouts.start();
      final reused = await workouts.addExercise(
        next.id,
        PlanExerciseSource(
          name: loaded.name,
          exerciseId: loaded.exerciseId,
          deviceId: loaded.id,
        ),
      );
      expect(reused.exercises.single.sets.single.previousReps, 6);
    },
  );
}
