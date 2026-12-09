import 'dart:io';

import 'package:fitness_app/app_language.dart';
import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/exercise_catalog.dart';
import 'package:fitness_app/main.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(ExerciseCatalog.load);

  test('uses German initially and saves both languages locally', () async {
    final directory = await Directory.systemTemp.createTemp(
      'workout-language-',
    );
    addTearDown(() => directory.delete(recursive: true));

    AppLanguageStore openStore() =>
        AppLanguageStore(directoryProvider: () async => directory);

    expect(await openStore().load(), AppLanguage.german);
    await openStore().save(AppLanguage.english);
    expect(await openStore().load(), AppLanguage.english);
    await openStore().save(AppLanguage.german);
    expect(await openStore().load(), AppLanguage.german);
  });

  testWidgets('switches the current view and restores the chosen language', (
    tester,
  ) async {
    final languageStore = _MemoryLanguageStore();
    final plans = _Plans();
    final workouts = _Workouts();
    final devices = _Devices();

    await tester.pumpWidget(
      FitnessApp(
        store: devices,
        planStore: plans,
        workoutStore: workouts,
        languageStore: languageStore,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Training'), findsOneWidget);
    expect(find.text('Langhantel-Bankdrücken'), findsOneWidget);
    expect(find.text('🇬🇧 EN'), findsOneWidget);
    await tester.tap(find.text('🇬🇧 EN'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Workout'), findsOneWidget);
    expect(find.text('Barbell Bench Press'), findsOneWidget);
    expect(find.text('🇩🇪 DE'), findsOneWidget);
    expect(await languageStore.load(), AppLanguage.english);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      FitnessApp(
        store: devices,
        planStore: plans,
        workoutStore: workouts,
        initialLanguage: await languageStore.load(),
        languageStore: languageStore,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Workout'), findsOneWidget);

    await tester.tap(find.widgetWithText(NavigationDestination, 'Plans'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Workout plans'), findsOneWidget);
    await tester.tap(find.text('🇩🇪 DE'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(AppBar, 'Trainingspläne'), findsOneWidget);
    expect(
      tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      1,
    );
    expect(find.text('Mein Kraftplan'), findsOneWidget);
    expect(find.text('🇬🇧 EN'), findsOneWidget);
    expect(await languageStore.load(), AppLanguage.german);
    await tester.tap(find.text('Mein Kraftplan'));
    await tester.pumpAndSettle();
    expect(find.text('1 Satz · 8 Wdh. · 6,25 kg'), findsOneWidget);
  });
}

class _MemoryLanguageStore extends AppLanguageStore {
  AppLanguage language = AppLanguage.german;

  @override
  Future<AppLanguage> load() async => language;

  @override
  Future<void> save(AppLanguage language) async {
    this.language = language;
  }
}

class _Plans extends TrainingPlanStore {
  @override
  Future<List<TrainingPlan>> load() async => const [
    TrainingPlan(
      id: 'my-plan',
      name: 'Mein Kraftplan',
      days: [
        TrainingDay(
          id: 'day-one',
          name: 'Session 1',
          exercises: [
            PlannedExercise(
              id: 'press',
              source: PlanExerciseSource(
                name: 'Barbell Bench Press',
                exerciseId: 'barbell-bench-press',
              ),
              sets: 1,
              reps: 8,
              targetWeightKg: 6.25,
            ),
          ],
        ),
        TrainingDay(id: 'day-two', name: 'Session 2'),
      ],
    ),
  ];
}

class _Workouts extends WorkoutStore {
  @override
  Future<WorkoutData> load() async => const WorkoutData();
}

class _Devices extends DeviceStore {
  @override
  Future<List<StudioDevice>> load() async => const [];

  @override
  Future<List<CustomExercise>> loadCustomExercises() async => const [];
}
