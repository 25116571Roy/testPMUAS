import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'sprite_file_store_stub.dart'
    if (dart.library.io) 'sprite_file_store_io.dart' as impl;

/// Platform-safe local file store for cropped 128x128 custom sprite PNGs.
class SpriteFileStore {
  SpriteFileStore._();

  static Future<Uint8List?> readBytes(String path) => impl.readSpriteBytes(path);

  static Future<String?> savePngBytes({
    required String slotSlug,
    required Uint8List pngBytes,
    String? customDirectoryPath,
  }) =>
      impl.saveSpritePngBytes(
        slotSlug: slotSlug,
        pngBytes: pngBytes,
        customDirectoryPath: customDirectoryPath,
      );

  static Future<void> deleteIfExists(String path) =>
      impl.deleteSpriteFile(path);

  static Widget? buildFileImage(
    String path, {
    double? width,
    double? height,
    BoxFit fit = BoxFit.cover,
    FilterQuality filterQuality = FilterQuality.none,
    Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
  }) =>
      impl.buildSpriteFileImage(
        path,
        width: width,
        height: height,
        fit: fit,
        filterQuality: filterQuality,
        errorBuilder: errorBuilder,
      );
}
