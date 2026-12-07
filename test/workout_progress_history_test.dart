import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:fitness_app/workout_history_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('refreshes session and exercise progress after correction', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(430, 900);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final store = _ProgressWorkoutStore();
    await tester.pumpWidget(
      MaterialApp(home: WorkoutHistoryPage(store: store)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Aktuelles Training'));
    await tester.pumpAndSettle();
    expect(find.text('Gesamtvergleich'), findsOneWidget);
    expect(find.text('+20 %'), findsOneWidget);
    expect(find.text('Trainingsvolumen · +20 %'), findsOneWidget);

    final correction = find.text('Korrigieren');
    await tester.ensureVisible(correction);
    await tester.tap(correction);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Wiederholungen'),
      '8',
    );
    await tester.tap(find.text('Änderung speichern'));
    await tester.pumpAndSettle();

    expect(store.currentReps, 8);
    expect(find.text('−4 %'), findsOneWidget);
    expect(find.text('Trainingsvolumen · −4 %'), findsOneWidget);
    expect(find.text('+20 %'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

class _ProgressWorkoutStore extends WorkoutStore {
  int currentReps = 10;

  static const _source = PlanExerciseSource(
    name: 'Bankdrücken',
    exerciseId: 'bench-press',
    deviceId: 'bench-1',
  );

  WorkoutSession get _current => _session(
    id: 'current',
    name: 'Aktuelles Training',
    day: 5,
    reps: currentReps,
    weightKg: 60,
  );

  @override
  Future<WorkoutData> load() async => WorkoutData(
    history: [
      _current,
      _session(
        id: 'previous',
        name: 'Vorheriges Training',
        day: 2,
        reps: 10,
        weightKg: 50,
      ),
    ],
  );

  @override
  Future<WorkoutSession> saveSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int reps,
    double? weightKg,
  }) async {
    expect(sessionId, 'current');
    expect(exerciseId, 'current-exercise');
    expect(setId, 'current-set');
    expect(weightKg, 60);
    currentReps = reps;
    return _current;
  }

  WorkoutSession _session({
    required String id,
    required String name,
    required int day,
    required int reps,
    required double weightKg,
  }) => WorkoutSession(
    id: id,
    name: name,
    dayId: 'upper-body',
    startedAt: DateTime.utc(2026, 12, day, 9),
    completedAt: DateTime.utc(2026, 12, day, 10),
    exercises: [
      WorkoutExercise(
        id: '$id-exercise',
        source: _source,
        sets: [
          WorkoutSet(
            id: '$id-set',
            reps: reps,
            weightKg: weightKg,
            completed: true,
          ),
        ],
      ),
    ],
  );
}
