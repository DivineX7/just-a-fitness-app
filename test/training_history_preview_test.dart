import 'package:fitness_app/training_page.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shows recent history under the plans and opens the searchable list',
    (tester) async {
      final workouts = _MemoryWorkouts([
        for (var day = 14; day >= 6; day--)
          _completedWorkout(day: day, exercise: 'Übung $day'),
        _completedWorkout(
          day: 5,
          exercise: 'Latzug am Fenster',
          training: 'Rückentag B',
        ),
      ]);
      await _openTraining(tester, workouts);

      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.actions ?? const <Widget>[], isEmpty);
      final plannedDay = find.text('Oberkörper A');
      final recent = find.text('Übung 14');
      expect(recent, findsOneWidget);
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getBottomLeft(plannedDay).dy),
      );
      expect(find.textContaining('13 Wdh. · 65 kg'), findsWidgets);
      expect(find.text('Übung 13'), findsOneWidget);
      expect(find.text('Latzug am Fenster'), findsNothing);

      tester.view.physicalSize = const Size(400, 380);
      await tester.pumpAndSettle();
      expect(recent, findsOneWidget);
      expect(find.text('Übung 13'), findsNothing);
      tester.view.physicalSize = const Size(400, 660);
      await tester.pumpAndSettle();

      final openHistory = find.byTooltip('Gesamten Verlauf öffnen');
      await tester.ensureVisible(openHistory);
      await tester.tap(openHistory);
      await tester.pumpAndSettle();
      expect(find.text('Trainingsverlauf'), findsOneWidget);
      final search = find.widgetWithText(TextField, 'Verlauf durchsuchen');
      expect(search, findsOneWidget);

      final oldest = find.text('Latzug am Fenster');
      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(oldest, 250, scrollable: listScroll);
      expect(oldest, findsOneWidget);
      await tester.enterText(search, 'Rückentag B');
      await tester.pumpAndSettle();
      expect(oldest, findsOneWidget);
      expect(find.text('Übung 14'), findsNothing);

      await tester.enterText(search, 'Latzug');
      await tester.pumpAndSettle();
      await tester.tap(oldest);
      await tester.pumpAndSettle();
      expect(find.text('Rückentag B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'refreshes the latest value after correcting a set from the preview',
    (tester) async {
      final workouts = _MemoryWorkouts([
        _completedWorkout(day: 14, exercise: 'Beinpresse links'),
      ]);
      await _openTraining(tester, workouts);

      expect(find.byTooltip('Gesamten Verlauf öffnen'), findsNothing);
      final recent = find.text('Beinpresse links');
      await tester.ensureVisible(recent);
      await tester.tap(recent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Korrigieren'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Wiederholungen'),
        '11',
      );
      await tester.tap(find.text('Änderung speichern'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      expect(find.textContaining('11 Wdh. · 65 kg'), findsOneWidget);
      expect(find.textContaining('13 Wdh. · 65 kg'), findsNothing);
    },
  );
}

Future<void> _openTraining(WidgetTester tester, WorkoutStore workouts) async {
  tester.view.physicalSize = const Size(400, 660);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: TrainingPage(
        planStore: _MemoryPlans(),
        workoutStore: workouts,
        selectExercise: (_) async => null,
        openPlans: () {},
        visible: true,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

WorkoutSession _completedWorkout({
  required int day,
  required String exercise,
  String training = 'Freies Training',
}) => WorkoutSession(
  id: 'workout-$day',
  name: training,
  startedAt: DateTime.utc(2026, 12, day, 12),
  completedAt: DateTime.utc(2026, 12, day, 13),
  exercises: [
    WorkoutExercise(
      id: 'entry-$day',
      source: PlanExerciseSource(
        name: exercise,
        deviceId: 'device-$day',
        exerciseId: 'exercise-$day',
      ),
      sets: [
        WorkoutSet(id: 'set-$day', reps: 13, weightKg: 65, completed: true),
      ],
    ),
  ],
);

class _MemoryPlans extends TrainingPlanStore {
  @override
  Future<List<TrainingPlan>> load() async => const [
    TrainingPlan(
      id: 'plan',
      name: 'Kraftplan',
      days: [
        TrainingDay(
          id: 'day',
          name: 'Oberkörper A',
          exercises: [
            PlannedExercise(
              id: 'plan-entry',
              source: PlanExerciseSource(
                name: 'Bankdrücken',
                exerciseId: 'bench',
              ),
              sets: 3,
              reps: 10,
            ),
          ],
        ),
      ],
    ),
  ];
}

class _MemoryWorkouts extends WorkoutStore {
  _MemoryWorkouts(this.history);

  final List<WorkoutSession> history;

  @override
  Future<WorkoutData> load() async => WorkoutData(history: history);

  @override
  Future<WorkoutSession> saveSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int reps,
    double? weightKg,
  }) async {
    final index = history.indexWhere((workout) => workout.id == sessionId);
    final workout = history[index];
    final entry = workout.exercises.single;
    expect(exerciseId, entry.id);
    expect(setId, entry.sets.single.id);
    final updated = WorkoutSession(
      id: workout.id,
      name: workout.name,
      startedAt: workout.startedAt,
      completedAt: workout.completedAt,
      exercises: [
        WorkoutExercise(
          id: entry.id,
          source: entry.source,
          sets: [
            WorkoutSet(
              id: setId,
              reps: reps,
              weightKg: weightKg,
              completed: true,
            ),
          ],
        ),
      ],
    );
    history[index] = updated;
    return updated;
  }
}
