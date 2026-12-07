import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:fitness_app/backup_codec.dart';
import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'plan code round-trips targets and custom devices without local paths',
    () {
      final code = BackupCodec.encode(
        const BackupPayload(
          kind: BackupKind.plan,
          plans: [_plan],
          devices: [_device],
        ),
      );
      final restored = BackupCodec.decode(' \n$code\n');

      expect(restored.kind, BackupKind.plan);
      expect(restored.plans.single.toJson(), _plan.toJson());
      expect(restored.devices.single.id, _deviceId);
      expect(restored.devices.single.photoPath, isNull);
      expect(restored.devices.single.notes, 'Sitzstufe 3');
      expect(restored.photos, isEmpty);
      expect(restored.workouts.active, isNull);
      expect(restored.workouts.history, isEmpty);
      expect(BackupCodec.encode(restored), code);
    },
  );

  test('file backup round-trips photos and active and completed workouts', () {
    final photo = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jC90AAAAASUVORK5CYII=',
    );
    final active = _workout('session-active', completed: false);
    final completed = _workout('session-complete', completed: true);
    final restored = BackupCodec.decode(
      BackupCodec.encode(
        BackupPayload(
          kind: BackupKind.withPhotos,
          plans: const [_plan],
          devices: const [_device],
          workouts: WorkoutData(active: active, history: [completed]),
          photos: {_deviceId: photo},
        ),
      ),
    );

    expect(restored.workouts.active?.toJson(), active.toJson());
    expect(restored.workouts.history.single.toJson(), completed.toJson());
    expect(restored.photos[_deviceId], photo);
    expect(restored.devices.single.photoPath, isNull);
  });

  test(
    'training code includes histories and device metadata without photos',
    () {
      final completed = _workout('session-complete', completed: true);
      final restored = BackupCodec.decode(
        BackupCodec.encode(
          BackupPayload(
            kind: BackupKind.training,
            plans: const [_plan],
            devices: const [_device],
            workouts: WorkoutData(history: [completed]),
          ),
        ),
      );

      expect(restored.kind, BackupKind.training);
      expect(restored.workouts.history.single.toJson(), completed.toJson());
      expect(restored.devices.single.name, 'Eigene Beinpresse');
      expect(restored.devices.single.photoPath, isNull);
      expect(restored.photos, isEmpty);
    },
  );

  test('damaged codes and invalid portable data are rejected', () {
    final code = BackupCodec.encode(
      const BackupPayload(
        kind: BackupKind.plan,
        plans: [_plan],
        devices: [_device],
      ),
    );
    final changed =
        '${code.substring(0, code.length - 1)}${code.endsWith('0') ? '1' : '0'}';
    expect(() => BackupCodec.decode(changed), throwsFormatException);

    final orphan = _envelope({
      'kind': 'plan',
      'plans': [_plan.toJson()],
      'devices': [],
      'active': null,
      'history': [],
    });
    expect(() => BackupCodec.decode(orphan), throwsFormatException);

    final invalidPhoto = _envelope({
      'kind': 'withPhotos',
      'plans': [],
      'devices': [
        {'id': _deviceId, 'name': 'Eigene Beinpresse'},
      ],
      'active': null,
      'history': [],
      'photos': {_deviceId: 'AAEC'},
    });
    expect(() => BackupCodec.decode(invalidPhoto), throwsFormatException);
  });
}

const _deviceId = 'c0ffee00000000000000000000000000';

const _device = StudioDevice(
  id: _deviceId,
  name: 'Eigene Beinpresse',
  exerciseId: 'leg-press',
  notes: 'Sitzstufe 3',
  photoPath: '/private/device.png',
);

const _source = PlanExerciseSource(
  name: 'Eigene Beinpresse',
  exerciseId: 'leg-press',
  deviceId: _deviceId,
);

const _plan = TrainingPlan(
  id: 'legs-plan',
  name: 'Beine',
  days: [
    TrainingDay(
      id: 'legs-day',
      name: 'Tag A',
      exercises: [
        PlannedExercise(
          id: 'planned-press',
          source: _source,
          sets: 2,
          reps: 12,
          targetWeightKg: 53.75,
        ),
      ],
    ),
  ],
);

WorkoutSession _workout(String id, {required bool completed}) => WorkoutSession(
  id: id,
  name: 'Beine',
  planId: _plan.id,
  dayId: _plan.days.single.id,
  startedAt: DateTime.utc(2026, 12, 1, 15),
  completedAt: completed ? DateTime.utc(2026, 12, 1, 16) : null,
  exercises: [
    WorkoutExercise(
      id: 'recorded-press',
      source: _source,
      sets: [
        WorkoutSet(
          id: 'set-1',
          reps: 10,
          weightKg: 53.75,
          completed: completed,
        ),
      ],
    ),
  ],
);

String _envelope(Map<String, Object?> value) {
  final compressed = gzip.encode(utf8.encode(jsonEncode(value)));
  return 'FIT1.${base64UrlEncode(compressed).replaceAll('=', '')}.${sha256.convert(compressed)}';
}
