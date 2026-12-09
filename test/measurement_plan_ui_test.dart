import 'dart:async';

import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/training_plan_editor.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('adds numbered training days without asking for a name', (
    tester,
  ) async {
    final store = _MemoryPlanStore();
    await tester.pumpWidget(
      MaterialApp(
        home: TrainingPlanEditor(
          store: store,
          selectExercise: (_) async => null,
          initialPlan: const TrainingPlan(
            id: 'existing-plan',
            name: 'Kraftplan',
            days: [TrainingDay(id: 'day-one', name: 'Oberkörper')],
          ),
        ),
      ),
    );

    expect(find.widgetWithText(TextFormField, 'Plan name'), findsOneWidget);
    expect(find.text('Session 1'), findsOneWidget);
    expect(find.text('Oberkörper'), findsNothing);
    expect(find.byTooltip('Rename session'), findsNothing);

    await tester.tap(find.text('Add session'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Session 2'), findsOneWidget);

    expect(find.text('Save plan'), findsNothing);
    final plan = store.saved!;
    expect(plan.name, 'Kraftplan');
    expect(plan.days, hasLength(2));
    expect(plan.days.first.id, 'day-one');
    expect(plan.days.first.name, 'Oberkörper');
    expect(plan.days.last.id, isNot('day-one'));
    expect(plan.days.last.name, 'Session 2');
  });

  testWidgets('waits for the latest autosave before returning to the list', (
    tester,
  ) async {
    final store = _PausedPlanStore();
    TrainingPlan? returned;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () async {
                returned = await TrainingPlanEditor.open(
                  context,
                  store: store,
                  selectExercise: (_) async => null,
                );
              },
              child: const Text('New plan'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('New plan'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Plan name');
    await tester.enterText(name, 'Kraft');
    await tester.pump();
    expect(store.requested.single.name, 'Kraft');

    await tester.enterText(name, 'Kraftplan');
    await tester.tap(find.text('Add session'));
    await tester.pump();
    await tester.pageBack();
    await tester.pump();
    expect(find.text('New workout plan'), findsOneWidget);
    expect(store.saved, isNull);

    store.firstWrite.complete();
    await tester.pumpAndSettle();
    expect(find.text('New plan'), findsOneWidget);
    expect(store.saved?.name, 'Kraftplan');
    expect(store.saved?.days, hasLength(1));
    expect(returned?.id, store.saved?.id);
    expect(returned?.name, store.saved?.name);
  });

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
                child: const Text('Open plan'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open plan'));
    await tester.pumpAndSettle();
    final add = find.text('Add exercise or equipment');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Laufband'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Set 1'), findsOneWidget);
    expect(find.text('Reps'), findsNothing);
    expect(find.text('Target weight (kg, optional)'), findsNothing);
    final time = find.widgetWithText(TextFormField, 'Target time (s)');
    final distance = find.widgetWithText(TextFormField, 'Target distance (km)');
    await tester.ensureVisible(time);
    await tester.enterText(time, '240');
    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0');
    final done = find.text('Done');
    await tester.ensureVisible(done);
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(find.text('Enter a distance greater than zero.'), findsOneWidget);
    expect(store.saved?.days.single.exercises ?? [], isEmpty);

    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0,8');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Laufband'), findsOneWidget);
    final exercise = store.saved!.days.single.exercises.single;
    expect(exercise.sets, 1);
    expect(exercise.reps, isNull);
    final target = exercise.setTargets!.single;
    expect(target.durationSeconds, 240);
    expect(target.distanceKm, 0.8);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.textContaining('0.8 km'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('copies an edited set into an independent new row', (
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
    expect(find.widgetWithText(AppBar, 'Bankdrücken'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);

    const reps = 'Reps';
    const weight = 'Target weight (kg, optional)';
    Finder field(int number, String label) => find.descendant(
      of: find.widgetWithText(Card, 'Set $number'),
      matching: find.widgetWithText(TextFormField, label),
    );
    String? value(int number, String label) =>
        tester.widget<TextFormField>(field(number, label)).controller?.text;

    expect(value(1, reps), '8');
    expect(value(2, reps), '8');
    expect(value(2, weight), '10');
    await tester.ensureVisible(field(1, reps));
    await tester.enterText(field(1, reps), '10');
    await tester.ensureVisible(field(1, weight));
    await tester.enterText(field(1, weight), '6,25');
    final copy = find.byTooltip('Copy set 1');
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(find.text('Set 3').hitTestable(), findsOneWidget);
    expect(value(3, reps), '10');
    expect(value(3, weight), '6,25');

    await tester.ensureVisible(field(3, reps));
    await tester.enterText(field(3, reps), '12');
    await tester.ensureVisible(field(3, weight));
    await tester.enterText(field(3, weight), '7');
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Bankdrücken'), findsOneWidget);
    final exercise = store.saved!.days.single.exercises.single;
    expect(exercise.id, 'press');
    expect(exercise.sets, 3);
    expect(exercise.setTargets!.map((target) => target.reps), [10, 8, 12]);
    expect(exercise.setTargets!.map((target) => target.weightKg), [
      6.25,
      10.0,
      7.0,
    ]);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Set 3 · 12 reps · 7 kg'), findsOneWidget);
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

class _PausedPlanStore extends _MemoryPlanStore {
  final firstWrite = Completer<void>();
  final requested = <TrainingPlan>[];

  @override
  Future<void> save(TrainingPlan plan) async {
    requested.add(plan);
    if (requested.length == 1) await firstWrite.future;
    await super.save(plan);
  }
}
