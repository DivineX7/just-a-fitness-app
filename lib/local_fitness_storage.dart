import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

class LocalFitnessStorage {
  LocalFitnessStorage({Future<Directory> Function()? directoryProvider})
    : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory;

  static const _stageName = '.fitness-import';
  static const _journalName = 'commit.json';
  static const _journalDraft = 'commit.json.tmp';
  static final _photoName = RegExp(r'^device-[0-9a-f]{32}\.png$');
  static Future<void> _tail = Future<void>.value();

  final Future<Directory> Function() _directoryProvider;

  Future<T> run<T>(Future<T> Function(Directory) operation) {
    final result = _tail.then((_) async {
      final directory = await _directoryProvider();
      await _recover(directory);
      return operation(directory);
    });
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  /// Publishes the changes after all files have been staged and flushed.
  ///
  /// Call within [run] so reads and writes cannot observe an in-progress import.
  static Future<void> commit(
    Directory directory,
    Map<String, Uint8List> files, {
    List<String> removePhotos = const [],
  }) async {
    if (files.isEmpty && removePhotos.isEmpty) return;
    final names = files.keys.toList(growable: false);
    if (!names.every(_isFitnessFile) ||
        !removePhotos.every(_photoName.hasMatch) ||
        removePhotos.toSet().length != removePhotos.length ||
        removePhotos.any(files.containsKey)) {
      throw ArgumentError('Die Änderung enthält einen ungültigen Dateinamen.');
    }

    final stage = _stage(directory);
    await stage.create(recursive: true);
    for (final name in names) {
      await localDataFile(stage, name).writeAsBytes(files[name]!, flush: true);
    }
    final journal = localDataFile(stage, _journalName);
    final draft = localDataFile(stage, _journalDraft);
    final changes = removePhotos.isEmpty
        ? names
        : {'files': names, 'removePhotos': removePhotos};
    await draft.writeAsString(jsonEncode(changes), flush: true);
    await draft.rename(journal.path);

    await _recover(directory);
  }

  static Future<void> _recover(Directory directory) async {
    final stage = _stage(directory);
    if (!await stage.exists()) return;
    final journal = localDataFile(stage, _journalName);
    if (await journal.exists()) {
      final changes = jsonDecode(await journal.readAsString());
      final names = changes is Map ? changes['files'] : changes;
      final removed = changes is Map ? changes['removePhotos'] : const [];
      if (names is! List ||
          names.any((name) => name is! String || !_isFitnessFile(name)) ||
          names.toSet().length != names.length ||
          removed is! List ||
          removed.any(
            (name) =>
                name is! String ||
                !_photoName.hasMatch(name) ||
                names.contains(name),
          ) ||
          removed.toSet().length != removed.length ||
          (names.isEmpty && removed.isEmpty)) {
        throw const FormatException('Das Importprotokoll ist ungültig.');
      }

      for (final name in names.cast<String>()) {
        final staged = localDataFile(stage, name);
        final target = localDataFile(directory, name);
        if (await staged.exists()) {
          await staged.rename(target.path);
        } else if (!await target.exists()) {
          throw const FormatException(
            'Die gespeicherte Sicherung ist unvollständig.',
          );
        }
      }
      for (final name in removed.cast<String>()) {
        final target = localDataFile(directory, name);
        if (await target.exists()) await target.delete();
      }
    }

    // This directory is private to the import. After a successful commit its
    // staged files are gone. Without a journal they were never published.
    await for (final entry in stage.list(followLinks: false)) {
      if (entry is File) await entry.delete();
    }
    await stage.delete();
  }

  static Directory _stage(Directory directory) =>
      Directory('${directory.path}${Platform.pathSeparator}$_stageName');

  static bool _isFitnessFile(String name) =>
      name == 'devices.json' ||
      name == 'training_plans.json' ||
      name == 'workouts.json' ||
      _photoName.hasMatch(name);
}

File localDataFile(Directory directory, String fileName) =>
    File('${directory.path}${Platform.pathSeparator}$fileName');

Future<void> writeLocalData(File file, Uint8List bytes) async {
  await file.parent.create(recursive: true);
  final pending = File('${file.path}.tmp');
  await pending.writeAsBytes(bytes, flush: true);
  await pending.rename(file.path);
}
