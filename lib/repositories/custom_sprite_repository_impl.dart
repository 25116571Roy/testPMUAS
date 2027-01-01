import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/custom_sprite_pack.dart';
import '../utils/app_logger.dart';
import 'custom_sprite_repository.dart';

/// [SharedPreferences]-backed implementation of [CustomSpriteRepository].
class CustomSpriteRepositoryImpl implements CustomSpriteRepository {
  CustomSpriteRepositoryImpl({this._prefs});

  static const String _keyPackJson = 'ldm_custom_sprite_pack_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences?> _getPrefs() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } catch (e) {
      AppLogger.warning('CustomSpriteRepo', 'Failed to open preferences: $e');
      return null;
    }
  }

  @override
  Future<CustomSpritePack> load() async {
    final prefs = await _getPrefs();
    if (prefs == null) return CustomSpritePack();
    final raw = prefs.getString(_keyPackJson);
    if (raw == null || raw.isEmpty) return CustomSpritePack();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return CustomSpritePack();
      final enabled = decoded['enabled'] as bool? ?? true;
      final slotsRaw = decoded['slots'];
      final paths = <String, String>{};
      if (slotsRaw is Map) {
        for (final entry in slotsRaw.entries) {
          final k = entry.key.toString();
          final v = entry.value?.toString() ?? '';
          if (k.isNotEmpty && v.isNotEmpty) {
            paths[k] = v;
          }
        }
      }
      return CustomSpritePack(customPaths: paths, enabled: enabled);
    } catch (e) {
      AppLogger.warning('CustomSpriteRepo', 'Failed to decode sprite pack: $e');
      return CustomSpritePack();
    }
  }

  @override
  Future<bool> save(CustomSpritePack pack) async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    try {
      final encoded = jsonEncode({
        'enabled': pack.enabled,
        'slots': pack.customPaths,
      });
      final ok = await prefs.setString(_keyPackJson, encoded);
      return ok;
    } catch (e) {
      AppLogger.warning('CustomSpriteRepo', 'Failed to save sprite pack: $e');
      return false;
    }
  }

  @override
  Future<bool> clear() async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    return prefs.remove(_keyPackJson);
  }
}
