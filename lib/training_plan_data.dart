import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'app_language.dart';
import 'exercise_catalog.dart';
import 'exercise_tracking.dart';
import 'local_fitness_storage.dart';

class PlanExerciseSource {
  const PlanExerciseSource({
    required this.name,
    this.exerciseId,
    this.deviceId,
    this.tracking = ExerciseTracking.weightReps,
    this.loadMode = ExerciseLoadMode.external,
  });

  final String name;
  final String? exerciseId;
  final String? deviceId;
  final ExerciseTracking tracking;
  final ExerciseLoadMode loadMode;

  String get displayName => nameFor(AppLanguage.english);

  String nameFor(AppLanguage language) => ExerciseCatalog.displaySourceName(
    name: name,
    exerciseId: exerciseId,
    deviceId: deviceId,
    language: language,
  );

  factory PlanExerciseSource.fromJson(Object? json) {
    final fields = _record(json);
    final exerciseId = _optionalIdentifier(fields['exerciseId']);
    final deviceId = _optionalIdentifier(fields['deviceId']);
    if (exerciseId == null && deviceId == null) {
      throw const FormatException(
        'A planned exercise must reference an exercise or equipment.',
      );
    }
    return PlanExerciseSource(
      name: _name(fields['name']),
      exerciseId: exerciseId,
      deviceId: deviceId,
      tracking: ExerciseTracking.fromKey(fields['tracking']),
      loadMode: ExerciseLoadMode.fromKey(fields['loadMode']),
    );
  }

  Map<String, Object?> toJson() => {
    'name': name,
    'exerciseId': exerciseId,
    'deviceId': deviceId,
    if (tracking != ExerciseTracking.weightReps) 'tracking': tracking.key,
    if (loadMode != ExerciseLoadMode.external) 'loadMode': loadMode.key,
  };

  void validateMeasurements({
    int? reps,
    double? weightKg,
    int? durationSeconds,
    double? distanceKm,
    bool allowMissingTimedMetrics = false,
  }) {
    if (tracking.usesReps ? reps == null || reps < 1 : reps != null) {
      throw const FormatException('The reps do not match the exercise.');
    }
    if ((!tracking.usesWeight && weightKg != null) ||
        (weightKg != null && (!weightKg.isFinite || weightKg < 0))) {
      throw const FormatException('The weight is invalid.');
    }
    if ((!tracking.usesDuration && durationSeconds != null) ||
        (tracking.usesDuration &&
            durationSeconds == null &&
            !allowMissingTimedMetrics) ||
        (durationSeconds != null && durationSeconds < 1)) {
      throw const FormatException('The duration is invalid.');
    }
    if ((!tracking.usesDistance && distanceKm != null) ||
        (tracking.usesDistance &&
            distanceKm == null &&
            !allowMissingTimedMetrics) ||
        (distanceKm != null && (!distanceKm.isFinite || distanceKm <= 0))) {
      throw const FormatException('The distance is invalid.');
    }
  }
}

class PlannedSetTarget {
  const PlannedSetTarget({
    this.reps,
    this.weightKg,
    this.durationSeconds,
    this.distanceKm,
  });

  final int? reps;
  final double? weightKg;
  final int? durationSeconds;
  final double? distanceKm;

  factory PlannedSetTarget._fromJson(Object? json) {
    final fields = _record(json);
    final reps = fields['reps'];
    final weight = fields['targetWeightKg'];
    final duration = fields['targetDurationSeconds'];
    final distance = fields['targetDistanceKm'];
    if ((reps != null && reps is! int) ||
        (weight != null && weight is! num) ||
        (duration != null && duration is! int) ||
        (distance != null && distance is! num)) {
      throw const FormatException('The set targets are invalid.');
    }
    return PlannedSetTarget(
      reps: reps as int?,
      weightKg: (weight as num?)?.toDouble(),
      durationSeconds: duration as int?,
      distanceKm: (distance as num?)?.toDouble(),
    );
  }

  void _validate(PlanExerciseSource source) {
    source.validateMeasurements(
      reps: reps,
      weightKg: weightKg,
      durationSeconds: durationSeconds,
      distanceKm: distanceKm,
    );
  }

  Map<String, Object?> _toJson() => {
    'reps': reps,
    'targetWeightKg': weightKg,
    if (durationSeconds != null) 'targetDurationSeconds': durationSeconds,
    if (distanceKm != null) 'targetDistanceKm': distanceKm,
  };
}

class PlannedExercise {
  const PlannedExercise({
    required this.id,
    required this.source,
    required this.sets,
    this.reps,
    this.targetWeightKg,
    this.targetDurationSeconds,
    this.targetDistanceKm,
    this.setTargets,
  });

  final String id;
  final PlanExerciseSource source;
  final int sets;
  final int? reps;
  final double? targetWeightKg;
  final int? targetDurationSeconds;
  final double? targetDistanceKm;
  final List<PlannedSetTarget>? setTargets;

  PlannedSetTarget get defaultSetTarget => PlannedSetTarget(
    reps: reps,
    weightKg: targetWeightKg,
    durationSeconds: targetDurationSeconds,
    distanceKm: targetDistanceKm,
  );

