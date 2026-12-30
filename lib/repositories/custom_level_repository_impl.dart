import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import 'custom_level_repository.dart';

/// [SharedPreferences]-backed implementation of [CustomLevelRepository].
class CustomLevelRepositoryImpl implements CustomLevelRepository {
  CustomLevelRepositoryImpl({this._prefs});

  static const String _storageKey = 'ldm_custom_levels_v1';

  SharedPreferences? _prefs;

  Future<SharedPreferences?> _getPrefs() async {
    if (_prefs != null) return _prefs;
    try {
      _prefs = await SharedPreferences.getInstance();
      return _prefs;
    } catch (e) {
      AppLogger.warning('CustomLevelRepo', 'Failed to open preferences: $e');
      return null;
    }
  }

  @override
  Future<List<CustomLevelDraft>> loadAll() async {
    final prefs = await _getPrefs();
    if (prefs == null) return const [];
    try {
      final raw = prefs.getString(_storageKey);
      if (raw == null || raw.isEmpty) return const [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final drafts = <CustomLevelDraft>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          drafts.add(CustomLevelDraft.fromJson(item));
        } else if (item is Map) {
          drafts.add(
            CustomLevelDraft.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
      drafts.sort((a, b) => b.updatedAtIso.compareTo(a.updatedAtIso));
      return List.unmodifiable(drafts);
    } catch (e) {
      AppLogger.warning('CustomLevelRepo', 'Failed to parse drafts: $e');
      return const [];
    }
  }

  Future<bool> _persistAll(List<CustomLevelDraft> drafts) async {
    final prefs = await _getPrefs();
    if (prefs == null) return false;
    try {
      await prefs.setString(
        _storageKey,
        jsonEncode([for (final d in drafts) d.toJson()]),
      );
      return true;
    } catch (e) {
      AppLogger.error('CustomLevelRepo', 'Failed to save drafts: $e');
      return false;
    }
  }

  @override
  Future<bool> save(CustomLevelDraft draft) async {
    final list = (await loadAll()).where((d) => d.id != draft.id).toList();
    list.insert(0, draft);
    return _persistAll(list);
  }

  @override
  Future<bool> delete(String id) async {
    final list = (await loadAll()).where((d) => d.id != id).toList();
    return _persistAll(list);
  }
}
