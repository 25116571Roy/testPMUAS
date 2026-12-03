import '../models/player_settings.dart';

/// Abstraction for persisting [PlayerSettings] (MP-PM-06: Repository Pattern & DIP).
abstract interface class SettingsRepository {
  /// Loads persisted [PlayerSettings], returning defaults on missing or invalid data.
  Future<PlayerSettings> load();

  /// Persists [settings] and returns whether the write succeeded.
  Future<bool> save(PlayerSettings settings);
}
