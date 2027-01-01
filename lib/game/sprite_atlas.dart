import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import '../utils/app_logger.dart';
import '../utils/sprite_file_store.dart';
import 'mechanics/dice_effect.dart';

/// Canonical asset paths for all PNG sprites under `assets/sprite/`.
abstract class SpriteAssetPaths {
  // UI & Menu
  static const String uiMenuBg = 'assets/sprite/ui/menu_bg.png';
  static const String uiGameLogo = 'assets/sprite/ui/game_logo.png';
  static const String uiDiceSleep = 'assets/sprite/ui/dice_sleep.png';
  static const String uiDiceSticky = 'assets/sprite/ui/dice_1_sticky.png';
  static const String uiDiceGlide = 'assets/sprite/ui/dice_2_glide.png';
  static const String uiDiceShrink = 'assets/sprite/ui/dice_3_shrink.png';
  static const String uiDiceGrow = 'assets/sprite/ui/dice_4_grow.png';
  static const String uiDiceBounce = 'assets/sprite/ui/dice_5_bounce.png';
  static const String uiDicePhase = 'assets/sprite/ui/dice_6_phase.png';

  // Actors
  static const String actorBallNormal = 'assets/sprite/actors/ball_normal.png';
  static const String actorBallSticky = 'assets/sprite/actors/ball_sticky.png';
  static const String actorBallGlide = 'assets/sprite/actors/ball_glide.png';
  static const String actorBallShrink = 'assets/sprite/actors/ball_shrink.png';
  static const String actorBallGrow = 'assets/sprite/actors/ball_grow.png';
  static const String actorBallBounce = 'assets/sprite/actors/ball_bounce.png';
  static const String actorBallPhase = 'assets/sprite/actors/ball_phase.png';
  static const String actorGhost = 'assets/sprite/actors/ghost.png';

  // Tiles & Objects
  static const String tileFloorA = 'assets/sprite/tiles/floor_a.png';
  static const String tileFloorB = 'assets/sprite/tiles/floor_b.png';
  static const String tileWall = 'assets/sprite/tiles/wall.png';
  static const String tileBarrierPhase = 'assets/sprite/tiles/barrier_phase.png';
  static const String tilePit = 'assets/sprite/tiles/pit.png';
  static const String tileSpawn = 'assets/sprite/tiles/spawn.png';
  static const String tileExit = 'assets/sprite/tiles/exit.png';
  static const String tilePlateIdle = 'assets/sprite/tiles/plate_idle.png';
  static const String tilePlatePressed = 'assets/sprite/tiles/plate_pressed.png';
  static const String tilePlateHeavy = 'assets/sprite/tiles/plate_heavy.png';
  static const String tileDoorClosed = 'assets/sprite/tiles/door_closed.png';
  static const String tileDoorOpen = 'assets/sprite/tiles/door_open.png';
  static const String tileMovingWall = 'assets/sprite/tiles/moving_wall.png';
  static const String tileArrowRight = 'assets/sprite/tiles/arrow_right.png';
  static const String tileCheckpointIdle = 'assets/sprite/tiles/checkpoint_idle.png';
  static const String tileCheckpointActive = 'assets/sprite/tiles/checkpoint_active.png';
  static const String tileDiceTrigger = 'assets/sprite/tiles/dice_trigger.png';
  static const String tileTripwire = 'assets/sprite/tiles/tripwire.png';
  static const String tileTripwireLow = 'assets/sprite/tiles/tripwire_low.png';

  /// Maps a [DiceEffect] to its corresponding die face PNG sprite path.
  static String diceFacePath(DiceEffect effect) => switch (effect) {
        DiceEffect.none => uiDiceSleep,
        DiceEffect.sticky => uiDiceSticky,
        DiceEffect.glide => uiDiceGlide,
        DiceEffect.shrink => uiDiceShrink,
        DiceEffect.grow => uiDiceGrow,
        DiceEffect.bounce => uiDiceBounce,
        DiceEffect.phase => uiDicePhase,
      };

  /// Maps a [DiceEffect] to its player ball PNG sprite path.
  static String ballSpritePath(DiceEffect effect) => switch (effect) {
        DiceEffect.none => actorBallNormal,
        DiceEffect.sticky => actorBallSticky,
        DiceEffect.glide => actorBallGlide,
        DiceEffect.shrink => actorBallShrink,
        DiceEffect.grow => actorBallGrow,
        DiceEffect.bounce => actorBallBounce,
        DiceEffect.phase => actorBallPhase,
      };

