import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:image_picker/image_picker.dart';

import '../models/custom_sprite_pack.dart';
import '../utils/sprite_file_store.dart';

/// Function signature for picking raw image bytes from camera or gallery (injectable for tests).
typedef ImageSourcePicker = Future<Uint8List?> Function(ImageSource source);

/// Function signature for saving normalized PNG bytes (injectable for widget tests).
typedef SpriteBytesSaver = Future<String?> Function(
  SpriteSlot slot,
  Uint8List pngBytes,
);

/// Service wrapping [ImagePicker] + square 128x128 PNG normalization for custom sprites (MP-PM-10).
class CameraSpriteService {
  CameraSpriteService({
    ImagePicker? picker,
    this.customBytePicker,
    this.customSaveHandler,
    this.storageDirectoryOverride,
    this.normalizeTo128Square = true,
  }) : _picker = picker ?? ImagePicker();

  static const int spriteSizePx = 128;

  final ImagePicker _picker;
  final ImageSourcePicker? customBytePicker;
  final SpriteBytesSaver? customSaveHandler;
  final String? storageDirectoryOverride;
  final bool normalizeTo128Square;

  /// Picks an image from Camera or Gallery, center-crops it to 128x128 PNG,
  /// writes it to app storage, and returns the saved file path (or `null` if cancelled).
  Future<String?> captureAndProcessSprite({
    required SpriteSlot slot,
    required ImageSource source,
  }) async {
    final Uint8List? rawBytes;
    if (customBytePicker != null) {
      rawBytes = await customBytePicker!(source);
    } else {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 92,
      );
      if (file == null) return null;
      rawBytes = await file.readAsBytes();
    }

    if (rawBytes == null || rawBytes.isEmpty) return null;

    final croppedPng = normalizeTo128Square
        ? await cropSquarePng(rawBytes, targetSize: spriteSizePx)
        : rawBytes;
    if (croppedPng == null) return null;

    if (customSaveHandler != null) {
      return customSaveHandler!(slot, croppedPng);
    }
    return SpriteFileStore.savePngBytes(
      slotSlug: slot.fileSlug,
      pngBytes: croppedPng,
      customDirectoryPath: storageDirectoryOverride,
    );
  }

  /// Center-crops any supported encoded image to a crisp square [targetSize]x[targetSize] PNG.
  static Future<Uint8List?> cropSquarePng(
    Uint8List sourceBytes, {
    int targetSize = spriteSizePx,
  }) async {
    ui.Codec? codec;
    ui.Image? src;
    ui.Image? out;
    try {
      codec = await ui.instantiateImageCodec(sourceBytes);
      final frame = await codec.getNextFrame();
      src = frame.image;

      final w = src.width.toDouble();
      final h = src.height.toDouble();
      if (w <= 0 || h <= 0) return null;

      final side = math.min(w, h);
      final srcRect = Rect.fromLTWH(
        (w - side) / 2.0,
        (h - side) / 2.0,
        side,
        side,
      );
      final dstRect = Rect.fromLTWH(
        0,
        0,
        targetSize.toDouble(),
        targetSize.toDouble(),
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..filterQuality = FilterQuality.medium
        ..isAntiAlias = true;
      canvas.drawImageRect(src, srcRect, dstRect, paint);

      final picture = recorder.endRecording();
      out = await picture.toImage(targetSize, targetSize);
      picture.dispose();

      final byteData = await out.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      src?.dispose();
      out?.dispose();
      codec?.dispose();
    }
  }
}
