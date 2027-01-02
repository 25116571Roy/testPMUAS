/// Centralized application configuration constants (MP-PM-06: AppConfig).
class AppConfig {
  AppConfig._();

  static const String appTitle = 'Loop Dice Maze';
  static const String defaultSubjectName = 'Subject-01';
  static const String defaultSubjectTag = 'LAB-A';

  static const double minTiltSensitivity = 0.4;
  static const double maxTiltSensitivity = 2.5;
  static const double defaultTiltSensitivity = 1.0;

  static const double minTiltDeadZone = 0.02;
  static const double maxTiltDeadZone = 0.25;
  static const double defaultTiltDeadZone = 0.08;

  static const double defaultBgmVolume = 0.6;
  static const double defaultSfxVolume = 0.85;

  static const int totalLevels = 26;
}
