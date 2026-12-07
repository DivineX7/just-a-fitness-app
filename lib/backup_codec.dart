import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'device_data.dart';
import 'exercise_tracking.dart';
import 'training_plan_data.dart';
import 'workout_data.dart';

enum BackupKind { plan, training, withPhotos }

class BackupPayload {
  const BackupPayload({
    required this.kind,
    required this.plans,
    required this.devices,
    this.customExercises = const [],
    this.workouts = const WorkoutData(),
    this.photos = const {},
  });

  final BackupKind kind;
  final List<TrainingPlan> plans;
  final List<StudioDevice> devices;
  final List<CustomExercise> customExercises;
  final WorkoutData workouts;
  final Map<String, Uint8List> photos;
}

class BackupCodec {
  static const _prefixes = ['FIT1.', 'FIT2.', 'FIT3.', 'FIT4.'];
  static const _digestLength = 64;
  static const _maxCompressedBytes = 32 * 1024 * 1024;
  static const _maxJsonBytes = 64 * 1024 * 1024;
  static const _maxPhotoBytes = 8 * 1024 * 1024;
  static const maxEncodedLength =
      ((_maxCompressedBytes + 2) ~/ 3) * 4 + 6 + _digestLength;

  static String encode(BackupPayload payload) {
    _validate(payload);
    final photoIds = payload.photos.keys.toList()..sort();
    final json = utf8.encode(
      jsonEncode({
        'kind': payload.kind.name,
        'plans': payload.plans.map((plan) => plan.toJson()).toList(),
        'devices': payload.devices.map((device) => device.toJson()).toList(),
        if (payload.customExercises.isNotEmpty)
          'customExercises': payload.customExercises
              .map((exercise) => exercise.toJson())
              .toList(),
        'active': payload.workouts.active?.toJson(),
        'history': payload.workouts.history
            .map((session) => session.toJson())
            .toList(),
        if (payload.kind == BackupKind.withPhotos)
          'photos': {
            for (final id in photoIds) id: base64Encode(payload.photos[id]!),
          },
      }),
    );
    if (json.length > _maxJsonBytes) throw _tooLarge;

    final compressed = gzip.encode(json);
    if (compressed.length > _maxCompressedBytes) throw _tooLarge;
    final data = base64UrlEncode(compressed).replaceAll('=', '');
    final prefix = _prefixes[_requiredVersion(payload) - 1];
    return '$prefix$data.${sha256.convert(compressed)}';
  }

  static BackupPayload decode(String code) {
    if (code.length > maxEncodedLength) throw _tooLarge;
    final text = code.trim();
    final version =
        _prefixes.indexWhere((prefix) => text.startsWith(prefix)) + 1;
    if (version == 0) {
      throw const FormatException('Das Format der Sicherung ist unbekannt.');
    }
    final prefixLength = _prefixes[version - 1].length;
    final separator = text.length - _digestLength - 1;
    if (separator <= prefixLength || text[separator] != '.') throw _invalid;

    final List<int> compressed;
    try {
      final encoded = text.substring(prefixLength, separator);
      compressed = base64Url.decode(base64Url.normalize(encoded));
    } on FormatException {
      throw _invalid;
    }
    if (compressed.length > _maxCompressedBytes) throw _tooLarge;
    if (sha256.convert(compressed).toString() !=
        text.substring(separator + 1)) {
      throw const FormatException(
        'Die Prüfsumme stimmt nicht. Die Sicherung ist beschädigt.',
      );
    }

    final output = _LimitedOutput(_maxJsonBytes);
    final decoder = gzip.decoder.startChunkedConversion(output);
    decoder.add(compressed);
    decoder.close();
    final decoded = _record(jsonDecode(utf8.decode(output.takeBytes())));
    final payload = _decodePayload(decoded);
    if (version < _requiredVersion(payload)) throw _invalid;
    _validate(payload);
    return payload;
  }

