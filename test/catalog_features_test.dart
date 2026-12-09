import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/exercise_catalog.dart';
import 'package:fitness_app/exercise_catalog_details.dart';
import 'package:fitness_app/exercise_tracking.dart';
import 'package:fitness_app/main.dart';
import 'package:fitness_app/training_plan_data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExerciseCatalog catalog;

  setUpAll(() async => catalog = await ExerciseCatalog.load());

  test('combines main muscle, training type, equipment and text', () {
    const filters = ExerciseFilters(
      muscle: 'group:back',
      modality: 'strength',
      equipment: 'dumbbell',
    );
    final hits = catalog.search('', filters: filters);
    expect(hits, isNotEmpty);
    expect(hits.length, lessThan(catalog.entries.length));
    expect(
      hits.every(
        (entry) =>
            entry.details.primaryMuscleGroups.contains('back') &&
            entry.details.modality == 'strength' &&
            entry.details.equipment.contains('dumbbell'),
      ),
      isTrue,
    );
    expect(catalog.search('Beinpresse', filters: filters), isEmpty);
    expect(
      catalog.search('High Plank').first.details.tracking,
      ExerciseTracking.time,
    );
    expect(
      catalog.search('Laufband-Cardio').first.details.tracking,
      ExerciseTracking.distanceTime,
    );
    expect(
      catalog.entries.where((entry) => entry.details.tracking.usesDuration),
      hasLength(190),
    );
  });

  test('replacement scores exclude unrelated exercises', () {
    final original = catalog.find('lat-pulldown')!;
    expect(catalog.replacementScore(original, catalog.find('leg-press')!), 0);
    final alternatives = catalog.entries.where(
      (entry) =>
          entry.id != original.id &&
          catalog.replacementScore(original, entry) > 0,
    );
    expect(alternatives, isNotEmpty);
    expect(
      alternatives.every(
        (entry) =>
            entry.details.movementPattern == original.details.movementPattern,
      ),
      isTrue,
    );
    expect(
      alternatives.any(
        (entry) => entry.details.primaryEquipment.any(
          original.details.primaryEquipment.contains,
        ),
      ),
      isTrue,
    );
  });

  testWidgets('applies a main muscle filter in the exercise chooser', (
    tester,
  ) async {
    await _openCatalog(tester);
    expect(
      find.text('Exercise catalog · 868'),
      findsOneWidget,
      reason: tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data)
          .join(' | '),
    );
    await tester.tap(find.text('Filter'));
    await _settleCatalog(tester);
    await tester.tap(
      find.widgetWithText(DropdownButtonFormField<String>, 'Primary muscle'),
    );
    await _settleCatalog(tester);
    await tester.tap(find.text('Back').last);
    await _settleCatalog(tester);
    await tester.tap(find.text('Apply'));
    await _settleCatalog(tester);
    expect(find.widgetWithText(InputChip, 'Back'), findsOneWidget);
    expect(find.text('Exercise catalog · 868'), findsNothing);
    expect(find.text('Lat Pulldown'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('offers another assigned device in the replacement chooser', (
    tester,
  ) async {
    await _openCatalog(
      tester,
      replacementSource: const PlanExerciseSource(
        name: 'Latzug A',
        deviceId: 'a',
        exerciseId: 'lat-pulldown',
      ),
    );
    expect(find.text('Choose a replacement exercise'), findsOneWidget);
    expect(find.text('Suggested replacements'), findsOneWidget);
    expect(find.text('Custom device · Lat Pulldown'), findsOneWidget);
    expect(find.text('Latzug B'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selects one exercise from a device with several assignments', (
    tester,
  ) async {
    PlanExerciseSource? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                selected = await Navigator.of(context).push<PlanExerciseSource>(
                  MaterialPageRoute(
                    builder: (_) => CatalogPage(
                      store: _DeviceFixtures(includeMulti: true),
                      pickSource: true,
                    ),
                  ),
                );
              },
              child: const Text('Auswahl öffnen'),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await tester.tap(find.text('Auswahl öffnen'));
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 25));
    });
    await _settleCatalog(tester);
    final device = find.widgetWithText(ListTile, 'Kombigerät');
    await tester.ensureVisible(device);
    await tester.tap(device);
    await _settleCatalog(tester);
    expect(find.text('Choose an exercise for this device'), findsOneWidget);
    final exercise = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(ListTile, 'Halten am Gerät'),
    );
    await tester.ensureVisible(exercise);
    await tester.tap(exercise);
    await _settleCatalog(tester);
    await _settleCatalog(tester);
    expect(find.text('Auswahl öffnen'), findsOneWidget);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    expect(selected?.deviceId, 'multi');
    expect(selected?.exerciseId, _DeviceFixtures.customId);
    expect(selected?.tracking, ExerciseTracking.time);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openCatalog(
  WidgetTester tester, {
  PlanExerciseSource? replacementSource,
}) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(
      MaterialApp(
        home: CatalogPage(
          store: _DeviceFixtures(),
          pickSource: true,
          replacementSource: replacementSource,
        ),
      ),
    );
    // The catalog's cached load completed in the real setUpAll zone.
    await Future<void>.delayed(const Duration(milliseconds: 25));
  });
  await _settleCatalog(tester);
}

Future<void> _settleCatalog(WidgetTester tester) async {
  // A few bundled thumbnails animate continuously.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 350));
}

class _DeviceFixtures extends DeviceStore {
  _DeviceFixtures({this.includeMulti = false});

  static const customId = 'custom:12345678901234567890123456789012';
  final bool includeMulti;

  @override
  Future<List<StudioDevice>> load() async => [
    const StudioDevice(id: 'a', name: 'Latzug A', exerciseId: 'lat-pulldown'),
    const StudioDevice(id: 'b', name: 'Latzug B', exerciseId: 'lat-pulldown'),
    if (includeMulti)
      const StudioDevice(
        id: 'multi',
        name: 'Kombigerät',
        exerciseIds: ['leg-press', customId],
      ),
  ];

  @override
  Future<List<CustomExercise>> loadCustomExercises() async => [
    if (includeMulti)
      const CustomExercise(
        id: customId,
        name: 'Halten am Gerät',
        tracking: ExerciseTracking.time,
      ),
  ];
}
