import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_definition.dart';
import 'package:pm_uas/game/maze/maze_map.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

class _StubInput implements InputController {
  InputVector vector = InputVector.zero;

  @override
  InputVector get currentInput => vector;

  @override
  void dispose() {}
}

LevelDefinition _makeTimedTestLevel({
  bool refreshWhileOccupied = false,
  bool endOnRelease = false,
  PlateLogicMode doorLogic = PlateLogicMode.and,
}) {
  return LevelDefinition(
    id: 'test_timed_plate',
    order: 99,
    name: 'Timed Plate Test',
    subtitle: 'Verifies timed plate + door + hold/refill',
    mazeMap: MazeMap.fromAsciiRows(const [
      '########',
      '#......#',
      '#.S...E#',
      '#......#',
      '########',
    ]),
    spawnRect: const MazeRect(1, 2, 1, 1),
    exitRect: const MazeRect(6, 2, 1, 1),
    walls: const [],
    pits: const [
      PitDef(id: 'pit_timed', rect: MazeRect(4, 2, 1, 1)),
    ],
    plates: [
      PressurePlateDef(
        id: 'P_TIMED',
        rect: const MazeRect(2, 2, 1, 1),
        durationMode: PlateDurationMode.timed,
        effectDurationSeconds: 1.5,
        refreshWhileOccupied: refreshWhileOccupied,
        endOnRelease: endOnRelease,
        linkedTargetIds: const ['pit_timed', 'MW_TIMED'],
      ),
    ],
    doors: [
      DoorDef(
        id: 'D_TIMED',
        rect: const MazeRect(5, 2, 1, 1),
        linkedPlateIds: const ['P_TIMED'],
        logicMode: doorLogic,
      ),
    ],
    movingWalls: const [
      MovingWallDef(
        id: 'MW_TIMED',
        rect: MazeRect(3, 1, 1, 1),
        toX: 5,
        toY: 1,
        speed: 2.0,
      ),
    ],
    spikes: const [],
    arrows: const [],
    tripwires: const [],
    checkpoints: const [],
    startingBallType: DiceEffect.none,
    dicePlacementPoolSize: 0,
  );
}

void main() {
  group('Timed pressure plate mechanics', () {
    test('keeps linked AND/OR doors open and targets disabled after leaving plate until timer expires', () {
      for (final logic in [PlateLogicMode.and, PlateLogicMode.or]) {
        final level = _makeTimedTestLevel(
          refreshWhileOccupied: false,
          doorLogic: logic,
        );
        final ctrl = GameController(level: level, inputController: _StubInput());

        expect(ctrl.doorStates['D_TIMED']!.isOpen, isFalse);
        expect(ctrl.isTargetDisabled('pit_timed'), isFalse);

        // Step onto plate P_TIMED at (2.5, 2.5)
        ctrl.ball.x = 2.5;
        ctrl.ball.y = 2.5;
        ctrl.stepTick();

        expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(1.5, 1e-6));
        expect(ctrl.plateStates['P_TIMED']!.isPressed, isTrue);
        expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);
        expect(ctrl.isTargetDisabled('pit_timed'), isTrue);
        expect(ctrl.movingWallStates['MW_TIMED']!.isStoppedByPlate, isTrue);

        // Leave plate completely -> door must remain open for 1.5s, NOT act like whileHeld!
        ctrl.ball.x = 1.5;
        ctrl.ball.y = 2.5;
        for (var i = 0; i < 60; i++) {
          ctrl.stepTick();
        }
        expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(0.5, 0.03));
        expect(ctrl.plateStates['P_TIMED']!.isPressed, isTrue);
        expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);
        expect(ctrl.isTargetDisabled('pit_timed'), isTrue);
        expect(ctrl.movingWallStates['MW_TIMED']!.isStoppedByPlate, isTrue);

        // Wait remaining ~0.6s -> timer expires, door closes and targets re-enable
        for (var i = 0; i < 36; i++) {
          ctrl.stepTick();
        }
        expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(0.0, 1e-6));
        expect(ctrl.plateStates['P_TIMED']!.isPressed, isFalse);
        expect(ctrl.doorStates['D_TIMED']!.isOpen, isFalse);
        expect(ctrl.isTargetDisabled('pit_timed'), isFalse);
        expect(ctrl.movingWallStates['MW_TIMED']!.isStoppedByPlate, isFalse);
      }
    });

    test('does not count down while held and refills to full immediately on re-press', () {
      final level = _makeTimedTestLevel(refreshWhileOccupied: false);
      final ctrl = GameController(level: level, inputController: _StubInput());

      // Hold ball on plate for 3.0s (longer than 1.5s effect duration!)
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 2.5;
      for (var i = 0; i < 180; i++) {
        ctrl.stepTick();
      }

      expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(1.5, 1e-6));
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);
      expect(ctrl.isTargetDisabled('pit_timed'), isTrue);
      expect(ctrl.movingWallStates['MW_TIMED']!.isStoppedByPlate, isTrue);

      // Step off for 1.0s -> timer counts down to ~0.5s
      ctrl.ball.x = 1.5;
      ctrl.ball.y = 2.5;
      for (var i = 0; i < 60; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(0.5, 0.03));
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);

      // Step back onto plate for a single tick -> instantly refills to full 1.5s!
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 2.5;
      ctrl.stepTick();
      expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, closeTo(1.5, 1e-6));
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);
      expect(ctrl.movingWallStates['MW_TIMED']!.stopTimer, closeTo(1.5, 1e-6));
    });

    test('honors endOnRelease when explicitly enabled', () {
      final level = _makeTimedTestLevel(endOnRelease: true);
      final ctrl = GameController(level: level, inputController: _StubInput());

      ctrl.ball.x = 2.5;
      ctrl.ball.y = 2.5;
      ctrl.stepTick();
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);

      ctrl.ball.x = 1.5;
      ctrl.ball.y = 2.5;
      ctrl.stepTick();
      expect(ctrl.plateStates['P_TIMED']!.timedEffectRemainingSeconds, 0.0);
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isFalse);
      expect(ctrl.isTargetDisabled('pit_timed'), isFalse);
    });
  });
}
