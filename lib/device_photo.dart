import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart' as files;
import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import 'app_language.dart';
import 'local_fitness_storage.dart';

typedef RecoveredDevicePhoto = ({Uint8List bytes, String? deviceId});

class DevicePhotoException extends FormatException {
  const DevicePhotoException(super.message, this._german);

  final String _german;

  String messageFor(AppLanguage language) => language.text(message, _german);
}

class DevicePhotoPicker {
  static const _maxSide = 1200;
  static const _maxInputBytes = 32 * 1024 * 1024;
  static const _imageTypes = files.XTypeGroup(
    label: 'Images',
    extensions: ['jpg', 'jpeg', 'png', 'webp', 'heic', 'heif'],
    mimeTypes: [
      'image/jpeg',
      'image/png',
      'image/webp',
      'image/heic',
      'image/heif',
    ],
    uniformTypeIdentifiers: [
      'public.jpeg',
      'public.png',
      'org.webmproject.webp',
      'public.heic',
      'public.heif',
    ],
  );

  final ImagePicker _picker = ImagePicker();

  Future<Uint8List?> takePhoto({String? editingDeviceId}) =>
      _pickImage(ImageSource.camera, editingDeviceId);

  Future<Uint8List?> pickFromGallery({String? editingDeviceId}) =>
      _pickImage(ImageSource.gallery, editingDeviceId);

  Future<Uint8List?> pickFromFiles() async {
    final file = await files.openFile(acceptedTypeGroups: [_imageTypes]);
    return _prepareImage(file);
  }

  Future<RecoveredDevicePhoto?> recoverLostPhoto() async {
    if (!_isAndroid) return null;

    final pending = await _pendingEditFile();
    try {
      final result = await _picker.retrieveLostData();
      final exception = result.exception;
      if (exception != null) throw exception;
      final bytes = await _prepareImage(result.file);
      if (bytes == null) return null;
      final deviceId = await pending.exists()
          ? await pending.readAsString()
          : null;
      return (bytes: bytes, deviceId: deviceId);
    } finally {
      if (await pending.exists()) await pending.delete();
    }
  }

  Future<Uint8List?> _pickImage(
    ImageSource source,
    String? editingDeviceId,
  ) async {
    final pending = _isAndroid ? await _pendingEditFile() : null;
    if (pending != null) {
      if (editingDeviceId == null) {
        if (await pending.exists()) await pending.delete();
      } else {
        await pending.parent.create(recursive: true);
        await pending.writeAsString(editingDeviceId, flush: true);
      }
    }
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: _maxSide.toDouble(),
        maxHeight: _maxSide.toDouble(),
        requestFullMetadata: false,
      );
      return await _prepareImage(file);
    } finally {
      if (pending != null && await pending.exists()) await pending.delete();
    }
  }

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<File> _pendingEditFile() async => localDataFile(
    await getApplicationSupportDirectory(),
    '.pending-device-photo',
  );

  Future<Uint8List?> _prepareImage(XFile? file) async {
    if (file == null) return null;
    if (await file.length() > _maxInputBytes) {
      throw const DevicePhotoException(
        'The image must be 32 MB or smaller.',
        'Das Bild darf höchstens 32 MB groß sein.',
      );
    }

    final bytes = await file.readAsBytes();
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final isLandscape = descriptor.width >= descriptor.height;
      final width = isLandscape && descriptor.width > _maxSide
          ? _maxSide
          : null;
      final height = !isLandscape && descriptor.height > _maxSide
          ? _maxSide
          : null;
      codec = await descriptor.instantiateCodec(
        targetWidth: width,
        targetHeight: height,
      );
      image = (await codec.getNextFrame()).image;
      // Re-encode the rendered pixels so source metadata stays out of the copy.
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      if (png == null) {
        throw const DevicePhotoException(
          'Could not save the image.',
          'Bild konnte nicht gespeichert werden.',
        );
      }
      return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }
}
