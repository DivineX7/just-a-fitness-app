import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'backup_codec.dart';
import 'device_data.dart';
import 'local_fitness_storage.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';

class BackupExport {
  const BackupExport({required this.code, required this.photoCount});

  final String code;
  final int photoCount;
}

class BackupImportResult {
  const BackupImportResult({
    required this.plans,
    required this.devices,
    required this.workouts,
    required this.photos,
    required this.activeWorkout,
    this.customExercises = 0,
  });

  final int plans;
  final int devices;
  final int workouts;
  final int photos;
  final int customExercises;
  final bool activeWorkout;

  bool get changed =>
      plans + devices + workouts + photos + customExercises > 0 ||
      activeWorkout;
}

class BackupService {
  BackupService({Future<Directory> Function()? directoryProvider})
    : _storage = LocalFitnessStorage(directoryProvider: directoryProvider);

  final LocalFitnessStorage _storage;

  Future<List<TrainingPlan>> listPlans() =>
      _storage.run(TrainingPlanStore.readSnapshot);

  Future<BackupExport> create(BackupKind kind, {String? planId}) async {
    final payload = await _storage.run((directory) async {
      final allPlans = await TrainingPlanStore.readSnapshot(directory);
      final library = await DeviceStore.readLibrarySnapshot(directory);
      final allDevices = library.devices;
      if (kind == BackupKind.plan) {
        final plan = allPlans.firstWhere(
          (plan) => plan.id == planId,
          orElse: () =>
              throw StateError('Der Trainingsplan wurde nicht gefunden.'),
        );
        final sources = [
          for (final day in plan.days)
            for (final exercise in day.exercises) exercise.source,
        ];
        final deviceIds = {for (final source in sources) ?source.deviceId};
        final devices = allDevices
            .where((device) => deviceIds.contains(device.id))
            .toList();
        final exerciseIds = {
          for (final source in sources) ?source.exerciseId,
          for (final device in devices) ...device.exerciseIds,
        };
        return BackupPayload(
          kind: kind,
          plans: [plan],
          devices: devices,
          customExercises: library.customExercises
              .where((exercise) => exerciseIds.contains(exercise.id))
              .toList(),
        );
      }

      final workouts = await WorkoutStore.readSnapshot(directory);
      final photos = <String, Uint8List>{};
      if (kind == BackupKind.withPhotos) {
        var photoBytes = 0;
        for (final device in allDevices) {
          final path = device.photoPath;
          if (path == null) continue;
          final file = File(path);
          if (!await file.exists()) continue;
          photoBytes += await file.length();
          if (photoBytes > 32 * 1024 * 1024) {
            throw const FormatException(
              'Die Gerätefotos sind für eine einzelne Sicherungsdatei zu groß.',
            );
          }
          photos[device.id] = await file.readAsBytes();
        }
      }
      return BackupPayload(
        kind: kind,
        plans: allPlans,
        devices: allDevices,
        customExercises: library.customExercises,
        workouts: workouts,
        photos: photos,
      );
    });
    final code = await Isolate.run(() => BackupCodec.encode(payload));
    return BackupExport(code: code, photoCount: payload.photos.length);
  }

  Future<BackupPayload> read(String code) =>
      Isolate.run(() => BackupCodec.decode(code));

