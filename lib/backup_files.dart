import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class BackupFiles {
  const BackupFiles();

  static const _documents = MethodChannel(
    'de.fitnessapp.fitness_app/backup_documents',
  );
  static const _maxFileBytes = 96 * 1024 * 1024;
  static const _fileType = files.XTypeGroup(
    label: 'Fitness-Sicherungen',
    extensions: ['fitnessbackup'],
    mimeTypes: ['application/octet-stream'],
    uniformTypeIdentifiers: ['public.data'],
  );

  static bool _busy = false;

  Future<bool> save(String contents) => _withDocument(() async {
    final name = _backupName(DateTime.now());
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _withTemporaryFile((file) async {
        await _writeText(file, contents);
        return await _documents.invokeMethod<bool>('save', {
              'path': file.path,
              'name': name,
            }) ??
            false;
      });
    }

    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.fuchsia) {
      throw UnsupportedError(
        'Das Speichern einer Sicherungsdatei ist auf dieser Plattform nicht verfügbar.',
      );
    }
    final location = await files.getSaveLocation(
      acceptedTypeGroups: [_fileType],
      suggestedName: name,
    );
    if (location == null) return false;
    await _writeText(File(location.path), contents);
    return true;
  });

  Future<String?> open() => _withDocument(() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return _withTemporaryFile((file) async {
        final selected = await _documents.invokeMethod<bool>('open', {
          'path': file.path,
        });
        if (selected != true) return null;
        return _readText(file.openRead());
      });
    }

    final file = await files.openFile(acceptedTypeGroups: [_fileType]);
    if (file == null) return null;
    if (await file.length() > _maxFileBytes) throw _tooLarge;
    return _readText(file.openRead());
  });

  static Future<T> _withDocument<T>(Future<T> Function() operation) async {
    if (_busy) throw StateError('Ein Dateidialog ist bereits geöffnet.');
    _busy = true;
    try {
      return await operation();
    } finally {
      _busy = false;
    }
  }

  static Future<T> _withTemporaryFile<T>(
    Future<T> Function(File file) operation,
  ) async {
    final cache = await getTemporaryDirectory();
    final directory = await cache.createTemp('fitness-backup-');
    final file = File(
      '${directory.path}${Platform.pathSeparator}document.fitnessbackup',
    );
    try {
      return await operation(file);
    } finally {
      try {
        if (await file.exists()) await file.delete();
        await directory.delete();
      } on FileSystemException {
        // The temporary directory is private app cache storage.
      }
    }
  }

  static const _tooLarge = FormatException(
    'Die Sicherungsdatei ist zu groß. Maximal 96 MB sind möglich.',
  );

  static Future<String> _readText(Stream<List<int>> stream) async {
    try {
      return await utf8.decoder.bind(_bounded(stream)).join();
    } on FormatException catch (error) {
      if (identical(error, _tooLarge)) rethrow;
      throw const FormatException(
        'Die Sicherungsdatei ist kein gültiger UTF-8-Text.',
      );
    }
  }

  static Future<void> _writeText(File file, String contents) async {
    if (contents.length > _maxFileBytes) throw _tooLarge;
    final source = Stream<String>.fromIterable(_textChunks(contents));
    final sink = file.openWrite();
    try {
      await sink.addStream(_bounded(utf8.encoder.bind(source)));
    } finally {
      await sink.close();
    }
  }

  static Stream<List<int>> _bounded(Stream<List<int>> stream) async* {
    var bytes = 0;
    await for (final chunk in stream) {
      bytes += chunk.length;
      if (bytes > _maxFileBytes) throw _tooLarge;
      yield chunk;
    }
  }

  static Iterable<String> _textChunks(String text) sync* {
    const chunkSize = 64 * 1024;
    var start = 0;
    while (text.length - start > chunkSize) {
      var end = start + chunkSize;
      final last = text.codeUnitAt(end - 1);
      if (last >= 0xd800 && last <= 0xdbff) end--;
      yield text.substring(start, end);
      start = end;
    }
    yield text.substring(start);
  }

  static String _backupName(DateTime now) {
    String pad(int number) => number.toString().padLeft(2, '0');
    return 'Fitness-${now.year}-${pad(now.month)}-${pad(now.day)}'
        '-${pad(now.hour)}${pad(now.minute)}.fitnessbackup';
  }
}
