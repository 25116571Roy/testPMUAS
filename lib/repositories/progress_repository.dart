import '../models/level_progress.dart';

/// Abstraction for persisting [LevelProgress] (MP-PM-06: Repository Pattern & DIP).
abstract interface class ProgressRepository {
  /// Loads persisted [LevelProgress], defaulting to level 1 unlocked.
  Future<LevelProgress> load();

  /// Saves [progress] and returns whether the write succeeded.
  Future<bool> save(LevelProgress progress);

  /// Clears all saved progression data.
  Future<bool> reset();
}
