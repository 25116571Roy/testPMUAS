import '../config/app_config.dart';

/// Available ball movement control schemes.
enum ControlMode {
  /// Uses the device accelerometer via sensors_plus.
  tilt,

  /// Uses the on-screen touch virtual joystick.
  joystick;

  /// Human-readable label shown in Settings and Calibration screens.
  String get label => switch (this) {
        ControlMode.tilt => 'Tilt Sensor',
        ControlMode.joystick => 'Virtual Joystick',
      };

  /// Parses [ControlMode] from a persisted string, defaulting to [tilt].
  static ControlMode fromName(String? value) {
    return ControlMode.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ControlMode.tilt,
    );
  }
}

/// Immutable user preferences and lab subject profile persisted locally.
class PlayerSettings {
  const PlayerSettings({
    this.subjectName = AppConfig.defaultSubjectName,
    this.subjectTag = AppConfig.defaultSubjectTag,
    this.controlMode = ControlMode.tilt,
    this.tiltSensitivity = AppConfig.defaultTiltSensitivity,
    this.tiltDeadZone = AppConfig.defaultTiltDeadZone,
    this.soundEnabled = true,
    this.vibrationEnabled = true,
  });

  /// Display name of the test creature/player.
  final String subjectName;

  /// Lab chamber tag associated with the subject.
  final String subjectTag;

  /// Active movement control mode.
  final ControlMode controlMode;

  /// Multiplier applied to tilt accelerometer input.
  final double tiltSensitivity;

  /// Dead zone threshold below which minor device tilt is ignored.
  final double tiltDeadZone;

  /// Whether system click cues are enabled.
  final bool soundEnabled;

  /// Whether haptic feedback is enabled.
  final bool vibrationEnabled;

  /// Returns a copy with updated fields, clamping [tiltSensitivity] and [tiltDeadZone] safely.
  PlayerSettings copyWith({
    String? subjectName,
    String? subjectTag,
    ControlMode? controlMode,
    double? tiltSensitivity,
    double? tiltDeadZone,
    bool? soundEnabled,
    bool? vibrationEnabled,
  }) {
    return PlayerSettings(
      subjectName: subjectName ?? this.subjectName,
      subjectTag: subjectTag ?? this.subjectTag,
      controlMode: controlMode ?? this.controlMode,
      tiltSensitivity: (tiltSensitivity ?? this.tiltSensitivity).clamp(
        AppConfig.minTiltSensitivity,
        AppConfig.maxTiltSensitivity,
      ),
      tiltDeadZone: (tiltDeadZone ?? this.tiltDeadZone).clamp(
        AppConfig.minTiltDeadZone,
        AppConfig.maxTiltDeadZone,
      ),
      soundEnabled: soundEnabled ?? this.soundEnabled,
      vibrationEnabled: vibrationEnabled ?? this.vibrationEnabled,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is PlayerSettings &&
            other.subjectName == subjectName &&
            other.subjectTag == subjectTag &&
            other.controlMode == controlMode &&
            other.tiltSensitivity == tiltSensitivity &&
            other.tiltDeadZone == tiltDeadZone &&
            other.soundEnabled == soundEnabled &&
            other.vibrationEnabled == vibrationEnabled;
  }

  @override
  int get hashCode => Object.hash(
        subjectName,
        subjectTag,
        controlMode,
        tiltSensitivity,
        tiltDeadZone,
        soundEnabled,
        vibrationEnabled,
      );
}
