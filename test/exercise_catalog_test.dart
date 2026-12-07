import 'dart:convert';

import 'package:fitness_app/device_data.dart';
import 'package:fitness_app/device_form.dart';
import 'package:fitness_app/device_photo.dart';
import 'package:fitness_app/exercise_catalog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ExerciseCatalog catalog;

  setUpAll(() async {
    catalog = await ExerciseCatalog.fromBundle(rootBundle);
  });

  test('bundles 868 unique source IDs and all twelve legacy IDs', () {
    expect(catalog.entries, hasLength(868));
    final catalogIds = catalog.entries.map((entry) => entry.id).toSet();
    final sourceIds = catalog.entries
        .map((entry) => entry.sourceId)
        .whereType<String>()
        .toSet();
    expect(catalogIds, hasLength(868));
    expect(sourceIds, hasLength(868));
    for (final starter in starterExercises) {
      expect(catalog.find(starter.id)?.name, starter.name);
    }
  });

  test('finds localized names and ranks familiar aliases first', () {
    expect(catalog.find('oedb:1003')?.name, 'Kettlebell-Kreuzheben');
    expect(catalog.search('Kettlebell-Kreuzheben').first.id, 'oedb:1003');
    expect(catalog.search('Kettlebell Deadlift').first.id, 'oedb:1003');
    expect(catalog.search('Leg Press').first.id, 'leg-press');
    expect(catalog.search('Beindruecken').first.id, 'leg-press');
    expect(catalog.search('PEC deck').first.id, 'machine-chest-fly');
    expect(catalog.search('unbekanntes Studio-Gerät'), isEmpty);
  });

  test(
    'maps image references to catalog exercises and bundles local files',
    () async {
      final photoIndex = jsonDecode(
        await rootBundle.loadString('assets/catalog/exercise_images.json'),
      ) as Map<String, Object?>;
      final sourceIds = catalog.entries
          .map((entry) => entry.sourceId)
          .whereType<String>()
          .toSet();
      expect(photoIndex.keys.toSet().difference(sourceIds), isEmpty);
      expect(sourceIds.difference(photoIndex.keys.toSet()), isEmpty);

      final images = catalog.entries.expand(catalog.imagesFor).toList();
      final count = photoIndex.values.cast<List<Object?>>().fold<int>(
        0,
        (total, entries) => total + entries.length,
      );
      expect(images, isNotEmpty);
      expect(images, hasLength(count));
      expect(images.any((image) => image.isMuscleMap), isTrue);
      for (final exercise in catalog.entries) {
        expect(catalog.imagesFor(exercise), isNotEmpty, reason: exercise.name);
      }
      for (final starter in starterExercises) {
        expect(
          catalog.imagesFor(catalog.find(starter.id)),
          isNotEmpty,
          reason: starter.name,
        );
      }

      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assets = manifest.listAssets().toSet();
      final missing = images
          .map((image) => image.asset)
          .toSet()
          .difference(assets);
      expect(missing, isEmpty);
      final sample = await rootBundle.load(images.first.asset);
      expect(sample.lengthInBytes, greaterThan(0));
    },
  );

  testWidgets(
    'assigns multiple catalog and custom exercises through offline search',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: DeviceForm(
            store: _ExerciseAssignmentStore(),
            photoPicker: DevicePhotoPicker(),
            initialName: 'Gerät im Studio',
            exerciseId: 'leg-press',
            catalog: catalog,
          ),
        ),
      );
      final assignment = find.widgetWithText(ListTile, 'Übungen zuordnen');
      expect(find.text('Beinpresse'), findsOneWidget);
      await tester.ensureVisible(assignment);
      await tester.tap(assignment);
      await tester.pumpAndSettle();

      final search = find.widgetWithText(TextField, 'Übung suchen');
      await tester.enterText(search, 'Kettlebell Deadlift');
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(CheckboxListTile, 'Kettlebell-Kreuzheben'),
      );
      await tester.enterText(search, 'Studio-Übung');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Studio-Übung'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Auswahl übernehmen (3)'));
      await tester.pumpAndSettle();

      expect(
        find.text('Beinpresse, Kettlebell-Kreuzheben, Studio-Übung'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _ExerciseAssignmentStore extends DeviceStore {
  @override
  Future<List<CustomExercise>> loadCustomExercises() async => const [
    CustomExercise(
      id: 'custom:1234567890abcdef1234567890abcdef',
      name: 'Studio-Übung',
    ),
  ];
}
