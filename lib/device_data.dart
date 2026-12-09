import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'app_language.dart';
import 'exercise_catalog_details.dart';
import 'exercise_tracking.dart';
import 'local_fitness_storage.dart';

class CatalogExercise {
  const CatalogExercise({
    required this.id,
    required this.name,
    required this.englishName,
    required this.equipment,
    this.englishEquipment,
    this.sourceId,
    this.aliases = const [],
    this.details = const CatalogExerciseDetails(),
  });

  final String id;
  final String name;
  final String englishName;
  final String equipment;
  final String? englishEquipment;
  final String? sourceId;
  final List<String> aliases;
  final CatalogExerciseDetails details;

  String get displayName => nameFor(AppLanguage.english);

  String nameFor(AppLanguage language) =>
      language.text(englishName.isEmpty ? name : englishName, name);

  String get displayEquipment => equipmentFor(AppLanguage.english);

  String equipmentFor(AppLanguage language) {
    if (language == AppLanguage.german) return equipment;
    if (englishEquipment case final label?) return label;
    final equipmentIds = details.equipment;
    if (equipmentIds.isEmpty) return equipment;
    return equipmentIds.map(exerciseEquipmentLabel).toSet().join(', ');
  }

  bool matches(String query) => _matches(query, [
    name,
    englishName,
    equipment,
    displayEquipment,
    ...details.equipment.expand(exerciseEquipmentSearchLabels),
    ...aliases,
  ]);
}

const starterExercises = [
  CatalogExercise(
    id: 'lat-pulldown',
    name: 'Latzug',
    englishName: 'Lat Pulldown',
    equipment: 'Latzugmaschine',
    englishEquipment: 'Lat pulldown machine',
    aliases: ['Kabelzug', 'Latziehen'],
  ),
  CatalogExercise(
    id: 'leg-press',
    name: 'Beinpresse',
    englishName: 'Leg Press',
    equipment: 'Beinpresse',
    englishEquipment: 'Leg press machine',
    aliases: ['Beindrücken', 'Schlittenpresse'],
  ),
  CatalogExercise(
    id: 'chest-press',
    name: 'Brustpresse',
    englishName: 'Chest Press',
    equipment: 'Brustpresse',
    englishEquipment: 'Chest press machine',
    aliases: ['Bankdrücken an der Maschine'],
  ),
  CatalogExercise(
    id: 'machine-chest-fly',
    name: 'Butterfly',
    englishName: 'Machine Chest Fly',
    equipment: 'Butterfly-Maschine',
    englishEquipment: 'Pec deck machine',
    aliases: ['Pec Deck', 'Pectoral Fly'],
  ),
  CatalogExercise(
    id: 'seated-cable-row',
    name: 'Rudern am Kabelzug',
    englishName: 'Seated Cable Row',
    equipment: 'Kabelzug',
    englishEquipment: 'Cable machine',
    aliases: ['Kabelrudern', 'Ruderzug'],
  ),
  CatalogExercise(
    id: 'leg-extension',
    name: 'Beinstrecken',
    englishName: 'Leg Extension',
    equipment: 'Beinstrecker',
    englishEquipment: 'Leg extension machine',
    aliases: ['Beinstrecker-Maschine'],
  ),
  CatalogExercise(
    id: 'seated-leg-curl',
    name: 'Beinbeugen sitzend',
    englishName: 'Seated Leg Curl',
    equipment: 'Beinbeuger',
    englishEquipment: 'Leg curl machine',
    aliases: ['Beinbeuger-Maschine'],
  ),
  CatalogExercise(
    id: 'shoulder-press',
    name: 'Schulterdrücken',
    englishName: 'Shoulder Press',
    equipment: 'Schulterpresse',
    englishEquipment: 'Shoulder press machine',
    aliases: ['Schulterdrücken an der Maschine'],
  ),
  CatalogExercise(
    id: 'cable-triceps-pushdown',
    name: 'Trizepsdrücken am Kabelzug',
    englishName: 'Cable Triceps Pushdown',
    equipment: 'Kabelzug',
    englishEquipment: 'Cable machine',
    aliases: ['Trizeps am Seil', 'Pushdown'],
  ),
  CatalogExercise(
    id: 'dumbbell-biceps-curl',
    name: 'Kurzhantel-Bizepscurl',
    englishName: 'Dumbbell Biceps Curl',
    equipment: 'Kurzhantel',
    englishEquipment: 'Dumbbells',
    aliases: ['Bizepscurl', 'Dumbbell Curl'],
  ),
  CatalogExercise(
    id: 'barbell-bench-press',
    name: 'Langhantel-Bankdrücken',
    englishName: 'Barbell Bench Press',
    equipment: 'Langhantel und Flachbank',
    englishEquipment: 'Barbell, Flat bench',
    aliases: ['Bankdrücken', 'Bench Press'],
  ),
  CatalogExercise(
    id: 'barbell-squat',
    name: 'Langhantel-Kniebeuge',
    englishName: 'Barbell Squat',
    equipment: 'Langhantel',
    englishEquipment: 'Barbell',
    aliases: ['Kniebeuge', 'Squat'],
  ),
];

