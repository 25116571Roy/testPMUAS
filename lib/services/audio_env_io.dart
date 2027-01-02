import 'dart:io';

/// Returns true only when executed inside the `flutter test` runner.
bool get isFlutterTestEnvironment =>
    Platform.environment.containsKey('FLUTTER_TEST');
