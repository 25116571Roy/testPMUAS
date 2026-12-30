import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/maze/level_definition.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/maze/maze_map.dart';
import 'package:pm_uas/game/maze/tile.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

void main() {
  group('MazeMap', () {
    test('checks bounds and tile access accurately', () {
      final map = MazeMap.fromAsciiRows([
        '####',
        '#S.#',
        '#.E#',
        '####',
      ]);

      expect(map.width, 4);
      expect(map.height, 4);
      expect(map.inBounds(0, 0), isTrue);
      expect(map.inBounds(3, 3), isTrue);
      expect(map.inBounds(-1, 0), isFalse);
      expect(map.inBounds(4, 2), isFalse);

      expect(map.tileAt(0, 0), TileType.wall);
      expect(map.tileAt(1, 1), TileType.spawn);
      expect(map.tileAt(2, 1), TileType.floor);
      expect(map.tileAt(2, 2), TileType.exit);
      expect(map.tileAt(99, 99), TileType.wall);

      map.setTile(2, 1, TileType.pit);
      expect(map.tileAt(2, 1), TileType.pit);
      expect(() => map.setTile(10, 10, TileType.floor), throwsRangeError);
    });
  });

  group('PitDef Grow rectangular rule & LevelLoader', () {
    test('Grow rectangular pit rule matches width==1 OR height==1', () {
      expect(const PitDef(id: 'p1', rect: MazeRect(0, 0, 1, 1)).isGrowSafe, isTrue);
      expect(const PitDef(id: 'p2', rect: MazeRect(0, 0, 1, 7)).isGrowSafe, isTrue);
      expect(const PitDef(id: 'p3', rect: MazeRect(0, 0, 7, 1)).isGrowSafe, isTrue);
      expect(const PitDef(id: 'p4', rect: MazeRect(0, 0, 2, 2)).isGrowSafe, isFalse);
      expect(const PitDef(id: 'p5', rect: MazeRect(0, 0, 2, 8)).isGrowSafe, isFalse);
      expect(const PitDef(id: 'p6', rect: MazeRect(0, 0, 7, 2)).isGrowSafe, isFalse);
    });

    test('parses startingBallType, placement pool, OR doors, and spikes', () {
      final level = LevelLoader.fromJson({
        'id': 'schema_test',
        'order': 1,
        'name': 'Schema Test',
        'startingBallType': 'grow',
        'dicePlacementPoolSize': 5,
        'allowedDiceFaces': [1, 2, 'glide', 4],
        'grid': [
          '######',
          '#S..E#',
          '######',
        ],
        'objects': [
          {
            'type': 'door',
            'id': 'D_OR',
            'x': 2,
            'y': 1,
            'w': 1,
            'h': 1,
            'props': {
              'plates': ['P1', 'P2'],
              'logic': 'or',
            },
          },
          {
            'type': 'spike',
            'id': 'SP1',
            'x': 3,
            'y': 1,
            'w': 0.5,
            'h': 0.5,
            'props': {
              'parentWallId': 'MW1',
              'offsetX': 0.25,
              'offsetY': -0.5,
            },
          },
        ],
      });

      expect(level.startingBallType, DiceEffect.grow);
      expect(level.dicePlacementPoolSize, 5);
      expect(
        level.allowedDiceFaces,
        [DiceEffect.sticky, DiceEffect.shrink, DiceEffect.glide, DiceEffect.grow],
      );
      expect(level.doors.single.logicMode, PlateLogicMode.or);
      expect(level.spikes.single.parentWallId, 'MW1');
      expect(level.spikes.single.offsetX, 0.25);
      expect(level.spikes.single.offsetY, -0.5);
    });
  });

  group('Handcrafted level JSON files', () {
    test('all expanded Stage I (01, 1B, 2A-6C) level JSON files parse cleanly', () {
      final l1 = LevelLoader.fromJsonString(
        File('assets/levels/level_1_first_loop.json').readAsStringSync(),
      );
      expect(l1.order, 1);
      expect(l1.startingBallType, DiceEffect.none);
      expect(l1.dicePlacementPoolSize, 2);
      expect(l1.plates.length, 1);
      expect(l1.doors.length, 1);
      expect(l1.tutorialHints, isNotEmpty);

      final l1b = LevelLoader.fromJsonString(
        File('assets/levels/level_1b_dice_toybox.json').readAsStringSync(),
      );
      expect(l1b.order, 2);
      expect(l1b.dicePlacementPoolSize, 6);

      final l2b = LevelLoader.fromJsonString(
        File('assets/levels/level_2b_sticky_situation.json').readAsStringSync(),
      );
      expect(l2b.order, 4);
      expect(l2b.pits.length, 1);
      expect(l2b.movingWalls.length, 2);
      expect(l2b.movingWalls.every((m) => m.attachable), isTrue);

      final l3b = LevelLoader.fromJsonString(
        File('assets/levels/level_3b_keep_rolling.json').readAsStringSync(),
      );
      expect(l3b.order, 7);
      expect(l3b.arrows.length, 4);
      expect(l3b.tripwires.length, 1);
      expect(l3b.movingWalls.length, 1);

      final l3c = LevelLoader.fromJsonString(
        File('assets/levels/level_3c_corner_slingshot.json').readAsStringSync(),
      );
      expect(l3c.plates.single.targetAction, PlateTargetAction.rotateArrow);
      expect(l3c.plates.single.durationMode, PlateDurationMode.semiPermanent);

      final l4c = LevelLoader.fromJsonString(
        File('assets/levels/level_4c_bigger_problems.json').readAsStringSync(),
      );
      expect(l4c.order, 11);
      expect(l4c.movingWalls.length, 2);
      expect(l4c.plates.single.minWeight, 2.0);
      expect(l4c.pits.length, 2);
      expect(l4c.pits.where((p) => p.isGrowSafe).length, 1);

      final l5b = LevelLoader.fromJsonString(
        File('assets/levels/level_5b_narrow_way.json').readAsStringSync(),
      );
      expect(l5b.order, 13);
      expect(l5b.plates.single.minWeight, 1.0);
      expect(l5b.tripwires.single.lowSensor, isTrue);
      expect(l5b.walls.any((w) => w.id == 'narrow_divider'), isTrue);

      final l6c = LevelLoader.fromJsonString(
        File('assets/levels/level_6c_velocity_slingshot.json').readAsStringSync(),
      );
      expect(l6c.order, 17);
      expect(l6c.arrows.length, 3);
      expect(l6c.pits.length, 1);
    });
  });
}
