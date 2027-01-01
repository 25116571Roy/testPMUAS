import 'dart:typed_data';

import 'package:flutter/widgets.dart';

Future<Uint8List?> readSpriteBytes(String path) async => null;

Future<String?> saveSpritePngBytes({
  required String slotSlug,
  required Uint8List pngBytes,
  String? customDirectoryPath,
}) async =>
    null;

Future<void> deleteSpriteFile(String path) async {}

Widget? buildSpriteFileImage(
  String path, {
  double? width,
  double? height,
  BoxFit fit = BoxFit.cover,
  FilterQuality filterQuality = FilterQuality.none,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) =>
    null;