class CustomExercise {
  const CustomExercise({
    required this.id,
    required this.name,
    this.notes,
    this.equipment,
    this.tracking = ExerciseTracking.weightReps,
  });

  final String id;
  final String name;
  final String? notes;
  final String? equipment;
  final ExerciseTracking tracking;

  static bool isId(String? value) =>
      value != null && _customExerciseId.hasMatch(value);

  ExerciseLoadMode get loadMode => switch (tracking) {
    ExerciseTracking.weightReps ||
    ExerciseTracking.timeWeight => ExerciseLoadMode.external,
    _ => ExerciseLoadMode.bodyweight,
  };

  CatalogExercise asCatalogExercise() => CatalogExercise(
    id: id,
    name: name,
    englishName: '',
    equipment: equipment ?? '',
    details: CatalogExerciseDetails(tracking: tracking, loadMode: loadMode),
  );

  bool matches(String query) => _matches(query, [name, equipment ?? '']);

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    if (notes != null) 'notes': notes,
    if (equipment != null) 'equipment': equipment,
    if (tracking != ExerciseTracking.weightReps) 'tracking': tracking.key,
  };

  factory CustomExercise.fromJson(Object? value) {
    final entry = _libraryRecord(value);
    final id = entry['id'];
    final name = entry['name'];
    if (id is! String || !isId(id) || name is! String || name.trim().isEmpty) {
      throw _invalidLibrary;
    }
    return CustomExercise(
      id: id,
      name: name.trim(),
      notes: _libraryText(entry['notes']),
      equipment: _libraryText(entry['equipment']),
      tracking: ExerciseTracking.fromKey(entry['tracking']),
    );
  }
}

class StudioDevice {
  const StudioDevice({
    required this.id,
    required this.name,
    this.manufacturer,
    this.model,
    this._exerciseId,
    this._exerciseIds,
    this.notes,
    this.photoPath,
  });

  final String id;
  final String name;
  final String? manufacturer;
  final String? model;
  final List<String>? _exerciseIds;
  final String? _exerciseId;
  final String? notes;
  final String? photoPath;

  List<String> get exerciseIds => _exerciseIds ?? [?_exerciseId];
  String? get exerciseId =>
      _exerciseIds == null ? _exerciseId : _exerciseIds.firstOrNull;

  bool matches(String query) =>
      _matches(query, [name, manufacturer ?? '', model ?? '']);

  StudioDevice withPhotoPath(String? path) => StudioDevice(
    id: id,
    name: name,
    manufacturer: manufacturer,
    model: model,
    exerciseIds: exerciseIds,
    notes: notes,
    photoPath: path,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'manufacturer': manufacturer,
    'model': model,
    'exerciseId': exerciseId,
    if (exerciseIds.length > 1) 'exerciseIds': exerciseIds,
    'notes': notes,
  };

  factory StudioDevice.fromJson(Object? value) {
    final entry = _libraryRecord(value);
    final id = entry['id'];
    final name = entry['name'];
    if (id is! String ||
        !_deviceId.hasMatch(id) ||
        name is! String ||
        name.trim().isEmpty) {
      throw _invalidLibrary;
    }
    final legacyId = _libraryText(entry['exerciseId']);
    final linked = entry['exerciseIds'];
    final ids = linked == null
        ? [?legacyId]
        : _libraryList(linked, (item) {
            if (item is! String || item.isEmpty || item != item.trim()) {
              throw _invalidLibrary;
            }
            return item;
          });
    if (ids.length != ids.toSet().length ||
        (legacyId != null && ids.firstOrNull != legacyId)) {
      throw _invalidLibrary;
    }
    return StudioDevice(
      id: id,
      name: name.trim(),
      manufacturer: _libraryText(entry['manufacturer']),
      model: _libraryText(entry['model']),
      exerciseIds: List.unmodifiable(ids),
      notes: _libraryText(entry['notes']),
    );
  }
}

typedef DeviceLibrarySnapshot = ({
  List<StudioDevice> devices,
  List<CustomExercise> customExercises,
});

