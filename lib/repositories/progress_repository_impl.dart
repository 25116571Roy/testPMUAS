import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/level_progress.dart';
import '../utils/app_logger.dart';
import 'progress_repository.dart';

/// [SharedPreferences]-backed implementation of [ProgressRepository].
class ProgressRepositoryImpl implements ProgressRepository {
  ProgressRepositoryImpl({this._prefs});

  static const String _keyHighestUnlocked = 'ldm_highest_unlocked_level';
  static const String _keyBestTimes = 'ldm_best_times_ms';

  SharedPreferences? _prefs;

  Future<SharedPreferences?> _getPrefs() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } catch (e) {
      AppLogger.warning('ProgressRepo', 'Failed to open preferences: $e');
      return null;
    }
  }

  @override
  Future<LevelProgress> load() async {
    final prefs = await _getPrefs();
    if (prefs == null) return const LevelProgress();
    try {
      final highest = prefs.getInt(_keyHighestUnlocked) ?? 1;
      final rawTimes = prefs.getString(_keyBestTimes);
      final Map<String, int> times = {};
      if (rawTimes != null && rawTimes.isNotEmpty) {
        final decoded = jsonDecode(rawTimes);
        if (decoded is Map) {
          for (final entry in decoded.entries) {
            final value = entry.value;
            if (value is num) {
              times[entry.key.toString()] = value.toInt();
            }
          }
        }
      }
      return LevelProgress(
        highestUnlockedLevel: highest < 1 ? 1 : highest,
        bestTimesMs: Map.unmodifiable(times),
      );
    } catch (e) {
      AppLogger.warning('ProgressRepo', 'Failed to parse progress: $e');
      return const LevelProgress();
    }
  }

  @override
  Future<bool> save(LevelProgress progress) async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    try {
      await prefs.setInt(_keyHighestUnlocked, progress.highestUnlockedLevel);
      await prefs.setString(_keyBestTimes, jsonEncode(progress.bestTimesMs));
      return true;
    } catch (e) {
      AppLogger.error('ProgressRepo', 'Failed to save progress: $e');
      return false;
    }
  }

  @override
  Future<bool> reset() async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    try {
      await prefs.remove(_keyHighestUnlocked);
      await prefs.remove(_keyBestTimes);
      return true;
    } catch (e) {
      AppLogger.error('ProgressRepo', 'Failed to reset progress: $e');
      return false;
    }
  }
}
