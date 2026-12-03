/// Centralized application configuration constants (MP-PM-06: AppConfig).
class AppConfig {
  AppConfig._();

  static const String appTitle = 'Loop Dice Maze';
  static const String defaultSubjectName = 'Subject-01';
  static const String defaultSubjectTag = 'LAB-A';

  static const double minTiltSensitivity = 0.4;
  static const double maxTiltSensitivity = 2.5;
  static const double defaultTiltSensitivity = 1.0;

  static const int totalLevels = 3;
}
