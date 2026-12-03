import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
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

  group('Handcrafted level JSON files', () {
    test('all three MVP level JSON files parse cleanly', () {
      final l1 = LevelLoader.fromJsonString(
        File('assets/levels/level_1_tutorial.json').readAsStringSync(),
      );
      expect(l1.order, 1);
      expect(l1.plates.length, 1);
      expect(l1.doors.length, 1);
      expect(l1.tutorialHints, isNotEmpty);

      final l2 = LevelLoader.fromJsonString(
        File('assets/levels/level_2_attic.json').readAsStringSync(),
      );
      expect(l2.order, 2);
      expect(
        l2.diceSequence.effects,
        [DiceEffect.shrink, DiceEffect.bounce],
      );
      expect(l2.pits, isNotEmpty);
      expect(l2.diceTriggers.length, 2);

      final l3 = LevelLoader.fromJsonString(
        File('assets/levels/level_3_cellar.json').readAsStringSync(),
      );
      expect(l3.order, 3);
      expect(
        l3.diceSequence.effects,
        [
          DiceEffect.shrink,
          DiceEffect.glide,
          DiceEffect.sticky,
          DiceEffect.phase,
        ],
      );
      expect(l3.checkpoints.length, 1);
      expect(l3.movingWalls.length, 1);
      expect(l3.arrows.length, 1);
      expect(l3.tripwires.length, 2);
    });
  });
}
