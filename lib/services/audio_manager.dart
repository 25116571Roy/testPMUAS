import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/player_settings.dart';
import '../utils/app_logger.dart';
import 'audio_env_stub.dart' if (dart.library.io) 'audio_env_io.dart' as audio_env;

/// Background music tracks shipped in `assets/audio/`.
enum BgmTrack {
  none,
  mainMenu,
  run1,
  run2;

  /// Asset path relative to `assets/` for [AssetSource].
  String? get relativeAssetPath => switch (this) {
        BgmTrack.none => null,
        BgmTrack.mainMenu => 'audio/bgm_main_menu.ogg',
        BgmTrack.run1 => 'audio/bgm_run1.ogg',
        BgmTrack.run2 => 'audio/bgm_run2.ogg',
      };
}

/// Centralized mapping of BGM and extensible SFX `.ogg` files under `assets/audio/`.
///
/// Drop additional `.ogg` files into `assets/audio/` using these exact filenames and
/// [AudioManager] will pick them up automatically on next startup.
class AudioAssets {
  AudioAssets._();

  static const Map<String, String> sfxAssetMap = {
    'victory': 'audio/win.ogg',
    'exit': 'audio/sfx_exit.ogg',
    'dice': 'audio/sfx_dice.ogg',
    'dice_place': 'audio/sfx_dice_place.ogg',
    'dice_undo': 'audio/sfx_dice_undo.ogg',
    'door': 'audio/sfx_door.ogg',
    'plate': 'audio/sfx_plate.ogg',
    'bounce': 'audio/sfx_bounce.ogg',
    'hazard': 'audio/sfx_hazard.ogg',
    'ghost_touch': 'audio/sfx_ghost_touch.ogg',
    'checkpoint': 'audio/sfx_checkpoint.ogg',
    'rewind': 'audio/sfx_rewind.ogg',
    'invalid': 'audio/sfx_invalid.ogg',
    'ui_click': 'audio/sfx_ui_click.ogg',
  };

  static String? sfxPathFor(String eventKey) => sfxAssetMap[eventKey];
}

/// Abstraction over platform audio playback so [AudioManager] is unit-testable.
abstract class AudioBackend {
  Future<void> playBgm(String relativeAssetPath, double volume);
  Future<void> setBgmVolume(double volume);
  Future<void> pauseBgm();
  Future<void> resumeBgm();
  Future<void> stopBgm();
  Future<void> playSfx(String relativeAssetPath, double volume);
  Future<void> dispose();
}

/// `audioplayers`-backed implementation using one looping BGM player + round-robin SFX pool.
class AudioplayersBackend implements AudioBackend {
  AudioplayersBackend({this.sfxPoolSize = 4});

  final int sfxPoolSize;
  AudioPlayer? _bgmPlayer;
  final List<AudioPlayer> _sfxPool = [];
  int _sfxCursor = 0;
  bool _disposed = false;
  bool _unavailable = false;

  bool get _isDisabled =>
      _disposed || _unavailable || audio_env.isFlutterTestEnvironment;

  AudioPlayer _ensureBgmPlayer() {
    return _bgmPlayer ??= AudioPlayer(playerId: 'ldm_bgm');
  }

  AudioPlayer _nextSfxPlayer() {
    if (_sfxPool.length < sfxPoolSize) {
      final player = AudioPlayer(playerId: 'ldm_sfx_${_sfxPool.length}');
      _sfxPool.add(player);
      return player;
    }
    final player = _sfxPool[_sfxCursor % _sfxPool.length];
    _sfxCursor = (_sfxCursor + 1) % _sfxPool.length;
    return player;
  }