class DeviceStore {
  DeviceStore({Future<Directory> Function()? directoryProvider})
    : _storage = LocalFitnessStorage(directoryProvider: directoryProvider);

  final LocalFitnessStorage _storage;

  Future<List<StudioDevice>> load() => _storage.run(readSnapshot);

  Future<List<CustomExercise>> loadCustomExercises() =>
      _storage.run((directory) async {
        return (await readLibrarySnapshot(directory)).customExercises;
      });

  Future<StudioDevice> add({
    required String name,
    String? manufacturer,
    String? model,
    String? exerciseId,
    List<String>? exerciseIds,
    String? notes,
    Uint8List? photoBytes,
  }) => _saveDevice(
    name: name,
    manufacturer: manufacturer,
    model: model,
    exerciseIds: exerciseIds ?? [?exerciseId],
    notes: notes,
    photoBytes: photoBytes,
  );

  Future<StudioDevice> update({
    required String id,
    required String name,
    String? manufacturer,
    String? model,
    List<String>? exerciseIds,
    String? notes,
    Uint8List? photoBytes,
    bool removePhoto = false,
  }) => _saveDevice(
    id: id,
    name: name,
    manufacturer: manufacturer,
    model: model,
    exerciseIds: exerciseIds,
    notes: notes,
    photoBytes: photoBytes,
    removePhoto: removePhoto,
  );

  Future<StudioDevice> _saveDevice({
    String? id,
    required String name,
    required String? manufacturer,
    required String? model,
    required List<String>? exerciseIds,
    required String? notes,
    required Uint8List? photoBytes,
    bool removePhoto = false,
  }) async {
    final trimmedName = _requiredName(name);
    final assignments = exerciseIds == null
        ? null
        : {for (final value in exerciseIds) ?_optionalText(value)}.toList();
    final photo = photoBytes == null || photoBytes.isEmpty
        ? null
        : Uint8List.fromList(photoBytes);
    if (removePhoto && photo != null) {
      throw ArgumentError('Choose either to remove or to replace the photo.');
    }

    return _storage.run((directory) async {
      final library = await readLibrarySnapshot(directory);
      final devices = library.devices.toList();
      final index = id == null
          ? -1
          : devices.indexWhere((item) => item.id == id);
      if (id != null && index < 0) {
        throw StateError('Device not found.');
      }

      final existing = index < 0 ? null : devices[index];
      final deviceId = id ?? _newId();
      final linkedIds =
          assignments ?? existing?.exerciseIds ?? const <String>[];
      final customIds = library.customExercises.map((item) => item.id).toSet();
      if (linkedIds.any(
        (id) => id.startsWith('custom:') && !customIds.contains(id),
      )) {
        throw ArgumentError('An assigned custom exercise could not be found.');
      }

      final photoName = 'device-$deviceId.png';
      final device = StudioDevice(
        id: deviceId,
        name: trimmedName,
        manufacturer: _optionalText(manufacturer),
        model: _optionalText(model),
        exerciseIds: List.unmodifiable(linkedIds),
        notes: _optionalText(notes),
        photoPath: removePhoto
            ? null
            : photo != null
            ? localDataFile(directory, photoName).path
            : existing?.photoPath,
      );
      if (index < 0) {
        devices.add(device);
      } else {
        devices[index] = device;
      }

      final snapshot = encodeSnapshot(
        devices,
        customExercises: library.customExercises,
      );
      if (photo == null && !removePhoto) {
        await writeLocalData(
          localDataFile(directory, 'devices.json'),
          snapshot,
        );
      } else {
        await LocalFitnessStorage.commit(directory, {
          'devices.json': snapshot,
          photoName: ?photo,
        }, removePhotos: removePhoto ? [photoName] : const []);
      }
      return device;
    });
  }

  Future<CustomExercise> addCustomExercise({
    required String name,
    String? notes,
    String? equipment,
    ExerciseTracking tracking = ExerciseTracking.weightReps,
  }) => _saveCustomExercise(
    name: name,
    notes: notes,
    equipment: equipment,
    tracking: tracking,
  );

  Future<CustomExercise> updateCustomExercise({
    required String id,
    required String name,
    String? notes,
    String? equipment,
    ExerciseTracking? tracking,
  }) => _saveCustomExercise(
    id: id,
    name: name,
    notes: notes,
    equipment: equipment,
    tracking: tracking,
  );