  static int _requiredVersion(BackupPayload payload) {
    if (payload.plans.any(
      (plan) => plan.days.any(
        (day) => day.exercises.any((exercise) => exercise.setTargets != null),
      ),
    )) {
      return 4;
    }
    if (_hasLibrary(payload)) return 3;
    return _hasTypedSource(payload) ? 2 : 1;
  }

  static bool _hasLibrary(BackupPayload payload) =>
      payload.customExercises.isNotEmpty ||
      payload.devices.any((device) => device.exerciseIds.length > 1);

  static bool _hasTypedSource(BackupPayload payload) {
    bool typed(PlanExerciseSource source) =>
        source.tracking != ExerciseTracking.weightReps ||
        source.loadMode != ExerciseLoadMode.external;
    return payload.plans.any(
          (plan) => plan.days.any(
            (day) => day.exercises.any((exercise) => typed(exercise.source)),
          ),
        ) ||
        [?payload.workouts.active, ...payload.workouts.history].any(
          (session) =>
              session.exercises.any((exercise) => typed(exercise.source)),
        );
  }

  static BackupPayload _decodePayload(Map<String, Object?> data) {
    final kind = BackupKind.values.firstWhere(
      (kind) => kind.name == data['kind'],
      orElse: () => throw _invalid,
    );
    final photos = data.containsKey('photos')
        ? _record(data['photos'])
        : const <String, Object?>{};
    return BackupPayload(
      kind: kind,
      plans: _list(data['plans'], TrainingPlan.fromJson),
      devices: _list(data['devices'], StudioDevice.fromJson),
      customExercises: data.containsKey('customExercises')
          ? _list(data['customExercises'], CustomExercise.fromJson)
          : const [],
      workouts: WorkoutData(
        active: data['active'] == null
            ? null
            : WorkoutSession.fromJson(data['active']),
        history: _list(data['history'], WorkoutSession.fromJson),
      ),
      photos: Map.unmodifiable({
        for (final entry in photos.entries)
          entry.key: _decodePhoto(entry.value),
      }),
    );
  }

  static void _validate(BackupPayload payload) {
    final active = payload.workouts.active;
    if (payload.kind == BackupKind.plan &&
        (payload.plans.length != 1 ||
            active != null ||
            payload.workouts.history.isNotEmpty)) {
      throw _invalid;
    }
    if (payload.kind != BackupKind.withPhotos && payload.photos.isNotEmpty) {
      throw _invalid;
    }
    if (active?.completedAt != null ||
        payload.workouts.history.any(
          (session) => session.completedAt == null,
        )) {
      throw _invalid;
    }

    final deviceIds = _unique(payload.devices.map((device) => device.id));
    final customIds = _unique(
      payload.customExercises.map((exercise) => exercise.id),
    );
    for (final exercise in payload.customExercises) {
      if (!CustomExercise.isId(exercise.id) || exercise.name.trim().isEmpty) {
        throw _invalid;
      }
    }
    for (final device in payload.devices) {
      if (!_deviceId.hasMatch(device.id) || device.name.trim().isEmpty) {
        throw _invalid;
      }
      _unique(device.exerciseIds);
      for (final exerciseId in device.exerciseIds) {
        if (exerciseId.isEmpty || exerciseId != exerciseId.trim()) {
          throw _invalid;
        }
        _validateCustomExercise(exerciseId, customIds);
      }
    }
    for (final entry in payload.photos.entries) {
      if (!deviceIds.contains(entry.key)) throw _invalid;
      _validatePhoto(entry.value);
    }

    _unique(payload.plans.map((plan) => plan.id));
    for (final plan in payload.plans) {
      _unique(plan.days.map((day) => day.id));
      for (final day in plan.days) {
        _unique(day.exercises.map((exercise) => exercise.id));
        for (final exercise in day.exercises) {
          _validateSource(exercise.source, deviceIds, customIds);
          exercise.validateTargets();
        }
      }
    }

    final sessions = [?active, ...payload.workouts.history];
    _unique(sessions.map((session) => session.id));
    for (final session in sessions) {
      _unique(session.exercises.map((exercise) => exercise.id));
      for (final exercise in session.exercises) {
        _validateSource(exercise.source, deviceIds, customIds);
        _unique(exercise.sets.map((set) => set.id));
        if (session.completedAt != null &&
            exercise.sets.any((set) => !set.completed)) {
          throw _invalid;
        }
        for (final set in exercise.sets) {
          exercise.source.validateMeasurements(
            reps: set.reps,
            weightKg: set.weightKg,
            durationSeconds: set.durationSeconds,
            distanceKm: set.distanceKm,
            allowMissingTimedMetrics: !set.completed,
          );
        }
      }
    }
  }

