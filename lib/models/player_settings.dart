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
    this.bgmEnabled = true,
    this.soundEnabled = true,
    this.bgmVolume = AppConfig.defaultBgmVolume,
    this.sfxVolume = AppConfig.defaultSfxVolume,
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

  /// Whether background music (BGM) loops are enabled.
  final bool bgmEnabled;

  /// Whether sound effects (SFX) and system click cues are enabled.
  final bool soundEnabled;

  /// Normalized BGM volume (`0.0` to `1.0`).
  final double bgmVolume;

  /// Normalized SFX volume (`0.0` to `1.0`).
  final double sfxVolume;

  /// Whether haptic feedback is enabled.
  final bool vibrationEnabled;

  /// Returns a copy with updated fields, clamping sensitivity, dead zone, and volumes safely.
  PlayerSettings copyWith({
    String? subjectName,
    String? subjectTag,
    ControlMode? controlMode,
    double? tiltSensitivity,
    double? tiltDeadZone,
    bool? bgmEnabled,
    bool? soundEnabled,
    double? bgmVolume,
    double? sfxVolume,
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
      bgmEnabled: bgmEnabled ?? this.bgmEnabled,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      bgmVolume: (bgmVolume ?? this.bgmVolume).clamp(0.0, 1.0),
      sfxVolume: (sfxVolume ?? this.sfxVolume).clamp(0.0, 1.0),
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
            other.bgmEnabled == bgmEnabled &&
            other.soundEnabled == soundEnabled &&
            other.bgmVolume == bgmVolume &&
            other.sfxVolume == sfxVolume &&
            other.vibrationEnabled == vibrationEnabled;
  }

  @override
  int get hashCode => Object.hash(
        subjectName,
        subjectTag,
        controlMode,
        tiltSensitivity,
        tiltDeadZone,
        bgmEnabled,
        soundEnabled,
        bgmVolume,
        sfxVolume,
        vibrationEnabled,
      );
}
