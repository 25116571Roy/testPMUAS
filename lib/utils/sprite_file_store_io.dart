import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:path_provider/path_provider.dart';

import 'app_logger.dart';

Future<Uint8List?> readSpriteBytes(String path) async {
  try {
    final file = File(path);
    if (!await file.exists()) return null;
    return await file.readAsBytes();
  } catch (e) {
    AppLogger.warning('SpriteFileStore', 'Failed to read "$path": $e');
    return null;
  }
}

Future<String?> saveSpritePngBytes({
  required String slotSlug,
  required Uint8List pngBytes,
  String? customDirectoryPath,
}) async {
  try {
    final baseDir = customDirectoryPath != null && customDirectoryPath.isNotEmpty
        ? Directory(customDirectoryPath)
        : Directory(
            '${(await getApplicationSupportDirectory()).path}${Platform.pathSeparator}custom_sprites',
          );
    if (!await baseDir.exists()) {
      await baseDir.create(recursive: true);
    }
    final safeSlug = slotSlug.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final fileName =
        '${safeSlug}_${DateTime.now().microsecondsSinceEpoch}.png';
    final file = File('${baseDir.path}${Platform.pathSeparator}$fileName');
    await file.writeAsBytes(pngBytes, flush: true);
    return file.path;
  } catch (e) {
    AppLogger.warning('SpriteFileStore', 'Failed to write custom sprite: $e');
    return null;
  }
}

Future<void> deleteSpriteFile(String path) async {
  try {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (e) {
    AppLogger.warning('SpriteFileStore', 'Failed to delete "$path": $e');
  }
}

Widget? buildSpriteFileImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  FilterQuality filterQuality = FilterQuality.none,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  final file = File(path);
  return Image.file(
    file,
    width: width,
    height: height,
    fit: fit,
    filterQuality: filterQuality,
    errorBuilder: errorBuilder,
  );
}
