import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/game_renderer.dart';
import 'package:pm_uas/game/input/joystick_input.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';
import 'package:pm_uas/game/sprite_atlas.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const expectedDimensions = <String, (int, int)>{
    SpriteAssetPaths.uiMenuBg: (180, 320),
    SpriteAssetPaths.uiGameLogo: (256, 64),
    SpriteAssetPaths.uiDiceSleep: (32, 32),
    SpriteAssetPaths.uiDiceSticky: (32, 32),
    SpriteAssetPaths.uiDiceGlide: (32, 32),
    SpriteAssetPaths.uiDiceShrink: (32, 32),
    SpriteAssetPaths.uiDiceGrow: (32, 32),
    SpriteAssetPaths.uiDiceBounce: (32, 32),
    SpriteAssetPaths.uiDicePhase: (32, 32),
    SpriteAssetPaths.actorBallNormal: (32, 32),
    SpriteAssetPaths.actorBallSticky: (32, 32),
    SpriteAssetPaths.actorBallGlide: (32, 32),
    SpriteAssetPaths.actorBallShrink: (16, 16),
    SpriteAssetPaths.actorBallGrow: (48, 48),
    SpriteAssetPaths.actorBallBounce: (32, 32),
    SpriteAssetPaths.actorBallPhase: (32, 32),
    SpriteAssetPaths.actorGhost: (32, 32),
    SpriteAssetPaths.tileFloorA: (32, 32),
    SpriteAssetPaths.tileFloorB: (32, 32),
    SpriteAssetPaths.tileWall: (32, 32),
    SpriteAssetPaths.tileBarrierPhase: (32, 32),
    SpriteAssetPaths.tilePit: (32, 32),
    SpriteAssetPaths.tileSpawn: (32, 32),
    SpriteAssetPaths.tileExit: (32, 32),
    SpriteAssetPaths.tilePlateIdle: (32, 32),
    SpriteAssetPaths.tilePlatePressed: (32, 32),
    SpriteAssetPaths.tilePlateHeavy: (32, 32),
    SpriteAssetPaths.tileDoorClosed: (32, 32),
    SpriteAssetPaths.tileDoorOpen: (32, 32),
    SpriteAssetPaths.tileMovingWall: (48, 26),
    SpriteAssetPaths.tileArrowRight: (32, 32),
    SpriteAssetPaths.tileCheckpointIdle: (32, 32),
    SpriteAssetPaths.tileCheckpointActive: (32, 32),
    SpriteAssetPaths.tileDiceTrigger: (32, 32),
    SpriteAssetPaths.tileTripwire: (32, 8),
    SpriteAssetPaths.tileTripwireLow: (32, 8),
  };

  group('PNG Sprite Pipeline', () {
    test('every sprite path exists as a valid PNG with exact pixel size', () {
      expect(expectedDimensions.length, SpriteAssetPaths.allPaths.length);
      for (final path in SpriteAssetPaths.allPaths) {
        final file = File(path);
        expect(file.existsSync(), isTrue, reason: 'Missing sprite file: $path');
        final bytes = file.readAsBytesSync();
        expect(bytes.length, greaterThan(24));
        // PNG signature + IHDR width/height bytes 16..24
        expect(bytes.sublist(0, 8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final data = ByteData.sublistView(bytes);
        final w = data.getUint32(16);
        final h = data.getUint32(20);
        expect((w, h), expectedDimensions[path], reason: 'Size mismatch: $path');
      }
    });

    test('SpriteAtlas.loadAll loads all canvas PNGs and disposes cleanly', () async {
      final atlas = await SpriteAtlas.loadAll();
      expect(atlas.isEmpty, isFalse);
      expect(atlas.loadedCount, SpriteAssetPaths.gameCanvasPaths.length);
      expect(atlas.ballFor(DiceEffect.grow)?.width, 48);
      expect(atlas.ballFor(DiceEffect.shrink)?.width, 16);
      expect(atlas[SpriteAssetPaths.tileMovingWall]?.height, 26);

      atlas.dispose();
      expect(atlas.isEmpty, isTrue);
      expect(atlas[SpriteAssetPaths.actorBallNormal], isNull);
    });

    test('GameRenderer paints cleanly with PNG atlas and with null fallback', () async {
      final level = await LevelCatalog.loadLevel(LevelCatalog.entries[2]);
      final input = JoystickInput();
      final controller = GameController(level: level, inputController: input);
      final atlas = await SpriteAtlas.loadAll();

      void paintWith(SpriteAtlas? sprites) {
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        final renderer = GameRenderer(controller: controller, sprites: sprites);
        renderer.paint(canvas, const ui.Size(400, 600));
        final pic = recorder.endRecording();
        pic.dispose();
      }

      // Fallback Canvas path
      paintWith(null);
      // PNG sprite path in Run 1
      paintWith(atlas);

      // Step simulation briefly and verify Run 2 + Ghost + Dice rendering too
      for (var i = 0; i < 10; i++) {
        controller.update(1 / 60);
      }
      controller.startRun2();
      for (var i = 0; i < 5; i++) {
        controller.update(1 / 60);
      }
      paintWith(atlas);

      atlas.dispose();
      controller.dispose();
      input.dispose();
    });
  });
}
