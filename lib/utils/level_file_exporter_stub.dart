import 'level_file_exporter.dart';

Future<String> defaultExportDirectory() async => '';

Future<ExportFileResult> saveJsonFile({
  required String fileName,
  required String jsonContent,
  String? directoryPath,
}) async {
  return const ExportFileResult(
    success: false,
    message: 'Direct file saving is unavailable on Web. Use Copy JSON instead.',
  );
}
