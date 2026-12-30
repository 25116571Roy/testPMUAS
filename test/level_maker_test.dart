import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/app/app.dart';
import 'package:pm_uas/config/dependency_injector.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/game_state.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_definition.dart';
import 'package:pm_uas/game/maze/level_editor_ops.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/maze/level_serializer.dart';
import 'package:pm_uas/game/maze/tile.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';
import 'package:pm_uas/providers/app_state_provider.dart';
import 'package:pm_uas/repositories/custom_level_repository.dart';
import 'package:pm_uas/repositories/custom_level_repository_impl.dart';
import 'package:pm_uas/screens/level_maker_screen.dart';
import 'package:pm_uas/utils/level_file_exporter.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('LevelSerializer round-trip, legacy HTML import & validation', () {
    test('round-trips all handcrafted JSON levels in LevelCatalog preserving schema and objects', () {
      for (final entry in LevelCatalog.entries) {
        final original =
            LevelLoader.fromJsonString(File(entry.assetPath).readAsStringSync());
        final exportedStr = LevelSerializer.toPrettyJson(original);
        final decoded = jsonDecode(exportedStr) as Map<String, dynamic>;

        expect(decoded['id'], original.id);
        expect(decoded['order'], original.order);
        expect(decoded['startingBallType'], original.startingBallType.name);
        expect(decoded['dicePlacementPoolSize'], original.dicePlacementPoolSize);
        expect(decoded['grid'], isA<List<dynamic>>());
        expect(decoded['objects'], isA<List<dynamic>>());

        final reloaded = LevelLoader.fromJsonString(exportedStr);
        expect(reloaded.width, original.width);
        expect(reloaded.height, original.height);
        expect(reloaded.spawnRect.x, original.spawnRect.x);
        expect(reloaded.spawnRect.y, original.spawnRect.y);
        expect(reloaded.exitRect.x, original.exitRect.x);
        expect(reloaded.exitRect.y, original.exitRect.y);
        expect(reloaded.plates.length, original.plates.length);
        expect(reloaded.doors.length, original.doors.length);
        expect(reloaded.walls.length, original.walls.length);
        expect(reloaded.pits.length, original.pits.length);
        expect(reloaded.movingWalls.length, original.movingWalls.length);
        expect(reloaded.tripwires.length, original.tripwires.length);
        expect(reloaded.arrows.length, original.arrows.length);
        expect(reloaded.checkpoints.length, original.checkpoints.length);
        expect(reloaded.spikes.length, original.spikes.length);
      }
    });

    test('imports legacy index.html sandbox JSON and exports valid Flutter JSON', () {
      final htmlJson = jsonEncode({
        'format': 'loop-dice-maze',
        'version': 1,
        'name': 'HTML Sandbox Map',
        'width': 12,
        'height': 10,
        'cell': 40,
        'sequence': {
          'effects': ['shrink', 'bounce'],
          'loop': false,
        },
        'objects': [
          {'type': 'spawn', 'x': 1, 'y': 1, 'w': 1, 'h': 1, 'props': {}},
          {
            'type': 'wall',
            'x': 3,
            'y': 2,
            'w': 1,
            'h': 3,
            'props': {'phase': false, 'bouncy': true},
          },
          {
            'type': 'plate',
            'id': 'P1',
            'x': 2,
            'y': 4,
            'w': 1,
            'h': 1,
            'props': {'minWeight': 1},
          },
          {
            'type': 'door',
            'id': 'D1',
            'x': 5,
            'y': 4,
            'w': 1,
            'h': 1,
            'props': {
              'plates': ['P1'],
              'phase': false,
            },
          },
          {
            'type': 'trigger',
            'x': 6,
            'y': 4,
            'w': 1,
            'h': 1,
            'props': {'mode': 'sequence', 'effect': 'sticky', 'once': true},
          },
        ],
      });

      final imported = LevelLoader.fromJsonString(htmlJson);
      expect(imported.id, 'html_sandbox_map');
      expect(imported.name, 'HTML Sandbox Map');
      expect(imported.width, 12);
      expect(imported.height, 10);
      expect(imported.walls.single.bouncy, isTrue);
      expect(imported.plates.single.id, 'P1');
      expect(imported.doors.single.linkedPlateIds, ['P1']);
      expect(imported.diceTiles.single.effect, DiceEffect.sticky);
      expect(imported.diceTiles.single.triggerOnce, isTrue);

      final reExported = LevelSerializer.toJsonMap(imported);
      expect(reExported['grid'], isA<List<dynamic>>());
      expect(reExported['dicePlacementPoolSize'], 4);
    });

    test('round-trips plate durationMode/rotateArrow and moving-wall waypoints in JSON', () {
      final level = LevelSerializer.blankTemplate(width: 12, height: 10).copyWith(
        plates: const [
          PressurePlateDef(
            id: 'P_ROT',
            rect: MazeRect(2, 2, 1, 1),
            linkedTargetIds: ['A1'],
            durationMode: PlateDurationMode.permanent,
            targetAction: PlateTargetAction.rotateArrow,
            arrowRotationDelta: 180,
          ),
        ],
        arrows: const [
          ArrowTileDef(id: 'A1', rect: MazeRect(4, 2, 1, 1), angleDegrees: 0),
        ],
        movingWalls: const [
          MovingWallDef(
            id: 'MW_MULTI',
            rect: MazeRect(5, 2, 1, 1),
            toX: 7,
            toY: 2,
            speed: 1.5,
            pause: 0.25,
            strength: 1.0,
            loopMode: MovingWallLoopMode.loop,
            waypoints: [
              MovingWallWaypoint(x: 7, y: 2, speed: 2.5, pause: 0.4, strength: 2.0),
              MovingWallWaypoint(x: 7, y: 5, speed: 3.5, pause: 0.1, strength: 3.0),
            ],
          ),
        ],
      );

      final jsonStr = LevelSerializer.toPrettyJson(level);
      final reloaded = LevelLoader.fromJsonString(jsonStr);

      final p = reloaded.plates.single;
      expect(p.durationMode, PlateDurationMode.permanent);
      expect(p.targetAction, PlateTargetAction.rotateArrow);
      expect(p.arrowRotationDelta, 180);

      final mw = reloaded.movingWalls.single;
      expect(mw.loopMode, MovingWallLoopMode.loop);
      expect(mw.waypoints.length, 2);
      expect(mw.waypoints[0].speed, 2.5);
      expect(mw.waypoints[1].y, 5);
      expect(mw.waypoints[1].strength, 3.0);
    });

    test('grid tile editing, resize, and validation detect errors & warnings', () {
      var level = LevelSerializer.blankTemplate(width: 8, height: 8);
      expect(LevelSerializer.validate(level).isValid, isTrue);

      level = LevelSerializer.resizeGrid(level, 10, 12);
      expect(level.width, 10);
      expect(level.height, 12);
      expect(level.mazeMap.tileAt(0, 0), TileType.wall);
      expect(level.mazeMap.tileAt(9, 11), TileType.wall);

      level = LevelSerializer.setGridTile(level, 3, 3, TileType.wall);
      level = level.copyWith(spawnRect: const MazeRect(3, 3, 1, 1));
      final invalid = LevelSerializer.validate(level);
      expect(invalid.isValid, isFalse);
      expect(invalid.errors.any((e) => e.contains('Spawn')), isTrue);

      level = LevelSerializer.setGridTile(level, 2, 2, TileType.spawn).copyWith(
        doors: const [
          DoorDef(
            id: 'D_MISS',
            rect: MazeRect(4, 4, 1, 1),
            linkedPlateIds: ['MISSING_PLATE'],
          ),
        ],
      );
      final withWarn = LevelSerializer.validate(level);
      expect(withWarn.isValid, isTrue);
      expect(withWarn.warnings.any((w) => w.contains('MISSING_PLATE')), isTrue);
    });
  });

  group('LevelEditorOps & Playtest stepSingleFrame', () {
    test('picks smallest object, moves mwall endpoint proportionally, resizes, and erases', () {
      var level = LevelSerializer.blankTemplate(width: 10, height: 10).copyWith(
        movingWalls: const [
          MovingWallDef(
            id: 'MW1',
            rect: MazeRect(2, 2, 1, 1),
            toX: 5,
            toY: 2,
          ),
        ],
        plates: const [
          PressurePlateDef(id: 'P1', rect: MazeRect(2, 2, 2, 2)),
        ],
      );

      // Smallest area at (2.5, 2.5) is MW1 (1x1) over P1 (2x2)
      final hit = LevelEditorOps.pickObject(level, 2.5, 2.5);
      expect(hit, const SelectedObjectRef(kind: EditableObjectKind.movingWall, id: 'MW1'));

      // Moving MW1 shifts toX/toY and all waypoints by same delta
      level = LevelEditorOps.moveObject(level, hit!, 3.0, 4.0);
      expect(level.movingWalls.single.rect.x, 3.0);
      expect(level.movingWalls.single.rect.y, 4.0);
      expect(level.movingWalls.single.toX, 6.0);
      expect(level.movingWalls.single.toY, 4.0);

      // Resize P1
      const pRef = SelectedObjectRef(kind: EditableObjectKind.plate, id: 'P1');
      level = LevelEditorOps.resizeObject(level, pRef, 1.5, 0.5);
      expect(level.plates.single.rect.w, 1.5);
      expect(level.plates.single.rect.h, 0.5);

      // Erase MW1 at (3.5, 4.5)
      final erased = LevelEditorOps.eraseAt(level, 3.5, 4.5);
      expect(erased.erasedId, 'MW1');
      expect(erased.level.movingWalls, isEmpty);
    });

    test('picks overlapping waypoints with last-added priority and moves only selected waypoint', () {
      var level = LevelSerializer.blankTemplate(width: 10, height: 10).copyWith(
        movingWalls: const [
          MovingWallDef(
            id: 'MW1',
            rect: MazeRect(1, 2, 1, 1),
            toX: 4,
            toY: 2,
            waypoints: [
              MovingWallWaypoint(x: 4, y: 2, speed: 2.0, pause: 0.3, strength: 1.5),
              MovingWallWaypoint(x: 4, y: 2, speed: 3.5, pause: 0.8, strength: 2.5),
            ],
          ),
        ],
      );

      // Overlapping waypoints at (4, 2) -> pickMovingWallWaypoint returns the last-added index (1)
      final pickedIdx = LevelEditorOps.pickMovingWallWaypoint(
        level.movingWalls.single,
        4.5,
        2.5,
      );
      expect(pickedIdx, 1);

      // Moving index 1 leaves origin and waypoint 0 intact while clamping & keeping properties
      level = LevelEditorOps.moveMovingWallWaypoint(level, 'MW1', pickedIdx!, 6.0, 5.0);
      final mw = level.movingWalls.single;
      expect(mw.rect.x, 1.0);
      expect(mw.rect.y, 2.0);
      expect(mw.waypoints[0].x, 4.0);
      expect(mw.waypoints[0].y, 2.0);
      expect(mw.waypoints[1].x, 6.0);
      expect(mw.waypoints[1].y, 5.0);
      expect(mw.waypoints[1].speed, 3.5);
      expect(mw.waypoints[1].pause, 0.8);
      expect(mw.waypoints[1].strength, 2.5);

      // Now index 0 is uncovered at (4, 2) and picked cleanly; moving it syncs legacy toX/toY
      final pickedFirst = LevelEditorOps.pickMovingWallWaypoint(mw, 4.5, 2.5);
      expect(pickedFirst, 0);
      level = LevelEditorOps.moveMovingWallWaypoint(level, 'MW1', 0, 3.0, 2.0);
      expect(level.movingWalls.single.toX, 3.0);
      expect(level.movingWalls.single.toY, 2.0);
    });

    test('round-trips semiPermanent arrow rotation plate via LevelSerializer & LevelLoader', () {
      final level = LevelSerializer.blankTemplate(width: 8, height: 8).copyWith(
        arrows: const [
          ArrowTileDef(id: 'A1', rect: MazeRect(4, 2, 1, 1), angleDegrees: 0),
        ],
        plates: const [
          PressurePlateDef(
            id: 'P1',
            rect: MazeRect(2, 2, 1, 1),
            durationMode: PlateDurationMode.semiPermanent,
            targetAction: PlateTargetAction.rotateArrow,
            arrowRotationDelta: 90.0,
            linkedTargetIds: ['A1'],
          ),
        ],
      );

      final roundTripped = LevelLoader.fromJsonString(
        LevelSerializer.toPrettyJson(level),
      );
      expect(roundTripped.plates.single.durationMode, PlateDurationMode.semiPermanent);
      expect(roundTripped.plates.single.targetAction, PlateTargetAction.rotateArrow);
      expect(roundTripped.plates.single.arrowRotationDelta, 90.0);
      expect(roundTripped.plates.single.linkedTargetIds, ['A1']);
    });

    test('round-trips and enforces RunAvailability (run1Only / run2Only) in GameController', () {
      final level = LevelSerializer.blankTemplate(width: 8, height: 6).copyWith(
        walls: [
          ...LevelSerializer.blankTemplate(width: 8, height: 6).walls,
          const WallDef(
            id: 'W_R1',
            rect: MazeRect(2, 1, 1, 1),
            runAvailability: RunAvailability.run1Only,
          ),
          const WallDef(
            id: 'W_R2',
            rect: MazeRect(4, 1, 1, 1),
            runAvailability: RunAvailability.run2Only,
          ),
        ],
        pits: const [
          PitDef(
            id: 'PIT_R2',
            rect: MazeRect(3, 1, 1, 1),
            runAvailability: RunAvailability.run2Only,
          ),
        ],
      );

      final reparsed = LevelLoader.fromJsonString(
        LevelSerializer.toPrettyJson(level),
      );
      expect(
        reparsed.walls.firstWhere((w) => w.id == 'W_R1').runAvailability,
        RunAvailability.run1Only,
      );
      expect(
        reparsed.walls.firstWhere((w) => w.id == 'W_R2').runAvailability,
        RunAvailability.run2Only,
      );
      expect(reparsed.pits.single.runAvailability, RunAvailability.run2Only);

      final ctrl = GameController(level: reparsed);
      // In Run 1: W_R1 exists in solids, W_R2 & PIT_R2 do not.
      expect(ctrl.debugActiveSolids.any((s) => s.id == 'W_R1'), isTrue);
      expect(ctrl.debugActiveSolids.any((s) => s.id == 'W_R2'), isFalse);
      expect(ctrl.canPlaceDiceAt(4, 1), isTrue);
      expect(ctrl.canPlaceDiceAt(3, 1), isTrue);

      ctrl.startRun2();
      // In Run 2: W_R2 exists in solids, W_R1 does not.
      expect(ctrl.debugActiveSolids.any((s) => s.id == 'W_R1'), isFalse);
      expect(ctrl.debugActiveSolids.any((s) => s.id == 'W_R2'), isTrue);
    });

    test('round-trips authored DiceTileDef (1-6) and triggers in Run 2', () {
      var level = LevelSerializer.blankTemplate(width: 8, height: 6).copyWith(
        diceTiles: const [
          DiceTileDef(
            id: 'DICE1',
            rect: MazeRect(2, 1, 1, 1),
            effect: DiceEffect.grow,
            triggerOnce: true,
          ),
        ],
      );

      final reparsed = LevelLoader.fromJsonString(
        LevelSerializer.toPrettyJson(level),
      );
      expect(reparsed.diceTiles.single.id, 'DICE1');
      expect(reparsed.diceTiles.single.effect, DiceEffect.grow);
      expect(reparsed.diceTiles.single.triggerOnce, isTrue);

      final hit = LevelEditorOps.pickObject(reparsed, 2.5, 1.5);
      expect(
        hit,
        const SelectedObjectRef(kind: EditableObjectKind.diceTile, id: 'DICE1'),
      );

      final ctrl = GameController(level: reparsed)..startRun2();
      expect(ctrl.activeEffect, DiceEffect.none);
      ctrl.keyboardOverride = const InputVector(1, 0);
      for (var i = 0; i < 30; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.activeEffect, DiceEffect.grow);
      expect(ctrl.isAuthoredDiceConsumed('DICE1'), isTrue);

      ctrl.rewindToCheckpoint();
      expect(ctrl.activeEffect, DiceEffect.none);
      expect(ctrl.isAuthoredDiceConsumed('DICE1'), isFalse);
    });

    test('stepSingleFrame advances exactly 1 tick and pauses cleanly', () {
      final ctrl = GameController(level: LevelSerializer.blankTemplate());
      final t0 = ctrl.tick;
      ctrl.stepSingleFrame();
      expect(ctrl.tick, t0 + 1);
      expect(ctrl.status, PlayStatus.paused);
    });
  });

  group('CustomLevelRepository & LevelFileExporter', () {
    test('saves, loads, and deletes custom drafts in SharedPreferences', () async {
      SharedPreferences.setMockInitialValues({});
      final repo = CustomLevelRepositoryImpl();
      final blank = LevelSerializer.blankTemplate(
        id: 'my_custom_01',
        name: 'My Custom',
      );
      final jsonStr = LevelSerializer.toPrettyJson(blank);

      expect(
        await repo.save(
          CustomLevelDraft(
            id: blank.id,
            name: blank.name,
            updatedAtIso: '2026-12-18T12:00:00Z',
            jsonString: jsonStr,
          ),
        ),
        isTrue,
      );

      final loaded = await repo.loadAll();
      expect(loaded.length, 1);
      expect(loaded.single.id, 'my_custom_01');
      expect(LevelLoader.fromJsonString(loaded.single.jsonString).name, 'My Custom');

      expect(await repo.delete('my_custom_01'), isTrue);
      expect(await repo.loadAll(), isEmpty);
    });

    test('LevelFileExporter writes valid level JSON file to disk', () async {
      final tmpDir = await Directory.systemTemp.createTemp('ldm_export_test_');
      addTearDown(() => tmpDir.delete(recursive: true));

      final level = LevelSerializer.blankTemplate(
        id: 'exported_chamber',
        name: 'Exported Chamber',
      ).copyWith(startingBallType: DiceEffect.sticky, dicePlacementPoolSize: 3);

      final jsonStr = LevelSerializer.toPrettyJson(level);
      final result = await LevelFileExporter.saveJsonFile(
        fileName: 'exported_chamber',
        jsonContent: jsonStr,
        directoryPath: tmpDir.path,
      );

      expect(result.success, isTrue);
      expect(result.savedPath, isNotNull);
      final file = File(result.savedPath!);
      expect(file.existsSync(), isTrue);

      final reparsed = LevelLoader.fromJsonString(file.readAsStringSync());
      expect(reparsed.id, 'exported_chamber');
      expect(reparsed.startingBallType, DiceEffect.sticky);
      expect(reparsed.dicePlacementPoolSize, 3);
    });
  });

  group('LevelMakerScreen adaptive & Playtest widget tests', () {
    testWidgets('Mobile viewport (360x740) opens LevelMakerScreen, Export dialog, and Playtest debug bar',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = DependencyInjector().createAppStateProvider();
      await appState.load();

      await tester.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const LoopDiceMazeApp(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('LEVEL MAKER'));
      await tester.pumpAndSettle();

      expect(find.byType(LevelMakerScreen), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Pinch-to-zoom on mobile canvas should zoom without committing an accidental block
      final stageCenter = tester.getCenter(find.byType(CustomPaint).first);
      final g1 = await tester.startGesture(stageCenter - const Offset(15, 0), pointer: 21);
      final g2 = await tester.startGesture(stageCenter + const Offset(15, 0), pointer: 22);
      await g1.moveBy(const Offset(-30, 0));
      await g2.moveBy(const Offset(30, 0));
      await tester.pump();
      await g1.up();
      await g2.up();
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Resize width & height via Chamber Settings on mobile without Focus/TextEditingController disposal crash
      await tester.tap(find.text('SETTINGS'));
      await tester.pumpAndSettle();
      expect(find.text('CHAMBER SETTINGS'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Width (4-24)'),
        '14',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Height (4-24)'),
        '12',
      );
      await tester.tap(find.text('APPLY'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Resized chamber to 14x12'), findsOneWidget);

      // Export dialog
      await tester.tap(find.byTooltip('Export JSON'));
      await tester.pumpAndSettle();
      expect(find.text('EXPORT LEVEL JSON'), findsOneWidget);
      await tester.tap(find.text('CLOSE'));
      await tester.pumpAndSettle();

      // Launch Playtest and check sandbox debug bar
      await tester.tap(find.byTooltip('Playtest'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('COL VIZ'), findsOneWidget);
      expect(find.text('STATS'), findsOneWidget);
      expect(find.text('STEP (N)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Desktop viewport (1200x800) renders 3-column HTML-style layout with inline Inspector & JSON',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final appState = DependencyInjector().createAppStateProvider();
      await appState.load();

      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        ChangeNotifierProvider<AppStateProvider>.value(
          value: appState,
          child: const MaterialApp(home: LevelMakerScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('TOOLS'), findsOneWidget);
      expect(find.text('UNDO CHANGE'), findsOneWidget);
      expect(find.text('INSPECTOR'), findsOneWidget);
      expect(find.text('LEVEL JSON'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Place a Plate on the canvas center and verify Undo Change button enables and reverts it
      await tester.tap(find.text('Plate'));
      await tester.pumpAndSettle();
      final centerStage = tester.getCenter(find.byType(MaterialApp)) - const Offset(20, 0);
      await tester.tapAt(centerStage);
      await tester.pumpAndSettle();

      expect(find.text('UNDO CHANGE (1)'), findsOneWidget);
      expect(find.textContaining('PLATE • P1'), findsOneWidget);

      await tester.tap(find.text('UNDO CHANGE (1)'));
      await tester.pumpAndSettle();
      expect(find.text('UNDO CHANGE'), findsOneWidget);
      expect(find.textContaining('PLATE • P1'), findsNothing);

      // Place a Dice 4:GRW tile on canvas center and inspect it
      await tester.tap(find.text('Dice 4:GRW'));
      await tester.pumpAndSettle();
      await tester.tapAt(centerStage);
      await tester.pumpAndSettle();
      expect(find.textContaining('DICETILE • DICE1'), findsOneWidget);
      expect(find.textContaining('Trigger once per run'), findsOneWidget);

      // Toggle Level Maker trigger highlights between TEMPORARY and PERMANENT
      expect(find.text('HIGHLIGHTS: TEMPORARY'), findsOneWidget);
      await tester.ensureVisible(find.text('HIGHLIGHTS: TEMPORARY'));
      await tester.tap(find.text('HIGHLIGHTS: TEMPORARY'));
      await tester.pumpAndSettle();
      expect(find.text('HIGHLIGHTS: PERMANENT'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
