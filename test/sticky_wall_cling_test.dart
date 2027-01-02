import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_definition.dart';
import 'package:pm_uas/game/maze/maze_map.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

class _StubInput implements InputController {
  @override
  InputVector get currentInput => InputVector.zero;

  @override
  void dispose() {}
}

LevelDefinition _makeStickyPitRoom({
  List<WallDef> walls = const [],
  List<DoorDef> doors = const [],
  List<MovingWallDef> movingWalls = const [],
  List<PitDef> pits = const [],
}) {
  return LevelDefinition(
    id: 'test_sticky_cling',
    order: 98,
    name: 'Sticky Cling Test',
    subtitle: 'Wall cling, movement over pit, margin & coyote grace',
    mazeMap: MazeMap.fromAsciiRows(const [
      '############',
      '#S.........#',
      '#..........#',
      '#..........#',
      '#..........#',
      '#..........#',
      '#.........E#',
      '############',
    ]),
    spawnRect: const MazeRect(1, 1, 1, 1),
    exitRect: const MazeRect(10, 6, 1, 1),
    walls: walls,
    pits: pits,
    plates: const [],
    doors: doors,
    movingWalls: movingWalls,
    spikes: const [],
    tripwires: const [],
    arrows: const [],
    checkpoints: const [],
    startingBallType: DiceEffect.sticky,
    dicePlacementPoolSize: 0,
  );
}

