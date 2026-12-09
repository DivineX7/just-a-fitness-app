import 'dart:convert';

import 'package:flutter/services.dart';

import 'app_language.dart';
import 'device_data.dart';
import 'exercise_catalog_details.dart';

class CatalogImage {
  const CatalogImage({
    required this.asset,
    required this.author,
    required this.license,
    required this.licenseUrl,
    required this.source,
    this.isMuscleMap = false,
  });

  final String asset;
  final String author;
  final String license;
  final String licenseUrl;
  final String source;
  final bool isMuscleMap;

  factory CatalogImage._fromJson(Object? json) {
    final fields = json as Map<String, Object?>;
    final asset = fields['asset'] as String;
    if (!asset.startsWith('assets/catalog/images/') || asset.contains('..')) {
      throw const FormatException('An exercise catalog path is invalid.');
    }
    return CatalogImage(
      asset: asset,
      author: fields['author'] as String,
      license: fields['license'] as String,
      licenseUrl: fields['licenseUrl'] as String,
      source: fields['source'] as String,
      isMuscleMap: fields['kind'] == 'muscle_map',
    );
  }
}

class ExerciseCatalog {
  ExerciseCatalog._(List<CatalogExercise> entries, this._images)
    : entries = List.unmodifiable(entries),
      _byId = {for (final exercise in entries) exercise.id: exercise};

  static const _exerciseAsset = 'assets/catalog/exercises.json';
  static const _imageAsset = 'assets/catalog/exercise_images.json';
  static Future<ExerciseCatalog>? _shared;
  static ExerciseCatalog? _loaded;

  final List<CatalogExercise> entries;
  final Map<String, CatalogExercise> _byId;
  final Map<String, List<CatalogImage>> _images;
  late final _searchIndex = [
    for (final exercise in entries) _SearchEntry(exercise),
  ];

  static Future<ExerciseCatalog> load() async {
    final request = _shared ??= fromBundle(rootBundle);
    try {
      final catalog = await request;
      _loaded = catalog;
      return catalog;
    } catch (_) {
      if (identical(_shared, request)) _shared = null;
      rethrow;
    }
  }

  static String displaySourceName({
    required String name,
    required String? exerciseId,
    required String? deviceId,
    AppLanguage language = AppLanguage.english,
  }) {
    final exercise =
        _loaded?.find(exerciseId) ??
        starterExercises.where((item) => item.id == exerciseId).firstOrNull;
    if (exercise == null) return name;
    final translated = exercise.nameFor(language);
    for (final catalogName in {exercise.name, exercise.displayName}) {
      if (deviceId == null && name == catalogName) return translated;
      final prefix = '$catalogName · ';
      if (deviceId != null && name.startsWith(prefix)) {
        return '$translated · ${name.substring(prefix.length)}';
      }
    }
    return name;
  }

  static Future<ExerciseCatalog> fromBundle(AssetBundle bundle) async {
    final files = await Future.wait([
      bundle.loadString(_exerciseAsset),
      bundle.loadString(_imageAsset),
    ]);
    final rows = jsonDecode(files[0]) as List<Object?>;
    final legacy = {
      for (final exercise in starterExercises) exercise.id: exercise,
    };
    final packaged = <String, CatalogExercise>{};
    final sourceIds = <String>{};
    for (final row in rows) {
      final fields = row as Map<String, Object?>;
      final id = fields['id'] as String;
      final sourceId = fields['sourceId'] as String;
      if (packaged.containsKey(id) || !sourceIds.add(sourceId)) {
        throw const FormatException(
          'The exercise catalog contains duplicate IDs.',
        );
      }
      final original = legacy[id];
      final name = fields['name'] as String;
      final englishName = fields['englishName'] as String;
      final equipment = fields['equipment'] as String;
      packaged[id] = CatalogExercise(
        id: id,
        sourceId: sourceId,
        name: original?.name ?? name,
        englishName: original?.englishName ?? englishName,
        equipment: original?.equipment ?? equipment,
        englishEquipment: original?.englishEquipment,
        details: CatalogExerciseDetails.fromJson(fields['details']),
        aliases: List.unmodifiable({
          ...(fields['aliases'] as List<Object?>).cast<String>(),
          if (original != null) ...[
            ...original.aliases,
            name,
            englishName,
            equipment,
          ],
        }),
      );
    }
    final images = jsonDecode(files[1]) as Map<String, Object?>;
    return ExerciseCatalog._(
      [
        for (final exercise in starterExercises)
          packaged.remove(exercise.id) ?? exercise,
        ...packaged.values,
      ],
      {
        for (final entry in images.entries)
          if (sourceIds.contains(entry.key))
            entry.key: List.unmodifiable(
              (entry.value as List<Object?>).map(CatalogImage._fromJson),
            ),
      },
    );
  }

  CatalogExercise? find(String? id) => _byId[id];

  List<CatalogImage> imagesFor(CatalogExercise? exercise) =>
      _images[exercise?.sourceId] ?? const [];

  int replacementScore(CatalogExercise original, CatalogExercise candidate) {
    if (original.id == candidate.id) return 100;
    final first = original.details;
    final second = candidate.details;
    if (first.movementPattern == null ||
        first.movementPattern == 'other' ||
        first.movementPattern != second.movementPattern ||
        first.modality != second.modality) {
      return 0;
    }
    final sharedMuscles = first.primaryMuscles
        .where(second.primaryMuscles.contains)
        .length;
    final sharedGroups = first.primaryMuscleGroups
        .intersection(second.primaryMuscleGroups)
        .length;
    if (sharedMuscles + sharedGroups == 0) return 0;
    final sameEquipment = first.primaryEquipment.any(
      second.primaryEquipment.contains,
    );
    final equipment = first.equipment.toSet();
    final familiarSetup = second.setupEquipment.every(equipment.contains);
    return 10 +
        sharedMuscles * 5 +
        sharedGroups * 2 +
        (sameEquipment ? 12 : 0) +
        (familiarSetup ? 3 : 0) +
        (first.tracking == second.tracking ? 4 : 0);
  }

  List<CatalogExercise> search(
    String query, {
    ExerciseFilters filters = const ExerciseFilters(),
  }) {
    final normalized = normalizeCatalogSearch(query);
    if (normalized.isEmpty) {
      return filters.isEmpty
          ? entries
          : entries
                .where((exercise) => filters.matches(exercise.details))
                .toList();
    }
    final terms = normalized.split(' ');
    final exact = <CatalogExercise>[];
    final prefix = <CatalogExercise>[];
    final partial = <CatalogExercise>[];
    for (final hit in _searchIndex) {
      if (!filters.matches(hit.exercise.details)) continue;
      if (!terms.every(hit.searchText.contains)) continue;
      if (hit.names.contains(normalized)) {
        exact.add(hit.exercise);
      } else if (hit.names.any((name) => name.startsWith(normalized))) {
        prefix.add(hit.exercise);
      } else {
        partial.add(hit.exercise);
      }
    }
    return [...exact, ...prefix, ...partial];
  }
}

class _SearchEntry {
  _SearchEntry(this.exercise)
    : names = [
        exercise.name,
        exercise.englishName,
        ...exercise.aliases,
      ].map(normalizeCatalogSearch).toList();

  final CatalogExercise exercise;
  final List<String> names;
  late final searchText = [
    ...names,
    normalizeCatalogSearch(exercise.equipment),
    normalizeCatalogSearch(exercise.displayEquipment),
    ...exercise.details.equipment
        .expand(exerciseEquipmentSearchLabels)
        .map(normalizeCatalogSearch),
  ].join(' ');
}