  Future<CustomExercise> _saveCustomExercise({
    String? id,
    required String name,
    required String? notes,
    required String? equipment,
    required ExerciseTracking? tracking,
  }) async {
    final trimmedName = _requiredName(name);
    return _storage.run((directory) async {
      final library = await readLibrarySnapshot(directory);
      final exercises = library.customExercises.toList();
      final index = id == null
          ? -1
          : exercises.indexWhere((item) => item.id == id);
      if (id != null && index < 0) {
        throw StateError('Custom exercise not found.');
      }
      final exercise = CustomExercise(
        id: id ?? 'custom:${_newId()}',
        name: trimmedName,
        notes: _optionalText(notes),
        equipment: _optionalText(equipment),
        tracking:
            tracking ??
            (index < 0
                ? ExerciseTracking.weightReps
                : exercises[index].tracking),
      );
      if (index < 0) {
        exercises.add(exercise);
      } else {
        exercises[index] = exercise;
      }
      await writeLocalData(
        localDataFile(directory, 'devices.json'),
        encodeSnapshot(library.devices, customExercises: exercises),
      );
      return exercise;
    });
  }

  static Uint8List encodeSnapshot(
    List<StudioDevice> devices, {
    List<CustomExercise> customExercises = const [],
  }) {
    final hasLibrary =
        customExercises.isNotEmpty ||
        devices.any((device) => device.exerciseIds.length > 1);
    return utf8.encode(
      jsonEncode({
        'version': hasLibrary ? 2 : 1,
        'devices': [
          for (final device in devices)
            {...device.toJson(), 'hasPhoto': device.photoPath != null},
        ],
        if (hasLibrary)
          'customExercises': [
            for (final exercise in customExercises) exercise.toJson(),
          ],
      }),
    );
  }

  static Future<List<StudioDevice>> readSnapshot(Directory directory) async =>
      (await readLibrarySnapshot(directory)).devices;

  static Future<DeviceLibrarySnapshot> readLibrarySnapshot(
    Directory directory,
  ) async {
    final file = localDataFile(directory, 'devices.json');
    if (!await file.exists()) {
      return (devices: <StudioDevice>[], customExercises: <CustomExercise>[]);
    }
    final content = _libraryRecord(jsonDecode(await file.readAsString()));
    final version = content['version'];
    if (version != 1 && version != 2) throw _invalidLibrary;
    final exercises = version == 2
        ? _libraryList(content['customExercises'], CustomExercise.fromJson)
        : const <CustomExercise>[];
    final devices = _libraryList(content['devices'], (value) {
      final entry = _libraryRecord(value);
      final device = StudioDevice.fromJson(entry);
      return entry['hasPhoto'] == true
          ? device.withPhotoPath(
              localDataFile(directory, 'device-${device.id}.png').path,
            )
          : device;
    });
    final knownCustomIds = exercises.map((exercise) => exercise.id).toSet();
    if (knownCustomIds.length != exercises.length ||
        devices.map((device) => device.id).toSet().length != devices.length ||
        devices.any(
          (device) => device.exerciseIds.any(
            (id) => id.startsWith('custom:') && !knownCustomIds.contains(id),
          ),
        )) {
      throw _invalidLibrary;
    }
    return (devices: devices, customExercises: exercises);
  }
}

const _invalidLibrary = FormatException('The saved device data is invalid.');
final _customExerciseId = RegExp(r'^custom:[0-9a-f]{32}$');

Map<String, Object?> _libraryRecord(Object? value) {
  if (value is! Map<String, Object?>) throw _invalidLibrary;
  return value;
}

List<T> _libraryList<T>(Object? value, T Function(Object?) decode) {
  if (value is! List<Object?>) throw _invalidLibrary;
  return List.unmodifiable(value.map(decode));
}

String? _libraryText(Object? value) {
  if (value != null && value is! String) throw _invalidLibrary;
  return _optionalText(value as String?);
}

String _requiredName(String value) {
  final name = value.trim();
  if (name.isEmpty) {
    throw ArgumentError.value(value, 'name', 'A name is required.');
  }
  return name;
}

String _newId() {
  final random = Random.secure();
  return List.generate(
    16,
    (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
}

final _deviceId = RegExp(r'^[0-9a-f]{32}$');
final _searchSeparators = RegExp(r'[\s,./_()–—-]+');

String? _optionalText(String? value) {
  final trimmed = value?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

String normalizeCatalogSearch(String value) => value
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss')
    .replaceAll(_searchSeparators, ' ')
    .trim();

bool _matches(String query, List<String> fields) {
  final terms = normalizeCatalogSearch(query);
  if (terms.isEmpty) {
    return true;
  }
  final searchable = normalizeCatalogSearch(fields.join(' '));
  return terms.split(' ').every(searchable.contains);
}
