import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/custom_sprite_pack.dart';
import '../models/level_progress.dart';
import '../models/player_settings.dart';
import '../models/run_result.dart';
import '../repositories/custom_sprite_repository.dart';
import '../repositories/custom_sprite_repository_impl.dart';
import '../repositories/progress_repository.dart';
import '../repositories/progress_repository_impl.dart';
import '../repositories/settings_repository.dart';
import '../repositories/settings_repository_impl.dart';
import '../services/audio_manager.dart';
import '../utils/sprite_file_store.dart';

/// Global state provider using [ChangeNotifier] + `provider` (MP-PM-04 Latihan 4)
/// and Repository abstraction via Dependency Inversion (MP-PM-06).
class AppStateProvider extends ChangeNotifier {
  AppStateProvider({
    SettingsRepository? settingsRepository,
    ProgressRepository? progressRepository,
    CustomSpriteRepository? customSpriteRepository,
    AudioManager? audioManager,
  })  : _settingsRepo = settingsRepository ?? SettingsRepositoryImpl(),
        _progressRepo = progressRepository ?? ProgressRepositoryImpl(),
        _customSpriteRepo =
            customSpriteRepository ?? CustomSpriteRepositoryImpl(),
        audio = audioManager ?? AudioManager.instance;

  final SettingsRepository _settingsRepo;
  final ProgressRepository _progressRepo;
  final CustomSpriteRepository _customSpriteRepo;
  final AudioManager audio;

  PlayerSettings settings = const PlayerSettings();
  LevelProgress progress = const LevelProgress();
  CustomSpritePack customSprites = CustomSpritePack();
  int customSpriteRevision = 0;
  bool isLoaded = false;

  /// Loads persisted settings, level progress, and custom sprites from repositories.
  Future<void> load() async {
    settings = await _settingsRepo.load();
    progress = await _progressRepo.load();
    customSprites = await _customSpriteRepo.load();
    await audio.applySettings(settings);
    isLoaded = true;
    notifyListeners();
  }

  /// Updates and persists [PlayerSettings].
  Future<void> updateSettings(PlayerSettings next) async {
    settings = next;
    notifyListeners();
    audio.applySettings(next);
    await _settingsRepo.save(next);
  }

  /// Assigns a cropped local PNG file to [assetPath] and deletes any previous file for that slot.
  Future<void> setCustomSprite(String assetPath, String localFilePath) async {
    final prevPath = customSprites.customFileFor(assetPath);
    customSprites = customSprites.withSlot(assetPath, localFilePath).withEnabled(true);
    customSpriteRevision++;
    notifyListeners();
    await _customSpriteRepo.save(customSprites);
    if (prevPath != null && prevPath != localFilePath) {
      await SpriteFileStore.deleteIfExists(prevPath);
    }
  }

  /// Reverts a single sprite slot [assetPath] back to the built-in original sprite.
  Future<void> clearCustomSprite(String assetPath) async {
    final prevPath = customSprites.customFileFor(assetPath);
    if (prevPath == null) return;
    customSprites = customSprites.withoutSlot(assetPath);
    customSpriteRevision++;
    notifyListeners();
    await _customSpriteRepo.save(customSprites);
    await SpriteFileStore.deleteIfExists(prevPath);
  }

  /// Toggles whether saved custom sprites are active in gameplay and Level Maker.
  Future<void> toggleCustomSpritesEnabled(bool enabled) async {
    customSprites = customSprites.withEnabled(enabled);
    customSpriteRevision++;
    notifyListeners();
    await _customSpriteRepo.save(customSprites);
  }

  /// Reverts all sprite slots back to original assets and cleans up saved custom files.
  Future<void> resetAllCustomSprites() async {
    final oldPaths = List<String>.from(customSprites.customPaths.values);
    customSprites = CustomSpritePack(enabled: true);
    customSpriteRevision++;
    notifyListeners();
    await _customSpriteRepo.clear();
    for (final path in oldPaths) {
      await SpriteFileStore.deleteIfExists(path);
    }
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
