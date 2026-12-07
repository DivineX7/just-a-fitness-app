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

    final training = find.text('Beine');
    expect(training, findsOneWidget);
    expect(find.textContaining('2 Übungen · 2 Sätze'), findsOneWidget);
    await tester.tap(training);
    await tester.pumpAndSettle();
    expect(find.text('Beinpresse links'), findsOneWidget);
    expect(find.text('Beinbeuger'), findsOneWidget);
    expect(find.text('8 Wdh. · 30 kg'), findsOneWidget);

    final firstExercise = find.ancestor(
      of: find.text('Beinpresse links'),
      matching: find.byType(Card),
    );
    await tester.tap(
      find.descendant(of: firstExercise, matching: find.text('Korrigieren')),
    );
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
    await tester.tap(training);
    await tester.pumpAndSettle();

    expect(find.text('11 Wdh. · 30 kg'), findsOneWidget);
    expect(find.text('8 Wdh. · 30 kg'), findsNothing);
  });

  testWidgets(
    'saves an edited completion time and refreshes the session card',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final store = _MemoryWorkoutStore();
      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: WorkoutHistoryPage(store: store),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Beine'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Trainingsoptionen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abschlusszeit bearbeiten'));
      await tester.pumpAndSettle();
      final hour = find.widgetWithText(TextField, 'Stunde');
      final minute = find.widgetWithText(TextField, 'Minute');
      await tester.ensureVisible(hour);
      await tester.enterText(hour, '13');
      await tester.ensureVisible(minute);
      await tester.enterText(minute, '45');
      final save = find.text('Speichern');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(store.completedAt, DateTime(2020, 12, 5, 13, 45).toUtc());
      expect(find.textContaining('13:45 Uhr'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.textContaining('13:45 Uhr'), findsOneWidget);
    },
  );

  testWidgets('shows the session when searching for one of its exercises', (
    tester,
  ) async {
    final store = _MemoryWorkoutStore();
    await tester.pumpWidget(
      MaterialApp(home: WorkoutHistoryPage(store: store)),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Beinbeuger');
    await tester.pumpAndSettle();
    expect(find.text('Beine'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Rudern');
    await tester.pumpAndSettle();
    expect(find.text('Beine'), findsNothing);
  });
}

class _MemoryWorkoutStore extends WorkoutStore {
  DateTime completedAt = DateTime(2020, 12, 5, 11).toUtc();
  WorkoutSet set = const WorkoutSet(
    id: 'set-1',
    reps: 8,
    weightKg: 30,
    completed: true,
  );

  WorkoutSession get _session => WorkoutSession(
    id: 'workout-1',
    startedAt: DateTime(2020, 12, 5, 10).toUtc(),
    completedAt: completedAt,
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
      const WorkoutExercise(
        id: 'exercise-2',
        source: PlanExerciseSource(name: 'Beinbeuger', exerciseId: 'leg-curl'),
        sets: [WorkoutSet(id: 'set-2', reps: 10, completed: true)],
      ),
    ],
  );

  @override
  Future<WorkoutData> load() async => WorkoutData(history: [_session]);

  @override
  Future<WorkoutSession> updateCompletionTime(
    String sessionId,
    DateTime completedAt,
  ) async {
    expect(sessionId, 'workout-1');
    this.completedAt = completedAt;
    return _session;
  }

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
