import 'level_file_exporter_stub.dart'
    if (dart.library.io) 'level_file_exporter_io.dart' as impl;

class ExportFileResult {
  const ExportFileResult({
    required this.success,
    required this.message,
    this.savedPath,
  });

  final bool success;
  final String message;
  final String? savedPath;
}

/// Platform-safe level JSON file exporter (`dart:io` on desktop/mobile, stub on web).
class LevelFileExporter {
  LevelFileExporter._();

  static Future<String> defaultDirectory() => impl.defaultExportDirectory();

  static Future<ExportFileResult> saveJsonFile({
    required String fileName,
    required String jsonContent,
    String? directoryPath,
  }) {
    return impl.saveJsonFile(
      fileName: fileName,
      jsonContent: jsonContent,
      directoryPath: directoryPath,
    );
  }
}
