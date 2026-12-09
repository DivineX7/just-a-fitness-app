import 'package:fitness_app/active_workout_page.dart';
import 'package:fitness_app/training_page.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'shows completed sessions under the plans and opens searchable history',
    (tester) async {
      final workouts = _MemoryWorkouts([
        for (var day = 14; day >= 6; day--)
          _completedWorkout(
            day: day,
            exercise: 'Übung $day',
            training: 'Training $day',
          ),
        _completedWorkout(
          day: 5,
          exercise: 'Latzug am Fenster',
          training: 'Rückentag B',
          additionalExercise: 'Rudern',
        ),
      ]);
      await _openTraining(tester, workouts);

      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.byTooltip('Open full history'),
        ),
        findsNothing,
      );
      final plannedDay = find.widgetWithText(ListTile, 'Kraftplan');
      expect(plannedDay, findsOneWidget);
      expect(find.text('Oberkörper A'), findsNothing);
      final recent = find.text('Training 14');
      expect(recent, findsOneWidget);
      expect(
        tester.getTopLeft(recent).dy,
        greaterThan(tester.getBottomLeft(plannedDay).dy),
      );
      expect(find.textContaining('Dec 14, 2026 · 13:39'), findsOneWidget);
      expect(find.text('Training 13'), findsOneWidget);
      expect(find.text('Rückentag B'), findsNothing);

      tester.view.physicalSize = const Size(400, 380);
      await tester.pumpAndSettle();
      expect(recent, findsOneWidget);
      expect(find.text('Training 13'), findsNothing);
      tester.view.physicalSize = const Size(400, 660);
      await tester.pumpAndSettle();

      final openHistory = find.byTooltip('Open full history');
      await tester.ensureVisible(openHistory);
      await tester.tap(openHistory);
      await tester.pumpAndSettle();
      expect(find.text('Workout history'), findsOneWidget);
      final search = find.widgetWithText(TextField, 'Search history');
      expect(search, findsOneWidget);

      final oldest = find.widgetWithText(ListTile, 'Rückentag B');
      final listScroll = find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(oldest, 250, scrollable: listScroll);
      expect(oldest, findsOneWidget);
      await tester.enterText(search, 'Rückentag B');
      await tester.pumpAndSettle();
      expect(oldest, findsOneWidget);
      expect(find.text('Training 14'), findsNothing);

      await tester.enterText(search, 'Kein passendes Training');
      await tester.pumpAndSettle();
      expect(oldest, findsNothing);

      await tester.enterText(search, 'Latzug');
      await tester.pumpAndSettle();
      expect(oldest, findsOneWidget);
      expect(find.textContaining('2 exercises · 2 sets'), findsOneWidget);
      await tester.tap(oldest);
      await tester.pumpAndSettle();
      expect(find.text('Latzug am Fenster'), findsOneWidget);
      expect(find.text('Rudern'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('starts a numbered plan unit with its plan and day IDs', (
    tester,
  ) async {
    final workouts = _MemoryWorkouts([]);
    await _openTraining(
      tester,
      workouts,
      plans: const [
        TrainingPlan(
          id: 'split-plan',
          name: 'Kraftplan',
          days: [
            TrainingDay(id: 'empty-day', name: 'Leer'),
            _plannedDay,
          ],
        ),
      ],
    );

    final unit = find.widgetWithText(ListTile, 'Session 2');
    expect(unit, findsOneWidget);
    expect(find.text('Session 1'), findsNothing);
    expect(find.text('Oberkörper A'), findsNothing);
    await tester.tap(unit);
    await tester.pumpAndSettle();

    expect(find.byType(ActiveWorkoutPage), findsOneWidget);
    expect(find.text('Kraftplan · Session 2'), findsOneWidget);
    expect(workouts.active?.planId, 'split-plan');
    expect(workouts.active?.dayId, _plannedDay.id);
  });

  testWidgets(
    'shows corrected set values when reopening a session from the preview',
    (tester) async {
      final workouts = _MemoryWorkouts([
        _completedWorkout(
          day: 14,
          exercise: 'Beinpresse links',
          training: 'Beintag 14',
        ),
      ]);
      await _openTraining(tester, workouts);

      expect(find.byTooltip('Open full history'), findsNothing);
      final recent = find.text('Beintag 14');
      await tester.ensureVisible(recent);
      await tester.tap(recent);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextFormField, 'Reps'), '11');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.textContaining('11 reps'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.tap(recent);
      await tester.pumpAndSettle();

      expect(find.textContaining('11 reps'), findsOneWidget);
      expect(find.textContaining('13 reps'), findsNothing);
    },
  );

  testWidgets('resumes an archived session from the full training history', (
    tester,
  ) async {
    final workouts = _MemoryWorkouts([
      for (var day = 14; day >= 11; day--)
        _completedWorkout(
          day: day,
          exercise: 'Übung $day',
          training: 'Training $day',
        ),
    ]);
    await _openTraining(tester, workouts);

    final openHistory = find.byTooltip('Open full history');
    await tester.ensureVisible(openHistory);
    await tester.tap(openHistory);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Training 14'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Workout options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resume workout'));
    await tester.pumpAndSettle();

    expect(find.byType(ActiveWorkoutPage), findsOneWidget);
    expect(find.text('Training 14'), findsOneWidget);
    expect(find.text('Übung 14'), findsOneWidget);
    expect(workouts.active?.id, 'workout-14');
    expect(workouts.active?.exercises.single.sets.single.completed, isTrue);
    expect(
      workouts.history.map((session) => session.id),
      isNot(contains('workout-14')),
    );

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Workout in progress'), findsOneWidget);
    expect(find.text('Workout history'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openTraining(
  WidgetTester tester,
  WorkoutStore workouts, {
  List<TrainingPlan> plans = const [
    TrainingPlan(id: 'plan', name: 'Kraftplan', days: [_plannedDay]),
  ],
}) async {
  tester.view.physicalSize = const Size(400, 660);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: TrainingPage(
        planStore: _MemoryPlans(plans),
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
  required String training,
  String? additionalExercise,
}) => WorkoutSession(
  id: 'workout-$day',
  name: training,
  startedAt: DateTime(2026, 12, day, 12, 16),
  completedAt: DateTime(2026, 12, day, 13, 39),
  exercises: [
    _recordedExercise('$day', exercise),
    if (additionalExercise != null)
      _recordedExercise('$day-additional', additionalExercise),
  ],
);

WorkoutExercise _recordedExercise(String key, String name) => WorkoutExercise(
  id: 'entry-$key',
  source: PlanExerciseSource(
    name: name,
    deviceId: 'device-$key',
    exerciseId: 'exercise-$key',
  ),
  sets: [WorkoutSet(id: 'set-$key', reps: 13, weightKg: 65, completed: true)],
);

const _plannedDay = TrainingDay(
  id: 'day',
  name: 'Oberkörper A',
  exercises: [
    PlannedExercise(
      id: 'plan-entry',
      source: PlanExerciseSource(name: 'Bankdrücken', exerciseId: 'bench'),
      sets: 3,
      reps: 10,
    ),
  ],
);

class _MemoryPlans extends TrainingPlanStore {
  _MemoryPlans(this.plans);

  final List<TrainingPlan> plans;

  @override
  Future<List<TrainingPlan>> load() async => plans;
}

class _MemoryWorkouts extends WorkoutStore {
  _MemoryWorkouts(this.history);

  final List<WorkoutSession> history;
  WorkoutSession? active;

  @override
  Future<WorkoutData> load() async =>
      WorkoutData(active: active, history: List.unmodifiable(history));

  @override
  Future<WorkoutSession> start({
    TrainingDay? day,
    String? planId,
    String? sessionName,
  }) async {
    final session = WorkoutSession(
      id: 'planned-workout',
      name: sessionName ?? day?.name ?? 'Free workout',
      planId: planId,
      dayId: day?.id,
      startedAt: DateTime(2026, 12, 14),
    );
    active = session;
    return session;
  }

  @override
  Future<WorkoutSession> reopenWorkout(String sessionId) async {
    final session = history.removeAt(
      history.indexWhere((workout) => workout.id == sessionId),
    );
    final resumed = WorkoutSession(
      id: session.id,
      name: session.name,
      startedAt: session.startedAt,
      exercises: session.exercises,
    );
    active = resumed;
    return resumed;
  }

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
