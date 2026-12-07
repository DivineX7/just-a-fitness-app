import 'package:fitness_app/training_plan_data.dart';
import 'package:fitness_app/workout_data.dart';
import 'package:fitness_app/workout_history_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('a corrected set stays current after reopening history', (
    tester,
  ) async {
    final store = _MemoryWorkoutStore();
    await tester.pumpWidget(
      MaterialApp(home: WorkoutHistoryPage(store: store)),
    );
    await tester.pumpAndSettle();

    final device = find.text('Beinpresse links');
    await tester.tap(device);
    await tester.pumpAndSettle();
    expect(find.text('8 Wdh. · 30 kg'), findsOneWidget);

    await tester.tap(find.text('Korrigieren'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Wiederholungen'),
      '11',
    );
    await tester.tap(find.text('Änderung speichern'));
    await tester.pumpAndSettle();
    expect(store.set.reps, 11);
    expect(find.text('11 Wdh. · 30 kg'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(device);
    await tester.pumpAndSettle();

    expect(find.text('11 Wdh. · 30 kg'), findsOneWidget);
    expect(find.text('8 Wdh. · 30 kg'), findsNothing);
  });
}

class _MemoryWorkoutStore extends WorkoutStore {
  WorkoutSet set = const WorkoutSet(
    id: 'set-1',
    reps: 8,
    weightKg: 30,
    completed: true,
  );

  WorkoutSession get _session => WorkoutSession(
    id: 'workout-1',
    startedAt: DateTime.utc(2026, 12, 5, 10),
    completedAt: DateTime.utc(2026, 12, 5, 11),
    name: 'Beine',
    exercises: [
      WorkoutExercise(
        id: 'exercise-1',
        source: const PlanExerciseSource(
          name: 'Beinpresse links',
          deviceId: 'machine-1',
          exerciseId: 'leg-press',
        ),
        sets: [set],
      ),
    ],
  );

  @override
  Future<WorkoutData> load() async => WorkoutData(history: [_session]);

  @override
  Future<WorkoutSession> saveSet(
    String sessionId,
    String exerciseId,
    String setId, {
    required int reps,
    double? weightKg,
  }) async {
    expect(sessionId, 'workout-1');
    expect(exerciseId, 'exercise-1');
    expect(setId, set.id);
    set = WorkoutSet(
      id: setId,
      reps: reps,
      weightKg: weightKg,
      completed: true,
    );
    return _session;
  }
}