  /// Canvas game-world sprites preloaded by [SpriteAtlas.loadAll].
  static const List<String> gameCanvasPaths = [
    actorBallNormal,
    actorBallSticky,
    actorBallGlide,
    actorBallShrink,
    actorBallGrow,
    actorBallBounce,
    actorBallPhase,
    actorGhost,
    tileFloorA,
    tileFloorB,
    tileWall,
    tileBarrierPhase,
    tilePit,
    tileSpawn,
    tileExit,
    tilePlateIdle,
    tilePlatePressed,
    tilePlateHeavy,
    tileDoorClosed,
    tileDoorOpen,
    tileMovingWall,
    tileArrowRight,
    tileCheckpointIdle,
    tileCheckpointActive,
    tileDiceTrigger,
    tileTripwire,
    tileTripwireLow,
  ];

  /// Full list of all UI, actor, and tile PNG sprite assets in the project.
  static const List<String> allPaths = [
    uiMenuBg,
    uiGameLogo,
    uiDiceSleep,
    uiDiceSticky,
    uiDiceGlide,
    uiDiceShrink,
    uiDiceGrow,
    uiDiceBounce,
    uiDicePhase,
    ...gameCanvasPaths,
  ];
}

/// Decoded GPU-backed `dart:ui` images used by [GameRenderer].
/// Any missing asset stays absent so [GameRenderer] falls back to Canvas shapes.
class SpriteAtlas {
  SpriteAtlas._(this._images, [Set<String> customKeys = const {}])
      : _customKeys = Set.unmodifiable(customKeys);

  final Map<String, ui.Image> _images;
  final Set<String> _customKeys;
  bool _disposed = false;

  /// Number of PNG sprites currently loaded into memory.
  int get loadedCount => _images.length;

  /// Returns whether no sprites were loaded (triggers pure Canvas fallback).
  bool get isEmpty => _images.isEmpty;

  /// Returns whether [path] is currently overridden by a user custom sprite.
  bool isCustom(String path) => !_disposed && _customKeys.contains(path);

  /// Returns whether the active ball sprite for [effect] is a custom user override.
  bool isBallCustom(DiceEffect effect) =>
      isCustom(SpriteAssetPaths.ballSpritePath(effect));

  /// Looks up a decoded sprite by asset path, or `null` if unavailable.
  ui.Image? operator [](String path) => _disposed ? null : _images[path];

  /// Looks up the active ball sprite for [effect].
  ui.Image? ballFor(DiceEffect effect) => this[SpriteAssetPaths.ballSpritePath(effect)];

  /// Preloads all in-game canvas PNG sprites from [bundle] (defaults to [rootBundle]),
  /// applying any file-backed overrides in [customPaths] first with automatic fallback.
  static Future<SpriteAtlas> loadAll({
    AssetBundle? bundle,
    Map<String, String> customPaths = const {},
  }) async {
    final source = bundle ?? rootBundle;
    final loaded = <String, ui.Image>{};
    final customKeys = <String>{};

    await Future.wait(
      SpriteAssetPaths.gameCanvasPaths.map((path) async {
        final customFile = customPaths[path];
        if (customFile != null && customFile.isNotEmpty) {
          try {
            final customBytes = await SpriteFileStore.readBytes(customFile);
            if (customBytes != null && customBytes.isNotEmpty) {
              loaded[path] = await _decodePng(customBytes);
              customKeys.add(path);
              return;
            }
          } catch (err) {
            AppLogger.warning(
              'SpriteAtlas',
              'Custom sprite fallback for "$path": $err',
            );
          }
        }
        try {
          final data = await source.load(path);
          final image = await _decodePng(data.buffer.asUint8List());
          loaded[path] = image;
        } catch (err) {
          AppLogger.warning('SpriteAtlas', 'Fallback to Canvas for "$path": $err');
        }
      }),
    );

    AppLogger.info(
      'SpriteAtlas',
      'Loaded ${loaded.length}/${SpriteAssetPaths.gameCanvasPaths.length} canvas PNG sprites (${customKeys.length} custom)',
    );
    return SpriteAtlas._(loaded, customKeys);
  }

  static Future<ui.Image> _decodePng(Uint8List bytes) {
    final completer = Completer<ui.Image>();
    ui.decodeImageFromList(bytes, completer.complete);
    return completer.future;
  }

  /// Releases decoded image handles held by this atlas.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    for (final img in _images.values) {
      img.dispose();
    }
    _images.clear();
  }
}
