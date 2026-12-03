import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/level_progress.dart';
import '../models/player_settings.dart';
import '../models/run_result.dart';
import '../repositories/progress_repository.dart';
import '../repositories/progress_repository_impl.dart';
import '../repositories/settings_repository.dart';
import '../repositories/settings_repository_impl.dart';

/// Global state provider using [ChangeNotifier] + `provider` (MP-PM-04 Latihan 4)
/// and Repository abstraction via Dependency Inversion (MP-PM-06).
class AppStateProvider extends ChangeNotifier {
  AppStateProvider({
    SettingsRepository? settingsRepository,
    ProgressRepository? progressRepository,
  })  : _settingsRepo = settingsRepository ?? SettingsRepositoryImpl(),
        _progressRepo = progressRepository ?? ProgressRepositoryImpl();

  final SettingsRepository _settingsRepo;
  final ProgressRepository _progressRepo;

  PlayerSettings settings = const PlayerSettings();
  LevelProgress progress = const LevelProgress();
  bool isLoaded = false;

  /// Loads persisted settings and level progress from repositories.
  Future<void> load() async {
    settings = await _settingsRepo.load();
    progress = await _progressRepo.load();
    isLoaded = true;
    notifyListeners();
  }

  /// Updates and persists [PlayerSettings].
  Future<void> updateSettings(PlayerSettings next) async {
    settings = next;
    notifyListeners();
    await _settingsRepo.save(next);
  }

  /// Records completion of a two-run chamber and persists unlocked/best time state.
  Future<RunResult> recordLevelCompletion({
    required String levelId,
    required int levelOrder,
    required String levelName,
    required double run1TimeSeconds,
    required double run2TimeSeconds,
    required double penaltySeconds,
    required int falls,
    required int rewinds,
    required int ghostTouches,
  }) async {
    final prevBest = progress.bestTimeFor(levelId);
    final totalSeconds = run1TimeSeconds + run2TimeSeconds + penaltySeconds;
    final totalMs = (totalSeconds * 1000).round();
    final isNewRecord = prevBest == null || totalMs < prevBest;

    progress = progress.recordCompletion(
      levelId: levelId,
      levelOrder: levelOrder,
      totalTimeMs: totalMs,
      totalLevels: AppConfig.totalLevels,
    );
    notifyListeners();
    await _progressRepo.save(progress);

    return RunResult(
      levelId: levelId,
      levelOrder: levelOrder,
      levelName: levelName,
      run1TimeSeconds: run1TimeSeconds,
      run2TimeSeconds: run2TimeSeconds,
      penaltySeconds: penaltySeconds,
      falls: falls,
      rewinds: rewinds,
      ghostTouches: ghostTouches,
      isNewRecord: isNewRecord,
      previousBestMs: prevBest,
    );
  }

  /// Resets level progression back to Chamber 01.
  Future<void> resetProgress() async {
    progress = const LevelProgress();
    notifyListeners();
    await _progressRepo.reset();
  }
}
