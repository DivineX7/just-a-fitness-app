import 'package:fitness_app/active_workout_page.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('confirms saved set removal and keeps an exercise with no sets', (
    tester,
  ) async {
    final store = _RemovalStore([
      const WorkoutExercise(
        id: 'window-press',
        source: _windowPress,
        sets: [
          WorkoutSet(id: 'saved', reps: 8, weightKg: 45, completed: true),
          WorkoutSet(id: 'draft', reps: 10, weightKg: 50),
        ],
      ),
    ]);
    await _openWorkout(tester, store);
    final removeFirst = find.byTooltip('Satz 1 löschen');

    await _tap(tester, removeFirst);
    expect(find.text('Satz löschen?'), findsOneWidget);
    await _tap(tester, find.text('Abbrechen'));
    expect(store.exercises.single.sets.map((set) => set.id), [
      'saved',
      'draft',
    ]);

    await _tap(tester, removeFirst);
    await _tap(tester, find.text('Satz löschen'));
    expect(store.exercises.single.sets.single.id, 'draft');
    expect(find.text('Satz 2'), findsNothing);
    expect(find.text('Satz 1'), findsOneWidget);
    final finish = find.widgetWithText(OutlinedButton, 'Training abschließen');
    expect(tester.widget<OutlinedButton>(finish).onPressed, isNull);

    await _tap(tester, removeFirst);
    expect(find.text('Satz löschen?'), findsNothing);
    expect(store.exercises.single.sets, isEmpty);
    expect(find.text(_windowPress.name), findsOneWidget);
    expect(find.text('Satz 1'), findsNothing);

    await _tap(tester, find.text('Satz hinzufügen'));
    expect(store.exercises.single.sets.single.id, 'new-set');
    expect(find.text('Satz 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('removes only the selected exercise from the live workout', (
    tester,
  ) async {
    final store = _RemovalStore([
      const WorkoutExercise(
        id: 'window-press',
        source: _windowPress,
        sets: [WorkoutSet(id: 'window-set', reps: 8, completed: true)],
      ),
      const WorkoutExercise(
        id: 'right-press',
        source: _rightPress,
        sets: [WorkoutSet(id: 'right-set', reps: 6, completed: true)],
      ),
    ]);
    await _openWorkout(tester, store);
    final options = find.descendant(
      of: find.byKey(const ValueKey('window-press')),
      matching: find.byTooltip('Übungsoptionen'),
    );
    final removeExercise = find.text('Übung aus Training entfernen');

    await _tap(tester, options);
    await _tap(tester, removeExercise);
    expect(find.text('Übung entfernen?'), findsOneWidget);
    await _tap(tester, find.text('Abbrechen'));
    expect(store.exercises.length, 2);

    await _tap(tester, options);
    await _tap(tester, removeExercise);
    await _tap(tester, find.text('Übung entfernen'));
    expect(store.exercises.single.id, 'right-press');
    expect(store.exercises.single.sets.single.id, 'right-set');
    expect(find.text(_windowPress.name), findsNothing);
    expect(find.text(_rightPress.name), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

const _windowPress = PlanExerciseSource(
  name: 'Beinpresse am Fenster',
  exerciseId: 'leg-press',
  deviceId: 'device-window',
);

const _rightPress = PlanExerciseSource(
  name: 'Beinpresse rechts',
  exerciseId: 'leg-press',
  deviceId: 'device-right',
);

Future<void> _openWorkout(WidgetTester tester, _RemovalStore store) async {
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

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

class _RemovalStore extends WorkoutStore {
  _RemovalStore(this.exercises);

  final List<WorkoutExercise> exercises;

  WorkoutSession get session => WorkoutSession(
    id: 'active-session',
    name: 'Beine',
    startedAt: DateTime.utc(2026, 12, 7),
    exercises: List.unmodifiable(exercises),
  );

  @override
  Future<WorkoutSession> removeSet(
    String sessionId,
    String exerciseId,
    String setId,
  ) async {
    expect(sessionId, session.id);
    final index = exercises.indexWhere((exercise) => exercise.id == exerciseId);
    final exercise = exercises[index];
    exercises[index] = WorkoutExercise(
      id: exercise.id,
      source: exercise.source,
      sets: exercise.sets.where((set) => set.id != setId).toList(),
    );
    return session;
  }

  @override
  Future<WorkoutSession> removeExercise(
    String sessionId,
    String exerciseId,
  ) async {
    expect(sessionId, session.id);
    exercises.removeWhere((exercise) => exercise.id == exerciseId);
    return session;
  }

  @override
  Future<WorkoutSession> addSet(String sessionId, String exerciseId) async {
    expect(sessionId, session.id);
    final index = exercises.indexWhere((exercise) => exercise.id == exerciseId);
    final exercise = exercises[index];
    exercises[index] = WorkoutExercise(
      id: exercise.id,
      source: exercise.source,
      sets: [
        ...exercise.sets,
        const WorkoutSet(id: 'new-set', reps: 10),
      ],
    );
    return session;
  }
}