  @override
  Future<void> playBgm(String relativeAssetPath, double volume) async {
    if (_isDisabled) return;
    try {
      final player = _ensureBgmPlayer();
      await player.setReleaseMode(ReleaseMode.loop);
      await player.setVolume(volume.clamp(0.0, 1.0));
      await player.play(AssetSource(relativeAssetPath));
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> setBgmVolume(double volume) async {
    if (_isDisabled || _bgmPlayer == null) return;
    try {
      await _bgmPlayer!.setVolume(volume.clamp(0.0, 1.0));
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> pauseBgm() async {
    if (_isDisabled || _bgmPlayer == null) return;
    try {
      await _bgmPlayer!.pause();
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> resumeBgm() async {
    if (_isDisabled || _bgmPlayer == null) return;
    try {
      await _bgmPlayer!.resume();
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> stopBgm() async {
    if (_isDisabled || _bgmPlayer == null) return;
    try {
      await _bgmPlayer!.stop();
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> playSfx(String relativeAssetPath, double volume) async {
    if (_isDisabled) return;
    try {
      final player = _nextSfxPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(volume.clamp(0.0, 1.0));
      await player.play(AssetSource(relativeAssetPath));
    } on MissingPluginException {
      _unavailable = true;
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    if (_unavailable || audio_env.isFlutterTestEnvironment) {
      _bgmPlayer = null;
      _sfxPool.clear();
      return;
    }
    await _bgmPlayer?.dispose();
    _bgmPlayer = null;
    for (final p in _sfxPool) {
      await p.dispose();
    }
    _sfxPool.clear();
  }
}

/// Manages looping `.ogg` background music and extensible sound effects.
class AudioManager {
  AudioManager({
    AudioBackend? backend,
    Future<Set<String>> Function()? loadAvailableAssets,
  })  : _backend = backend ?? AudioplayersBackend(),
        _loadAvailableAssets = loadAvailableAssets ?? _defaultLoadAvailableAssets;

  static final AudioManager instance = AudioManager();

  static const double _pausedDuckScale = 0.28;

  final AudioBackend _backend;
  final Future<Set<String>> Function() _loadAvailableAssets;

  Set<String> _availableAssets = <String>{};
  bool _initialized = false;
  Future<void>? _initFuture;

  BgmTrack _desiredTrack = BgmTrack.none;
  BgmTrack? _loadedTrack;
  bool _bgmPausedByLifecycle = false;
  bool _bgmDuckedByGamePause = false;

  bool _bgmEnabled = true;
  bool _sfxEnabled = true;
  double _bgmVolume = PlayerSettings().bgmVolume;
  double _sfxVolume = PlayerSettings().sfxVolume;

  BgmTrack get desiredTrack => _desiredTrack;
  bool get bgmEnabled => _bgmEnabled;
  bool get sfxEnabled => _sfxEnabled;
  double get bgmVolume => _bgmVolume;
  double get sfxVolume => _sfxVolume;
  bool get isGamePausedDuck => _bgmDuckedByGamePause;

  double get effectiveBgmVolume =>
      _bgmEnabled ? (_bgmVolume * (_bgmDuckedByGamePause ? _pausedDuckScale : 1.0)).clamp(0.0, 1.0) : 0.0;

  static Future<Set<String>> _defaultLoadAvailableAssets() async {
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      return manifest
          .listAssets()
          .where((key) => key.startsWith('assets/audio/'))
          .toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Discovers bundled `.ogg` files once so optional SFX slots never fail loudly.
  Future<void> ensureInitialized() {
    if (_initialized) return Future<void>.value();
    return _initFuture ??= () async {
      _availableAssets = await _loadAvailableAssets();
      _initialized = true;
      AppLogger.info(
        'AudioManager',
        'Indexed ${_availableAssets.length} audio assets',
      );
    }();
  }

  bool _hasAsset(String relativePath) {
    if (_availableAssets.isEmpty) return true;
    return _availableAssets.contains('assets/$relativePath');
  }

  /// Synchronizes BGM and SFX toggles/volumes from [PlayerSettings].
  Future<void> applySettings(PlayerSettings settings) async {
    final prevEnabled = _bgmEnabled;
    _bgmEnabled = settings.bgmEnabled;
    _sfxEnabled = settings.soundEnabled;
    _bgmVolume = settings.bgmVolume.clamp(0.0, 1.0);
    _sfxVolume = settings.sfxVolume.clamp(0.0, 1.0);

    try {
      if (!_bgmEnabled) {
        if (prevEnabled) {
          await _backend.pauseBgm();
        }
        return;
      }

      if (_desiredTrack == BgmTrack.none) {
        return;
      }

      if (_bgmPausedByLifecycle) {
        await _backend.setBgmVolume(effectiveBgmVolume);
        return;
      }

      if (!prevEnabled) {
        if (_loadedTrack == _desiredTrack) {
          await _backend.setBgmVolume(effectiveBgmVolume);
          await _backend.resumeBgm();
        } else {
          await _startTrack(_desiredTrack);
        }
      } else {
        await _backend.setBgmVolume(effectiveBgmVolume);
      }
    } catch (e) {
      AppLogger.warning('AudioManager', 'applySettings error: $e');
    }
  }

  /// Transitions seamlessly to [track] without restarting if already active.
  Future<void> setBgmTrack(BgmTrack track) async {
    await ensureInitialized();
    if (_desiredTrack == track &&
        (track == BgmTrack.none || _loadedTrack == track)) {
      return;
    }
    _desiredTrack = track;

    try {
      if (track == BgmTrack.none) {
        _loadedTrack = null;
        await _backend.stopBgm();
        return;
      }

      if (!_bgmEnabled || _bgmPausedByLifecycle) {
        return;
      }

      await _startTrack(track);
    } catch (e) {
      AppLogger.warning('AudioManager', 'setBgmTrack($track) error: $e');
    }
  }

  Future<void> _startTrack(BgmTrack track) async {
    final relPath = track.relativeAssetPath;
    if (relPath == null || !_hasAsset(relPath)) return;
    _loadedTrack = track;
    await _backend.playBgm(relPath, effectiveBgmVolume);
  }

  /// Ducks BGM while the in-game Pause overlay / Run 1 prompt is shown so settings tweaks are audible.
  Future<void> setGamePaused(bool paused) async {
    if (_bgmDuckedByGamePause == paused) return;
    _bgmDuckedByGamePause = paused;
    try {
      if (_bgmEnabled &&
          !_bgmPausedByLifecycle &&
          _desiredTrack != BgmTrack.none) {
        await _backend.setBgmVolume(effectiveBgmVolume);
      }
    } catch (e) {
      AppLogger.warning('AudioManager', 'setGamePaused error: $e');
    }
  }

  /// Pauses/resumes BGM when the app enters/exits background.
  Future<void> setLifecycleActive(bool active) async {
    final pausedByLifecycle = !active;
    if (_bgmPausedByLifecycle == pausedByLifecycle) return;
    _bgmPausedByLifecycle = pausedByLifecycle;
    try {
      if (pausedByLifecycle) {
        await _backend.pauseBgm();
      } else if (_bgmEnabled && _desiredTrack != BgmTrack.none) {
        if (_loadedTrack == _desiredTrack) {
          await _backend.setBgmVolume(effectiveBgmVolume);
          await _backend.resumeBgm();
        } else {
          await _startTrack(_desiredTrack);
        }
      }
    } catch (e) {
      AppLogger.warning('AudioManager', 'setLifecycleActive error: $e');
    }
  }

  /// Plays an SFX mapped from [eventKey] (no-op if disabled or asset not yet populated).
  Future<void> playSfx(String eventKey) async {
    if (!_sfxEnabled || _sfxVolume <= 0.0) return;
    await ensureInitialized();
    final relPath = AudioAssets.sfxPathFor(eventKey);
    if (relPath == null) return;

    if (!_hasAsset(relPath)) {
      if (eventKey == 'exit' && !kIsWeb) {
        try {
          await SystemSound.play(SystemSoundType.click);
        } catch (_) {}
      }
      return;
    }

    try {
      await _backend.playSfx(relPath, _sfxVolume);
    } catch (e) {
      AppLogger.warning('AudioManager', 'playSfx($eventKey) error: $e');
    }
  }

  Future<void> dispose() => _backend.dispose();
}
