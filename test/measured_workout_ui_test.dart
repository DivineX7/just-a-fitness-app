import 'package:fitness_app/active_workout_page.dart';
import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('saves a plank in seconds', (tester) async {
    final store = _MeasuredStore(
      const PlanExerciseSource(
        name: 'Plank',
        exerciseId: 'plank',
        tracking: ExerciseTracking.time,
      ),
    );
    await _open(tester, store);
    expect(find.text('Wiederholungen'), findsNothing);
    expect(find.text('Strecke (km)'), findsNothing);
    final duration = find.widgetWithText(TextFormField, 'Dauer (s)');
    await tester.ensureVisible(duration);
    await tester.enterText(duration, '35');
    await _save(tester);
    expect(store.set.durationSeconds, 35);
    expect(store.set.reps, isNull);
    expect(find.text('Satz 1 · 35 s'), findsOneWidget);
  });

  testWidgets('saves treadmill seconds and decimal kilometres at 320 dp', (
    tester,
  ) async {
    final store = _MeasuredStore(
      const PlanExerciseSource(
        name: 'Laufband',
        exerciseId: 'treadmill',
        tracking: ExerciseTracking.distanceTime,
      ),
    );
    await _open(tester, store);
    final duration = find.widgetWithText(TextFormField, 'Dauer (s)');
    final distance = find.widgetWithText(TextFormField, 'Strecke (km)');
    await tester.ensureVisible(duration);
    await tester.enterText(duration, '240');
    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0,65');
    await _save(tester);
    expect(store.set.durationSeconds, 240);
    expect(store.set.distanceKm, 0.65);
    expect(find.text('Satz 1 · 240 s · 0,65 km'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('copies valid unsaved treadmill values into a new row', (
    tester,
  ) async {
    final store = _MeasuredStore(
      const PlanExerciseSource(
        name: 'Laufband',
        exerciseId: 'treadmill',
        tracking: ExerciseTracking.distanceTime,
      ),
    );
    await _open(tester, store);
    final duration = find.widgetWithText(TextFormField, 'Dauer (s)');
    final distance = find.widgetWithText(TextFormField, 'Strecke (km)');
    final copy = find.byTooltip('Satz 1 kopieren');

    await tester.ensureVisible(duration);
    await tester.enterText(duration, '240');
    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0');
    await tester.ensureVisible(copy);
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(store.copiedSet, isNull);
    expect(find.text('Mehr als 0 km'), findsOneWidget);

    await tester.ensureVisible(distance);
    await tester.enterText(distance, '0,65');
    await tester.ensureVisible(copy);
    await tester.pumpAndSettle();
    await tester.tap(copy);
    await tester.pumpAndSettle();
    expect(store.copiedSet?.durationSeconds, 240);
    expect(store.copiedSet?.distanceKm, 0.65);
    expect(store.copiedSet?.completed, isFalse);
    expect(store.set.completed, isFalse);
    expect(find.text('Satz 2'), findsOneWidget);
    expect(
      tester.widget<TextFormField>(distance.last).controller!.text,
      '0,65',
    );
    expect(tester.takeException(), isNull);
  });
}

Future<void> _open(WidgetTester tester, _MeasuredStore store) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      home: ActiveWorkoutPage(
        store: store,
        initialSession: store.session,
        selectExercise: (_) async => null,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester) async {
  final save = find.text('Satz speichern');
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
}

class _MeasuredStore extends WorkoutStore {
  _MeasuredStore(this.source);

  final PlanExerciseSource source;
  WorkoutSet set = const WorkoutSet(id: 'set-1');
  WorkoutSet? copiedSet;

  WorkoutSession get session => WorkoutSession(
    id: 'test-workout',
    name: 'Testtraining',
    startedAt: DateTime.utc(2026, 12, 5),
    exercises: [
      WorkoutExercise(
        id: 'exercise-1',
        source: source,
        sets: [set, ?copiedSet],
      ),
    ],
  );

  @override
  Future<WorkoutSession> copyCurrentSet(
    String sessionId,
    String exerciseId,
    String sourceSetId, {
    int? reps,
    double? weightKg,
    int? durationSeconds,
    double? distanceKm,
    bool useDraftValues = false,
  }) async {
    expect(sessionId, session.id);
    expect(exerciseId, 'exercise-1');
    expect(sourceSetId, set.id);
    expect(useDraftValues, isTrue);
    copiedSet = WorkoutSet(
      id: 'set-copy',
      durationSeconds: durationSeconds,
      distanceKm: distanceKm,
    );
    return session;
  }

  @override
  Future<WorkoutSession> saveMeasuredSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int durationSeconds,
    double? distanceKm,
    double? weightKg,
  }) async {
    expect(sessionId, session.id);
    expect(exerciseId, 'exercise-1');
    expect(setId, set.id);
    set = WorkoutSet(
      id: setId,
      durationSeconds: durationSeconds,
      distanceKm: distanceKm,
      weightKg: weightKg,
      completed: true,
    );
    return session;
  }
}
