import 'dart:io';

import 'level_file_exporter.dart';

Future<String> defaultExportDirectory() async {
  final sep = Platform.pathSeparator;
  final projectLevels = Directory('${Directory.current.path}${sep}assets${sep}levels');
  if (projectLevels.existsSync()) {
    return projectLevels.path;
  }
  if (Platform.isAndroid) {
    final downloadDir = Directory('/storage/emulated/0/Download');
    if (downloadDir.existsSync()) {
      return downloadDir.path;
    }
  }
  final home = Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home != null && home.isNotEmpty) {
    final downloads = Directory('$home${sep}Downloads');
    if (downloads.existsSync()) {
      return downloads.path;
    }
  }
  return Directory.systemTemp.path;
}

Future<ExportFileResult> saveJsonFile({
  required String fileName,
  required String jsonContent,
  String? directoryPath,
}) async {
  try {
    final sanitized = fileName.replaceAll(RegExp(r'[^a-zA-Z0-9_\-.]'), '_');
    final finalName =
        sanitized.toLowerCase().endsWith('.json') ? sanitized : '$sanitized.json';
    final dirPath = (directoryPath != null && directoryPath.trim().isNotEmpty)
        ? directoryPath.trim()
        : await defaultExportDirectory();
    final dir = Directory(dirPath);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    final sep = Platform.pathSeparator;
    final outFile = File('${dir.path}$sep$finalName');
    await outFile.writeAsString('$jsonContent\n');
    return ExportFileResult(
      success: true,
      savedPath: outFile.path,
      message: 'Exported to ${outFile.path}',
    );
  } catch (e) {
    return ExportFileResult(
      success: false,
      message: 'Failed to save file: $e',
    );
  }
}