void main() {
  group('Sticky ball wall-cling, movement over pit, grab margin & coyote grace', () {
    test('stays stuck while moving wall pauses over pit and allows moving around wall safely', () {
      final level = _makeStickyPitRoom(
        pits: const [
          PitDef(id: 'pit_big', rect: MazeRect(2, 2, 7, 4)),
        ],
        movingWalls: const [
          MovingWallDef(
            id: 'MW1',
            rect: MazeRect(4, 3, 1, 1),
            toX: 6,
            toY: 3,
            speed: 2.0,
            pause: 1.0,
            attachable: true,
          ),
        ],
      );
      final ctrl = GameController(level: level, inputController: _StubInput())
        ..startRun2();

      // Advance so MW1 reaches (6, 3) and pauses at endpoint
      for (var i = 0; i < 65; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.movingWallStates['MW1']!.isPausedAtEndpoint, isTrue);

      // Position Sticky on the bottom side of paused MW1 directly over pit_big
      ctrl.ball.x = 6.5;
      ctrl.ball.y = 4.28;
      ctrl.stepTick();
      expect(ctrl.ball.isAttached, isTrue);
      expect(ctrl.ball.attachedWallId, 'MW1');
      expect(ctrl.falls, 0);

      // Wait while paused over pit with neutral input -> stays stuck & pit-immune
      for (var i = 0; i < 30; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      expect(ctrl.ball.isAttached, isTrue);

      // Move left along bottom face of MW1 while over pit_big -> moves AND stays pit-immune!
      final startX = ctrl.ball.x;
      ctrl.keyboardOverride = const InputVector(-1, 0);
      for (var i = 0; i < 12; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      expect(ctrl.ball.isAttached, isTrue);
      expect(ctrl.ball.x, lessThan(startX - 0.1));
    });

    test('clings to static walls and closed doors over a pit within extra grab margin', () {
      final level = _makeStickyPitRoom(
        pits: const [
          PitDef(id: 'pit_edge', rect: MazeRect(1, 2, 8, 4)),
        ],
        walls: const [
          WallDef(id: 'pillar', rect: MazeRect(4, 2, 1, 1)),
        ],
        doors: const [
          DoorDef(id: 'closed_door', rect: MazeRect(6, 2, 1, 1)),
        ],
      );
      final ctrl = GameController(level: level, inputController: _StubInput())
        ..startRun2();

      // Within extra grab margin (radius=0.275, stickyGrabMargin=0.16 => ~0.10 gap sticks!)
      ctrl.ball.x = 4.5;
      ctrl.ball.y = 3.0 + ctrl.ball.radius + 0.10;
      ctrl.stepTick();
      expect(ctrl.ball.isAttached, isTrue);
      expect(ctrl.ball.attachedWallId, 'pillar');
      expect(ctrl.falls, 0);

      // Closed door also lets Sticky cling and slide along it over the pit
      ctrl.ball.x = 6.5;
      ctrl.ball.y = 3.0 + ctrl.ball.radius + 0.05;
      ctrl.stepTick();
      expect(ctrl.ball.isAttached, isTrue);
      expect(ctrl.ball.attachedWallId, 'closed_door');
      expect(ctrl.falls, 0);

      ctrl.keyboardOverride = const InputVector(1, 0);
      final x0 = ctrl.ball.x;
      for (var i = 0; i < 8; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      expect(ctrl.ball.x, greaterThan(x0));
    });

    test('grants Celeste coyote grace across pit gaps between moving walls then falls if open too long', () {
      final level = _makeStickyPitRoom(
        pits: const [
          PitDef(id: 'pit_gap', rect: MazeRect(2, 2, 8, 4)),
        ],
        movingWalls: const [
          MovingWallDef(
            id: 'MW_A',
            rect: MazeRect(3, 3, 1, 1),
            toX: 3,
            toY: 3,
            speed: 0.0,
            attachable: true,
          ),
          MovingWallDef(
            id: 'MW_B',
            rect: MazeRect(5.05, 3, 1, 1),
            toX: 5.05,
            toY: 3,
            speed: 0.0,
            attachable: true,
          ),
        ],
      );
      final ctrl = GameController(level: level, inputController: _StubInput())
        ..startRun2();

      // Start stuck to MW_A right side (MW_A right=4.0, MW_B left=5.05 -> 1.05 tile gap > 2*(0.275+0.16))
      ctrl.ball.x = 4.0 + ctrl.ball.radius;
      ctrl.ball.y = 3.5;
      ctrl.stepTick();
      expect(ctrl.ball.attachedWallId, 'MW_A');
      expect(ctrl.ball.stickyCoyoteTicks, ctrl.config.stickyWallCoyoteTicks);

      // Push right across the gap from MW_A to MW_B over pit_gap
      ctrl.keyboardOverride = const InputVector(1, 0);
      var sawCoyoteDetached = false;
      for (var i = 0; i < 30; i++) {
        ctrl.stepTick();
        if (!ctrl.ball.isAttached && ctrl.ball.stickyCoyoteTicks > 0) {
          sawCoyoteDetached = true;
        }
        if (ctrl.ball.attachedWallId == 'MW_B') break;
      }
      expect(sawCoyoteDetached, isTrue);
      expect(ctrl.ball.attachedWallId, 'MW_B');
      expect(ctrl.falls, 0);

      // Now pull downward into wide open pit past grab margin + coyote ticks -> falls after coyote expires
      ctrl.ball.x = 5.55;
      ctrl.ball.y = 4.55; // outside MW_B grab reach (4.0 + 0.275 + 0.16 = 4.435)
      ctrl.keyboardOverride = const InputVector(0, 1);
      final coyoteWindow = ctrl.config.stickyWallCoyoteTicks;
      for (var i = 0; i < coyoteWindow - 1; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0, reason: 'Must stay pit-safe during coyote grace');

      // One or two more ticks exhausts coyote over the pit
      for (var i = 0; i < 3 && ctrl.falls == 0; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 1);
    });

    test('does not cling to moving wall with attachable=false', () {
      final level = _makeStickyPitRoom(
        movingWalls: const [
          MovingWallDef(
            id: 'MW_NO_STICK',
            rect: MazeRect(4, 3, 1, 1),
            toX: 4,
            toY: 3,
            speed: 0.0,
            attachable: false,
          ),
        ],
      );
      final ctrl = GameController(level: level, inputController: _StubInput())
        ..startRun2();

      ctrl.ball.x = 4.5;
      ctrl.ball.y = 4.0 + ctrl.ball.radius;
      ctrl.stepTick();
      expect(ctrl.ball.isAttached, isFalse);
      expect(ctrl.ball.stickyCoyoteTicks, 0);
    });
  });
}
