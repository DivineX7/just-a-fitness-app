import 'dart:io';

import 'package:fitness_app/training_plan_data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('retains offline plans and targets across store instances', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fitness-plan-store-',
    );
    addTearDown(() => directory.delete(recursive: true));
    Future<Directory> location() async => directory;

    final firstStore = TrainingPlanStore(directoryProvider: location);
    final secondStore = TrainingPlanStore(directoryProvider: location);
    expect(await firstStore.load(), isEmpty);

    await Future.wait([
      firstStore.save(_strengthPlan),
      secondStore.save(
        const TrainingPlan(id: 'second-plan', name: 'Kurzer Plan'),
      ),
    ]);

    final restored = await TrainingPlanStore(directoryProvider: location)
        .load();
    expect(restored.map((plan) => plan.id), ['strength-plan', 'second-plan']);
    expect(restored.first.name, 'Studioplan');
    expect(restored.first.days.map((day) => day.name), ['Beine', 'Oberkörper']);

    final legPress = restored.first.days.first.exercises.single;
    expect(legPress.source.exerciseId, 'leg-press');
    expect(legPress.source.deviceId, isNull);
    expect(legPress.sets, 3);
    expect(legPress.reps, 10);
    expect(legPress.targetWeightKg, 62.5);

    final topDay = restored.first.days.last;
    final latPulldown = topDay.exercises.first;
    expect(latPulldown.source.exerciseId, 'lat-pulldown');
    expect(latPulldown.source.deviceId, 'studio-a-latzug');
    expect(latPulldown.source.name, 'Latzug – Studio A');
    expect(latPulldown.targetWeightKg, isNull);
    expect(topDay.exercises.last.source.exerciseId, isNull);
    expect(topDay.exercises.last.source.deviceId, 'sondermaschine');
    expect(topDay.exercises.last.targetWeightKg, 0);

    await secondStore.save(
      TrainingPlan(
        id: restored.first.id,
        name: 'Studioplan neu',
        days: [
          TrainingDay(
            id: topDay.id,
            name: 'Rücken',
            exercises: [
              PlannedExercise(
                id: latPulldown.id,
                source: latPulldown.source,
                sets: 4,
                reps: 8,
                targetWeightKg: 55,
              ),
            ],
          ),
        ],
      ),
    );

    final updated = await TrainingPlanStore(directoryProvider: location).load();
    expect(updated.map((plan) => plan.name), ['Studioplan neu', 'Kurzer Plan']);
    final day = updated.first.days.single;
    expect(day.id, topDay.id);
    expect(day.name, 'Rücken');
    expect(day.exercises.single.id, latPulldown.id);
    expect(day.exercises.single.sets, 4);
    expect(day.exercises.single.reps, 8);
    expect(day.exercises.single.targetWeightKg, 55);
  });

  test('rejects invalid targets and preserves a saved plan', () async {
    final directory = await Directory.systemTemp.createTemp(
      'fitness-plan-store-',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = TrainingPlanStore(directoryProvider: () async => directory);
    await store.save(_strengthPlan);

    final invalid = TrainingPlan(
      id: _strengthPlan.id,
      name: 'Ungültige Änderung',
      days: const [
        TrainingDay(
          id: 'legs',
          name: 'Beine',
          exercises: [
            PlannedExercise(
              id: 'legs-leg-press',
              source: PlanExerciseSource(
                name: 'Beinpresse',
                exerciseId: 'leg-press',
              ),
              sets: 3,
              reps: 10,
              targetWeightKg: double.nan,
            ),
          ],
        ),
      ],
    );

    await expectLater(store.save(invalid), throwsFormatException);
    expect((await store.load()).single.name, 'Studioplan');
  });
}

const _strengthPlan = TrainingPlan(
  id: 'strength-plan',
  name: '  Studioplan  ',
  days: [
    TrainingDay(
      id: 'legs',
      name: 'Beine',
      exercises: [
        PlannedExercise(
          id: 'legs-leg-press',
          source: PlanExerciseSource(
            name: 'Beinpresse',
            exerciseId: 'leg-press',
          ),
          sets: 3,
          reps: 10,
          targetWeightKg: 62.5,
        ),
      ],
    ),
    TrainingDay(
      id: 'upper',
      name: 'Oberkörper',
      exercises: [
        PlannedExercise(
          id: 'upper-lat-pulldown',
          source: PlanExerciseSource(
            name: 'Latzug – Studio A',
            exerciseId: 'lat-pulldown',
            deviceId: 'studio-a-latzug',
          ),
          sets: 3,
          reps: 12,
        ),
        PlannedExercise(
          id: 'upper-custom',
          source: PlanExerciseSource(
            name: 'Sondermaschine',
            deviceId: 'sondermaschine',
          ),
          sets: 2,
          reps: 15,
          targetWeightKg: 0,
        ),
      ],
    ),
  ],
);
