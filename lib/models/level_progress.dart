/// Persisted progression and best completion times across levels.
class LevelProgress {
  const LevelProgress({
    this.highestUnlockedLevel = 1,
    this.bestTimesMs = const {},
  });

  /// 1-based index of the highest unlocked level.
  final int highestUnlockedLevel;

  /// Map from levelId to best total completion time in milliseconds.
  final Map<String, int> bestTimesMs;

  /// Whether [levelOrder] is unlocked for play.
  bool isUnlocked(int levelOrder) => levelOrder <= highestUnlockedLevel;

  /// Returns the recorded best time in milliseconds for [levelId], if any.
  int? bestTimeFor(String levelId) => bestTimesMs[levelId];

  /// Returns an updated [LevelProgress] after completing [levelId].
  LevelProgress recordCompletion({
    required String levelId,
    required int levelOrder,
    required int totalTimeMs,
    required int totalLevels,
  }) {
    final updatedTimes = Map<String, int>.from(bestTimesMs);
    final existing = updatedTimes[levelId];
    if (existing == null || totalTimeMs < existing) {
      updatedTimes[levelId] = totalTimeMs;
    }
    final nextUnlocked = (levelOrder + 1).clamp(1, totalLevels);
    final newHighest =
        nextUnlocked > highestUnlockedLevel ? nextUnlocked : highestUnlockedLevel;
    return LevelProgress(
      highestUnlockedLevel: newHighest,
      bestTimesMs: Map.unmodifiable(updatedTimes),
    );
  }
}
