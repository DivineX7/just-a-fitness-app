import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/training_plan_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('sets and saves time and distance targets on a narrow screen', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = _MemoryPlanStore();
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => FilledButton(
                onPressed: () => TrainingPlanEditor.open(
                  context,
                  store: store,
                  initialPlan: const TrainingPlan(
                    id: 'cardio-plan',
                    name: 'Kurzer Plan',
                    days: [TrainingDay(id: 'day-one', name: 'Tag 1')],
                  ),
                  selectExercise: (_) async => const PlanExerciseSource(
                    name: 'Laufband',
                    exerciseId: 'treadmill',
                    tracking: ExerciseTracking.distanceTime,
                  ),
                ),
                child: const Text('Plan öffnen'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Plan öffnen'));
    await tester.pumpAndSettle();
    final add = find.text('Übung oder Gerät hinzufügen');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.text('Wiederholungen'), findsNothing);
    expect(find.text('Zielgewicht (kg, optional)'), findsNothing);
    final time = find.widgetWithText(TextFormField, 'Zielzeit (s)');
    final distance = find.widgetWithText(TextFormField, 'Zielstrecke (km)');
    await tester.ensureVisible(time);
    await tester.enterText(time, '240');
    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0');
    final submit = find.text('Übung hinzufügen');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.text('Gib eine Strecke größer als 0 ein.'), findsOneWidget);

    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0,8');
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(find.textContaining('0,8 km'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Plan speichern'));
    await tester.pumpAndSettle();
    final exercise = store.saved?.days.single.exercises.single;
    expect(exercise?.sets, 3);
    expect(exercise?.reps, isNull);
    expect(exercise?.targetDurationSeconds, 240);
    expect(exercise?.targetDistanceKm, 0.8);
  });

  testWidgets('keeps individual set targets when increasing the set count', (
    tester,
  ) async {
    final store = _MemoryPlanStore();
    await tester.pumpWidget(
      MaterialApp(
        home: TrainingPlanEditor(
          store: store,
          selectExercise: (_) async => null,
          initialPlan: const TrainingPlan(
            id: 'strength-plan',
            name: 'Kraftplan',
            days: [
              TrainingDay(
                id: 'day-one',
                name: 'Oberkörper',
                exercises: [
                  PlannedExercise(
                    id: 'press',
                    source: PlanExerciseSource(
                      name: 'Bankdrücken',
                      exerciseId: 'bench-press',
                    ),
                    sets: 2,
                    reps: 8,
                    targetWeightKg: 10,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    await tester.tap(find.text('Bankdrücken'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zielwerte je Satz'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Satz 1'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Wiederholungen'),
      '10',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Zielgewicht (kg, optional)'),
      '6,25',
    );
    await tester.tap(find.text('Satz übernehmen'));
    await tester.pumpAndSettle();
    expect(find.text('10 Wdh. · 6,25 kg'), findsOneWidget);
    await tester.tap(find.text('Satzvorgaben übernehmen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zielwerte übernehmen'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Satz 1 · 10 Wdh. · 6,25 kg'), findsOneWidget);

    await tester.tap(find.text('Bankdrücken'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Sätze'), '3');
    await tester.tap(find.text('Zielwerte je Satz'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ListTile, 'Satz 3'), findsOneWidget);
    expect(
      find.descendant(
        of: find.widgetWithText(ListTile, 'Satz 3'),
        matching: find.text('8 Wdh. · 10 kg'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Satzvorgaben übernehmen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Zielwerte übernehmen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Plan speichern'));
    await tester.pumpAndSettle();

    final exercise = store.saved?.days.single.exercises.single;
    expect(exercise?.sets, 3);
    expect(exercise?.setTargets?.map((target) => target.reps), [10, 8, 8]);
    expect(exercise?.setTargets?.map((target) => target.weightKg), [
      6.25,
      10.0,
      10.0,
    ]);
    expect(tester.takeException(), isNull);
  });
}

class _MemoryPlanStore extends TrainingPlanStore {
  TrainingPlan? saved;

  @override
  Future<void> save(TrainingPlan plan) async {
    saved = plan;
  }
}