  factory PlannedExercise._fromJson(Object? json) {
    final fields = _record(json);
    final defaults = PlannedSetTarget._fromJson(fields);
    final exercise = PlannedExercise(
      id: _identifier(fields['id']),
      source: PlanExerciseSource.fromJson(fields['source']),
      sets: _positiveInteger(fields['sets']),
      reps: defaults.reps,
      targetWeightKg: defaults.weightKg,
      targetDurationSeconds: defaults.durationSeconds,
      targetDistanceKm: defaults.distanceKm,
      setTargets: fields.containsKey('setTargets')
          ? _readList(fields['setTargets'], PlannedSetTarget._fromJson)
          : null,
    );
    exercise.validateTargets();
    return exercise;
  }

  void validateTargets() {
    _positiveInteger(sets);
    defaultSetTarget._validate(source);
    final targets = setTargets;
    if (targets == null) return;
    if (targets.length != sets) {
      throw const FormatException(
        'The set count does not match the number of set targets.',
      );
    }
    for (final target in targets) {
      target._validate(source);
    }
  }

  Map<String, Object?> _toJson() => {
    'id': id,
    'source': source.toJson(),
    'sets': sets,
    ...defaultSetTarget._toJson(),
    if (setTargets case final targets?)
      'setTargets': targets.map((target) => target._toJson()).toList(),
  };
}

class TrainingDay {
  const TrainingDay({
    required this.id,
    required this.name,
    this.exercises = const [],
  });

  final String id;
  final String name;
  final List<PlannedExercise> exercises;

  factory TrainingDay._fromJson(Object? json) {
    final fields = _record(json);
    return TrainingDay(
      id: _identifier(fields['id']),
      name: _name(fields['name']),
      exercises: _readList(fields['exercises'], PlannedExercise._fromJson),
    );
  }

  Map<String, Object?> _toJson() => {
    'id': id,
    'name': name,
    'exercises': exercises.map((exercise) => exercise._toJson()).toList(),
  };
}

String trainingDayLabel(
  int index, {
  AppLanguage language = AppLanguage.english,
}) => language.text('Session ${index + 1}', 'Einheit ${index + 1}');

class TrainingPlan {
  const TrainingPlan({
    required this.id,
    required this.name,
    this.days = const [],
  });

  final String id;
  final String name;
  final List<TrainingDay> days;

  factory TrainingPlan.fromJson(Object? json) {
    final fields = _record(json);
    return TrainingPlan(
      id: _identifier(fields['id']),
      name: _name(fields['name']),
      days: _readList(fields['days'], TrainingDay._fromJson),
    );
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'days': days.map((day) => day._toJson()).toList(),
  };
}

String newTrainingPlanId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

class TrainingPlanStore {
  TrainingPlanStore({Future<Directory> Function()? directoryProvider})
    : _storage = LocalFitnessStorage(directoryProvider: directoryProvider);

  static const _version = 1;

  final LocalFitnessStorage _storage;

  Future<List<TrainingPlan>> load() => _storage.run(readSnapshot);

  Future<void> save(TrainingPlan plan) async {
    // Capture and validate the draft before waiting for preceding operations.
    final snapshot = TrainingPlan.fromJson(plan.toJson());
    await _storage.run((directory) async {
      final plans = (await readSnapshot(directory)).toList();
      final index = plans.indexWhere((item) => item.id == snapshot.id);
      if (index == -1) {
        plans.add(snapshot);
      } else {
        plans[index] = snapshot;
      }

      await writeLocalData(
        localDataFile(directory, 'training_plans.json'),
        encodeSnapshot(plans),
      );
    });
  }

  static Uint8List encodeSnapshot(List<TrainingPlan> plans) => utf8.encode(
    jsonEncode({
      'version': _version,
      'plans': plans.map((plan) => plan.toJson()).toList(),
    }),
  );

  static Future<List<TrainingPlan>> readSnapshot(Directory directory) async {
    final file = localDataFile(directory, 'training_plans.json');
    if (!await file.exists()) return const [];
    final data = _record(jsonDecode(await file.readAsString()));
    if (data['version'] != _version) {
      throw const FormatException(
        'The workout plan data version is not supported.',
      );
    }

    return _readList(data['plans'], TrainingPlan.fromJson);
  }
}

Map<String, Object?> _record(Object? value) {
  if (value is! Map<String, Object?>) {
    throw const FormatException('A saved workout plan is invalid.');
  }
  return value;
}

List<T> _readList<T>(Object? value, T Function(Object?) decode) {
  if (value is! List<Object?>) {
    throw const FormatException('A list in the workout plan is invalid.');
  }
  return List<T>.unmodifiable(value.map(decode));
}

String _name(Object? value) {
  if (value is! String || value.trim().isEmpty) {
    throw const FormatException('A name is missing from the workout plan.');
  }
  return value.trim();
}

String _identifier(Object? value) {
  if (value is! String || value.isEmpty || value != value.trim()) {
    throw const FormatException('An ID in the workout plan is invalid.');
  }
  return value;
}

String? _optionalIdentifier(Object? value) =>
    value == null ? null : _identifier(value);

int _positiveInteger(Object? value) {
  if (value is! int || value < 1) {
    throw const FormatException('Sets and reps must be positive.');
  }
  return value;
}