  static void _validateSource(
    PlanExerciseSource source,
    Set<String> deviceIds,
    Set<String> customIds,
  ) {
    final deviceId = source.deviceId;
    if (deviceId != null && !deviceIds.contains(deviceId)) {
      throw const FormatException(
        'Ein benötigtes Gerät fehlt in der Sicherung.',
      );
    }
    _validateCustomExercise(source.exerciseId, customIds);
  }

  static void _validateCustomExercise(String? exerciseId, Set<String> ids) {
    if (exerciseId != null &&
        exerciseId.startsWith('custom:') &&
        !ids.contains(exerciseId)) {
      throw const FormatException(
        'Eine benötigte eigene Übung fehlt in der Sicherung.',
      );
    }
  }

  static Uint8List _decodePhoto(Object? value) {
    if (value is! String || value.length > ((_maxPhotoBytes + 2) ~/ 3) * 4) {
      throw _invalidPhoto;
    }
    try {
      return base64Decode(value);
    } on FormatException {
      throw _invalidPhoto;
    }
  }

  static void _validatePhoto(Uint8List bytes) {
    const signature = [137, 80, 78, 71, 13, 10, 26, 10];
    if (bytes.length < 45 || bytes.length > _maxPhotoBytes) throw _invalidPhoto;
    for (var i = 0; i < signature.length; i++) {
      if (bytes[i] != signature[i]) throw _invalidPhoto;
    }

    final data = ByteData.sublistView(bytes);
    const ihdr = 0x49484452;
    const idat = 0x49444154;
    const iend = 0x49454e44;
    final width = data.getUint32(16);
    final height = data.getUint32(20);
    if (data.getUint32(8) != 13 ||
        data.getUint32(12) != ihdr ||
        width < 1 ||
        width > 1200 ||
        height < 1 ||
        height > 1200) {
      throw _invalidPhoto;
    }

    var hasPixels = false;
    for (var offset = 33; offset + 12 <= bytes.length;) {
      final length = data.getUint32(offset);
      final type = data.getUint32(offset + 4);
      offset += length + 12;
      if (offset > bytes.length) break;
      if (type == idat && length > 0) hasPixels = true;
      if (type == iend) {
        if (length == 0 && hasPixels && offset == bytes.length) return;
        break;
      }
    }
    throw _invalidPhoto;
  }
}

class _LimitedOutput implements Sink<List<int>> {
  _LimitedOutput(this.limit);

  final int limit;
  final _bytes = BytesBuilder();

  @override
  void add(List<int> data) {
    if (_bytes.length + data.length > limit) throw _tooLarge;
    _bytes.add(data);
  }

  @override
  void close() {}

  Uint8List takeBytes() => _bytes.takeBytes();
}

final _deviceId = RegExp(r'^[0-9a-f]{32}$');
const _invalid = FormatException('Die Sicherung enthält ungültige Daten.');
const _invalidPhoto = FormatException(
  'Ein Gerätefoto in der Sicherung ist ungültig.',
);
const _tooLarge = FormatException('Die Sicherung ist zu groß.');

Map<String, Object?> _record(Object? value) {
  if (value is! Map<String, Object?>) throw _invalid;
  return value;
}

List<T> _list<T>(Object? value, T Function(Object?) decode) {
  if (value is! List<Object?>) throw _invalid;
  return List.unmodifiable(value.map(decode));
}

Set<String> _unique(Iterable<String> values) {
  final ids = <String>{};
  for (final id in values) {
    if (!ids.add(id)) throw _invalid;
  }
  return ids;
}
