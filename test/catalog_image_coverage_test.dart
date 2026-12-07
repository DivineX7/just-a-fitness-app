import 'dart:convert';

import 'package:fitness_app/exercise_catalog.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'has a bundled movement image or muscle diagram for every exercise',
    () async {
      final catalog = await ExerciseCatalog.fromBundle(rootBundle);
      final imageIndex = jsonDecode(
        await rootBundle.loadString('assets/catalog/exercise_images.json'),
      ) as Map<String, Object?>;
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      final assetPaths = manifest.listAssets().toSet();

      expect(imageIndex, hasLength(catalog.entries.length));
      for (final exercise in catalog.entries) {
        final images = catalog.imagesFor(exercise);
        expect(images, isNotEmpty, reason: exercise.name);
        expect(
          images.every((image) => assetPaths.contains(image.asset)),
          isTrue,
          reason: exercise.name,
        );
      }

      final images = imageIndex.values.cast<List<Object?>>().expand(
        (entries) => entries.cast<Map<String, Object?>>(),
      );
      final muscleMaps = images.where((image) => image['kind'] == 'muscle_map');
      final movementImages = images.where(
        (image) => image['license'] == 'CC0 1.0',
      );
      expect(muscleMaps, isNotEmpty);
      expect(movementImages, isNotEmpty);
    },
  );
}