  Future<BackupImportResult> restore(BackupPayload payload) => _storage.run((
    directory,
  ) async {
    final existingPlans = await TrainingPlanStore.readSnapshot(directory);
    final library = await DeviceStore.readLibrarySnapshot(directory);
    final existingWorkouts = payload.kind == BackupKind.plan
        ? const WorkoutData()
        : await WorkoutStore.readSnapshot(directory);
    final incomingActive = payload.workouts.active;
    final targetActive = existingWorkouts.active;
    final activeWasFinished =
        incomingActive != null &&
        existingWorkouts.history.any(
          (session) => session.id == incomingActive.id,
        );
    if (incomingActive != null &&
        !activeWasFinished &&
        targetActive != null &&
        incomingActive.id != targetActive.id) {
      throw StateError(
        'Die Sicherung enthält ein laufendes Training. Schließe zuerst das laufende Training auf diesem Gerät ab.',
      );
    }

    final staged = <String, Uint8List>{};
    final devices = {for (final device in library.devices) device.id: device};
    final customExercises = {
      for (final exercise in library.customExercises) exercise.id: exercise,
    };
    for (final exercise in payload.customExercises) {
      customExercises.putIfAbsent(exercise.id, () => exercise);
    }
    final addedCustomExercises =
        customExercises.length - library.customExercises.length;
    var addedDevices = 0;
    var addedPhotos = 0;
    for (final incoming in payload.devices) {
      final existing = devices[incoming.id];
      final photo = payload.photos[incoming.id];
      final name = 'device-${incoming.id}.png';
      final file = localDataFile(directory, name);
      if (photo != null &&
          (existing?.photoPath == null || !await file.exists())) {
        staged[name] = photo;
        devices[incoming.id] = (existing ?? incoming).withPhotoPath(file.path);
        addedPhotos++;
      } else if (existing == null) {
        devices[incoming.id] = incoming.withPhotoPath(null);
      }
      if (existing == null) addedDevices++;
    }
    if (addedDevices + addedPhotos + addedCustomExercises > 0) {
      staged['devices.json'] = DeviceStore.encodeSnapshot(
        devices.values.toList(),
        customExercises: customExercises.values.toList(),
      );
    }

    final plans = {for (final plan in existingPlans) plan.id: plan};
    for (final incoming in payload.plans) {
      final plan = payload.kind == BackupKind.plan
          ? _planCopy(incoming)
          : incoming;
      plans.putIfAbsent(plan.id, () => plan);
    }
    final addedPlans = plans.length - existingPlans.length;
    if (addedPlans > 0) {
      staged['training_plans.json'] = TrainingPlanStore.encodeSnapshot(
        plans.values.toList(),
      );
    }

    final active = targetActive ?? (activeWasFinished ? null : incomingActive);
    final restoredActive = active != null && targetActive == null;
    final history = {
      for (final session in existingWorkouts.history) session.id: session,
    };
    for (final session in payload.workouts.history) {
      if (session.id != active?.id) {
        history.putIfAbsent(session.id, () => session);
      }
    }
    final addedWorkouts = history.length - existingWorkouts.history.length;
    if (addedWorkouts > 0 || restoredActive) {
      final sessions = history.values.toList()
        ..sort(
          (first, second) => second.completedAt!.compareTo(first.completedAt!),
        );
      staged['workouts.json'] = WorkoutStore.encodeSnapshot(
        WorkoutData(active: active, history: sessions),
      );
    }

    if (staged.isNotEmpty) await LocalFitnessStorage.commit(directory, staged);
    return BackupImportResult(
      plans: addedPlans,
      devices: addedDevices,
      customExercises: addedCustomExercises,
      workouts: addedWorkouts,
      photos: addedPhotos,
      activeWorkout: restoredActive,
    );
  });
}

TrainingPlan _planCopy(TrainingPlan plan) {
  final id = _copyId(['plan copy', plan.toJson()]);
  return TrainingPlan(
    id: id,
    name: plan.name,
    days: [
      for (final day in plan.days)
        TrainingDay(
          id: _copyId([id, 'day', day.id]),
          name: day.name,
          exercises: [
            for (final exercise in day.exercises)
              PlannedExercise(
                id: _copyId([id, 'exercise', day.id, exercise.id]),
                source: exercise.source,
                sets: exercise.sets,
                reps: exercise.reps,
                targetWeightKg: exercise.targetWeightKg,
                targetDurationSeconds: exercise.targetDurationSeconds,
                targetDistanceKm: exercise.targetDistanceKm,
                setTargets: exercise.setTargets,
              ),
          ],
        ),
    ],
  );
}

String _copyId(List<Object?> key) =>
    sha256.convert(utf8.encode(jsonEncode(key))).toString().substring(0, 32);
