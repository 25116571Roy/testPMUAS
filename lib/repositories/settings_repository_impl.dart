import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../models/player_settings.dart';
import '../utils/app_logger.dart';
import '../utils/validators.dart';
import 'settings_repository.dart';

/// [SharedPreferences]-backed implementation of [SettingsRepository].
class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl({this._prefs});

  static const String _keySubjectName = 'ldm_subject_name';
  static const String _keySubjectTag = 'ldm_subject_tag';
  static const String _keyControlMode = 'ldm_control_mode';
  static const String _keyTiltSensitivity = 'ldm_tilt_sensitivity';
  static const String _keyTiltDeadZone = 'ldm_tilt_dead_zone';
  static const String _keyBgmEnabled = 'ldm_bgm_enabled';
  static const String _keySoundEnabled = 'ldm_sound_enabled';
  static const String _keyBgmVolume = 'ldm_bgm_volume';
  static const String _keySfxVolume = 'ldm_sfx_volume';
  static const String _keyVibrationEnabled = 'ldm_vibration_enabled';

  SharedPreferences? _prefs;

  Future<SharedPreferences?> _getPrefs() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } catch (e) {
      AppLogger.warning('SettingsRepo', 'Failed to open preferences: $e');
      return null;
    }
  }

  @override
  Future<PlayerSettings> load() async {
    final prefs = await _getPrefs();
    if (prefs == null) return const PlayerSettings();
    try {
      final rawName = prefs.getString(_keySubjectName);
      final rawTag = prefs.getString(_keySubjectTag);
      final cleanName = rawName != null &&
              Validators.validateSubjectName(rawName) == null
          ? Validators.sanitize(rawName)
          : AppConfig.defaultSubjectName;
      final cleanTag = rawTag != null &&
              Validators.validateSubjectTag(rawTag) == null
          ? Validators.sanitize(rawTag)
          : AppConfig.defaultSubjectTag;

      final modeStr = prefs.getString(_keyControlMode);
      final sensitivity =
          prefs.getDouble(_keyTiltSensitivity) ?? AppConfig.defaultTiltSensitivity;
      final deadZone =
          prefs.getDouble(_keyTiltDeadZone) ?? AppConfig.defaultTiltDeadZone;
      final bgmEnabled = prefs.getBool(_keyBgmEnabled) ?? true;
      final sound = prefs.getBool(_keySoundEnabled) ?? true;
      final bgmVolume =
          prefs.getDouble(_keyBgmVolume) ?? AppConfig.defaultBgmVolume;
      final sfxVolume =
          prefs.getDouble(_keySfxVolume) ?? AppConfig.defaultSfxVolume;
      final vibration = prefs.getBool(_keyVibrationEnabled) ?? true;

      return PlayerSettings(
        subjectName: cleanName,
        subjectTag: cleanTag,
        controlMode: ControlMode.fromName(modeStr),
        tiltSensitivity: sensitivity.clamp(
          AppConfig.minTiltSensitivity,
          AppConfig.maxTiltSensitivity,
        ),
        tiltDeadZone: deadZone.clamp(
          AppConfig.minTiltDeadZone,
          AppConfig.maxTiltDeadZone,
        ),
        bgmEnabled: bgmEnabled,
        soundEnabled: sound,
        bgmVolume: bgmVolume.clamp(0.0, 1.0),
        sfxVolume: sfxVolume.clamp(0.0, 1.0),
        vibrationEnabled: vibration,
      );
    } catch (e) {
      AppLogger.warning('SettingsRepo', 'Failed to parse settings: $e');
      return const PlayerSettings();
    }
  }

  @override
  Future<bool> save(PlayerSettings settings) async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    try {
      await prefs.setString(
        _keySubjectName,
        Validators.sanitize(settings.subjectName),
      );
      await prefs.setString(
        _keySubjectTag,
        Validators.sanitize(settings.subjectTag),
      );
      await prefs.setString(_keyControlMode, settings.controlMode.name);
      await prefs.setDouble(_keyTiltSensitivity, settings.tiltSensitivity);
      await prefs.setDouble(_keyTiltDeadZone, settings.tiltDeadZone);
      await prefs.setBool(_keyBgmEnabled, settings.bgmEnabled);
      await prefs.setBool(_keySoundEnabled, settings.soundEnabled);
      await prefs.setDouble(_keyBgmVolume, settings.bgmVolume);
      await prefs.setDouble(_keySfxVolume, settings.sfxVolume);
      await prefs.setBool(_keyVibrationEnabled, settings.vibrationEnabled);
      return true;
    } catch (e) {
      AppLogger.error('SettingsRepo', 'Failed to save settings: $e');
      return false;
    }
  }
}
