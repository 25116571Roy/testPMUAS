import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/game_state.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

void main() {
  /// Drives the ball toward (tx, ty) using closed-loop steering ticks.
  void steerToward(
    GameController ctrl,
    double tx,
    double ty, {
    int maxTicks = 600,
    double tolerance = 0.25,
    bool settle = false,
  }) {
    for (var i = 0; i < maxTicks; i++) {
      if (ctrl.status != PlayStatus.playing) break;
      final dx = tx - ctrl.ball.x;
      final dy = ty - ctrl.ball.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      if (dist <= tolerance && (!settle || ctrl.ball.speed < 0.3)) break;
      if (settle && dist < 0.8) {
        final ax = dx * 3.0 - ctrl.ball.vx * 0.6;
        final ay = dy * 3.0 - ctrl.ball.vy * 0.6;
        final mag = math.sqrt(ax * ax + ay * ay);
        ctrl.keyboardOverride =
            mag > 1.0 ? InputVector(ax / mag, ay / mag) : InputVector(ax, ay);
      } else {
        ctrl.keyboardOverride = InputVector(dx / dist, dy / dist);
      }
      ctrl.stepTick();
    }
    ctrl.keyboardOverride = InputVector.zero;
  }

  void waitTicks(GameController ctrl, int ticks) {
    ctrl.keyboardOverride = InputVector.zero;
    for (var i = 0; i < ticks; i++) {
      if (ctrl.status != PlayStatus.playing) break;
      ctrl.stepTick();
    }
  }

  group('Dice Placement, Recording, Ghost, Plates, Doors & Rewind', () {
    test('Run 1 shared dice placement pool, duplicate validation, and undo', () {
      final level = LevelLoader.fromJson({
        'id': 'dice_pool_test',
        'order': 1,
        'name': 'Dice Pool Test',
        'dicePlacementPoolSize': 2,
        'grid': [
          '########',
          '#S.....#',
          '#......#',
          '#.....E#',
          '########',
        ],
        'objects': [
          {'type': 'pit', 'id': 'pit1', 'x': 4.0, 'y': 2.0, 'w': 1.0, 'h': 1.0},
        ],
      });

      final ctrl = GameController(level: level);
      expect(ctrl.remainingDicePool, 2);

      // Place Shrink at (1, 1)
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      expect(ctrl.remainingDicePool, 1);
      expect(ctrl.activePlacedDiceTiles.length, 1);

      // Duplicate on same tile is rejected without consuming pool
      expect(ctrl.placeDiceTile(DiceEffect.glide), isFalse);
      expect(ctrl.remainingDicePool, 1);

      // Move to (2, 1) and place Glide
      steerToward(ctrl, 2.5, 1.5);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);
      expect(ctrl.remainingDicePool, 0);

      // Empty pool rejects placement cleanly
      steerToward(ctrl, 3.5, 1.5);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isFalse);
      expect(ctrl.remainingDicePool, 0);

      // Undo removes only the most recent placement and restores 1 pool use
      expect(ctrl.undoLastDicePlacement(), isTrue);
      expect(ctrl.remainingDicePool, 1);
      expect(ctrl.activePlacedDiceTiles.single.effect, DiceEffect.shrink);

      // Invalid location (pit tile at (4, 2)) does not consume pool
      expect(ctrl.canPlaceDiceAt(4, 2), isFalse);
      expect(ctrl.canPlaceDiceAt(0, 0), isFalse);

      // Restart Run 1 clears all placements and restores full pool
      ctrl.startRun1();
      expect(ctrl.remainingDicePool, 2);
      expect(ctrl.activePlacedDiceTiles, isEmpty);
    });

    test('Run 1 records timeline, ghost replays it, and plate opens door', () {
      final level = LevelLoader.fromJson({
        'id': 'plate_door_test',
        'order': 1,
        'name': 'Plate Door Test',
        'grid': [
          '########',
          '#S.....#',
          '#......#',
          '####.###',
          '#.....E#',
          '########',
        ],
        'objects': [
          {
            'type': 'plate',
            'id': 'P1',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'minWeight': 1.0, 'requiredDwell': 1.5},
          },
          {
            'type': 'door',
            'id': 'D1',
            'x': 4.0,
            'y': 3.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'plates': ['P1'],
              'openInRun1': true,
            },
          },
        ],
      });

      final ctrl = GameController(level: level);
      steerToward(ctrl, 2.5, 1.5, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 130);
      expect(ctrl.plateStates['P1']!.maxRecordedDwellSeconds, greaterThanOrEqualTo(1.5));

      steerToward(ctrl, 4.5, 1.5);
      steerToward(ctrl, 4.5, 4.5);
      steerToward(ctrl, 6.5, 4.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      ctrl.startRun2();
      expect(ctrl.phase, RunPhase.run2Ghost);
      expect(ctrl.doorStates['D1']!.isOpen, isFalse);

      steerToward(ctrl, 4.5, 2.5);
      for (var i = 0; i < 120 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.plateStates['P1']!.pressedByGhost, isTrue);
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 4.5, 4.5);
      steerToward(ctrl, 6.5, 4.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Checkpoints and rewind restore ball, placed dice, moving walls, spikes & ghost cleanly', () {
      final level = LevelLoader.fromJson({
        'id': 'cp_test',
        'order': 1,
        'name': 'Checkpoint Test',
        'dicePlacementPoolSize': 3,
        'grid': [
          '##########',
          '#S.......#',
          '#.......E#',
          '##########',
        ],
        'objects': [
          {'type': 'checkpoint', 'id': 'CP1', 'x': 4.0, 'y': 1.0, 'w': 1.0, 'h': 1.0},
          {
            'type': 'mwall',
            'id': 'MW1',
            'x': 2.0,
            'y': 2.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'toX': 5.0, 'toY': 2.0, 'speed': 1.5},
          },
          {
            'type': 'spike',
            'id': 'SP1',
            'x': 2.0,
            'y': 2.0,
            'w': 0.5,
            'h': 0.5,
            'props': {'parentWallId': 'MW1', 'offsetX': 0.25, 'offsetY': -0.2},
          },
        ],
      });

      final ctrl = GameController(level: level);
      steerToward(ctrl, 4.5, 1.5);
      expect(ctrl.activeCheckpointId, 'CP1');
      final cpTick = ctrl.tick;

      // Advance past CP1 and place Shrink at (6, 1)
      steerToward(ctrl, 6.5, 1.5);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      expect(ctrl.activePlacedDiceTiles.length, 1);

      // Run 1 rewind restores CP1, truncates recorder & restores placed tiles snapshot
      ctrl.rewindToCheckpoint();
      expect(ctrl.tick, lessThanOrEqualTo(cpTick));
      expect(ctrl.penaltySeconds, 0.0);
      expect(ctrl.recorder.samples.last.tick, ctrl.tick);
      expect(ctrl.activePlacedDiceTiles, isEmpty);

      // Place Shrink at (6, 1) for Run 2, then finish Run 1
      steerToward(ctrl, 6.5, 1.5);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      steerToward(ctrl, 8.5, 2.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      // Start Run 2
      ctrl.startRun2();
      expect(ctrl.activePlacedDiceTiles.length, 1);

      ctrl.keyboardOverride = const InputVector(1, 0);
      while (ctrl.activeCheckpointId != 'CP1') {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      final r2CpTick = ctrl.tick;
      final cpMwProgress = ctrl.movingWallStates['MW1']!.progress;
      expect(ctrl.activeEffect, DiceEffect.none);

      // Trigger placed Shrink tile at (6, 1)
      steerToward(ctrl, 6.5, 1.5);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      expect(ctrl.movingWallStates['MW1']!.progress, isNot(cpMwProgress));

      // Rewind in Run 2 adds penalty and restores dice, moving wall, attached spike & ghost!
      ctrl.rewindToCheckpoint();
      expect(ctrl.tick, lessThanOrEqualTo(r2CpTick));
      expect(ctrl.ghostPlayer!.currentTick, ctrl.tick);
      expect(ctrl.activeCheckpointId, 'CP1');
      expect(ctrl.activeEffect, DiceEffect.none);
      expect(ctrl.movingWallStates['MW1']!.progress, closeTo(cpMwProgress, 1e-6));
      final spikeRect = ctrl.resolveSpikeRect(level.spikes.single);
      final wallRect = ctrl.movingWallStates['MW1']!.currentRect;
      expect(spikeRect.x, closeTo(wallRect.x + 0.25, 1e-6));
      expect(ctrl.penaltySeconds, ctrl.config.run2RewindPenaltySeconds);
    });

    test('Plate activation delay, OR door logic, temporary hazard disable & spike reset work', () {
      final level = LevelLoader.fromJson({
        'id': 'plate_logic_test',
        'order': 1,
        'name': 'Plate Logic Test',
        'grid': [
          '##########',
          '#S.......#',
          '#........#',
          '#.......E#',
          '##########',
        ],
        'objects': [
          {
            'type': 'plate',
            'id': 'P_DELAY',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'activationDelay': 0.5,
              'targets': ['PIT_TEMP'],
              'effectDuration': 1.0,
            },
          },
          {
            'type': 'plate',
            'id': 'P_ALT',
            'x': 3.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
          },
          {
            'type': 'door',
            'id': 'D_OR',
            'x': 5.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'plates': ['P_DELAY', 'P_ALT'],
              'logic': 'or',
            },
          },
          {'type': 'pit', 'id': 'PIT_TEMP', 'x': 6.0, 'y': 1.0, 'w': 1.0, 'h': 1.0},
          {'type': 'spike', 'id': 'SP_STAT', 'x': 7.0, 'y': 2.0, 'w': 0.5, 'h': 0.5},
        ],
      });

      final ctrl = GameController(level: level);
      steerToward(ctrl, 2.5, 1.5, settle: true, tolerance: 0.15);
      // Immediately on plate: not activated yet due to 0.5s activationDelay
      expect(ctrl.plateStates['P_DELAY']!.isPressed, isFalse);
      expect(ctrl.doorStates['D_OR']!.isOpen, isFalse);
      expect(ctrl.isTargetDisabled('PIT_TEMP'), isFalse);

      // Wait 0.6s (36 ticks): activates plate, opens OR door, disables PIT_TEMP
      waitTicks(ctrl, 36);
      expect(ctrl.plateStates['P_DELAY']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_OR']!.isOpen, isTrue);
      expect(ctrl.isTargetDisabled('PIT_TEMP'), isTrue);

      // Step into static spike SP_STAT -> resets with fall count +1
      ctrl.ball.x = 7.2;
      ctrl.ball.y = 2.2;
      ctrl.stepTick();
      expect(ctrl.falls, 1);
    });

    test('Pause/resume does not advance simulation or corrupt state', () {
      final level = LevelLoader.fromJson({
        'id': 'pause_test',
        'order': 1,
        'name': 'Pause Test',
        'grid': [
          '######',
          '#S..E#',
          '######',
        ],
      });
      final ctrl = GameController(level: level);
      ctrl.keyboardOverride = const InputVector(1, 0);
      ctrl.update(0.1);
      final tickBeforePause = ctrl.tick;
      final xBeforePause = ctrl.ball.x;

      ctrl.pauseGame();
      ctrl.update(5.0);
      expect(ctrl.tick, tickBeforePause);
      expect(ctrl.ball.x, xBeforePause);

      ctrl.resumeGame();
      expect(ctrl.status, PlayStatus.playing);
    });

    test('Heavy plate requires Grow and Shrink is immune to all tripwires', () {
      final level = LevelLoader.fromJson({
        'id': 'heavy_trip_test',
        'order': 1,
        'name': 'Heavy & Tripwire',
        'startingBallType': 'shrink',
        'dicePlacementPoolSize': 2,
        'grid': [
          '##########',
          '#S......E#',
          '##########',
        ],
        'objects': [
          {
            'type': 'tripwire',
            'id': 'TW1',
            'x': 3.0,
            'y': 1.0,
            'w': 0.25,
            'h': 1.0,
            'props': {'action': 'reset', 'lowSensor': false},
          },
          {
            'type': 'plate',
            'id': 'P_HVY',
            'x': 5.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'minWeight': 1.8},
          },
        ],
      });

      final ctrl = GameController(level: level);
      // Place Grow at (4, 1) during Run 1, finish Run 1
      steerToward(ctrl, 2.2, 1.5);
      // (Avoid TW1 by testing Run 2 directly or placing at (4,1) via Run 2 after placement)
      ctrl.ball.x = 4.5;
      ctrl.ball.y = 1.5;
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 8.5, 1.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      expect(ctrl.activeEffect, DiceEffect.shrink);

      // Shrink passes straight through even high tripwire (lowSensor: false) at x=3.0
      steerToward(ctrl, 4.5, 1.5);
      expect(ctrl.falls, 0);
      expect(ctrl.activeEffect, DiceEffect.grow);

      // Grow presses heavy plate (minWeight 1.8 <= mass 2.5)
      steerToward(ctrl, 5.5, 1.5);
      expect(ctrl.plateStates['P_HVY']!.pressedByPlayer, isTrue);
    });

    test('Pressure plate whileHeld/permanent closes pit, disables tripwire, and rotates arrow tile', () {
      final level = LevelLoader.fromJson({
        'id': 'plate_flex_test',
        'order': 1,
        'name': 'Plate Flexibility Test',
        'grid': [
          '############',
          '#S.........#',
          '#..........#',
          '#.........E#',
          '############',
        ],
        'objects': [
          {
            'type': 'plate',
            'id': 'P_HOLD',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'durationMode': 'whileHeld',
              'targetAction': 'disable',
              'targets': ['PIT_1', 'TW_1'],
            },
          },
          {
            'type': 'plate',
            'id': 'P_ROT_HOLD',
            'x': 3.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'durationMode': 'whileHeld',
              'targetAction': 'rotateArrow',
              'arrowRotationDelta': 90,
              'targets': ['A1'],
            },
          },
          {
            'type': 'plate',
            'id': 'P_PERM',
            'x': 4.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'durationMode': 'permanent',
              'targetAction': 'rotateArrow',
              'arrowRotationDelta': 180,
              'targets': ['A2'],
            },
          },
          {
            'type': 'plate',
            'id': 'P_PERM_PIT',
            'x': 5.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'durationMode': 'permanent',
              'targetAction': 'disable',
              'targets': ['PIT_2'],
            },
          },
          {'type': 'pit', 'id': 'PIT_1', 'x': 6.0, 'y': 1.0, 'w': 1.0, 'h': 1.0},
          {'type': 'pit', 'id': 'PIT_2', 'x': 7.0, 'y': 1.0, 'w': 1.0, 'h': 1.0},
          {'type': 'tripwire', 'id': 'TW_1', 'x': 8.0, 'y': 1.0, 'w': 0.25, 'h': 1.0},
          {'type': 'arrow', 'id': 'A1', 'x': 2.0, 'y': 2.0, 'w': 1.0, 'h': 1.0, 'props': {'dir': 'right'}},
          {'type': 'arrow', 'id': 'A2', 'x': 4.0, 'y': 2.0, 'w': 1.0, 'h': 1.0, 'props': {'dir': 'right'}},
        ],
      });

      final ctrl = GameController(level: level);

      // Step on P_HOLD -> PIT_1 and TW_1 close/disable while held
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.isTargetDisabled('PIT_1'), isTrue);
      expect(ctrl.isTargetDisabled('TW_1'), isTrue);

      // Step off P_HOLD -> PIT_1 and TW_1 reopen immediately
      ctrl.ball.x = 1.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.isTargetDisabled('PIT_1'), isFalse);
      expect(ctrl.isTargetDisabled('TW_1'), isFalse);

      // Step on P_ROT_HOLD -> A1 rotates +90° (0° -> 90°), then reverts when released
      ctrl.ball.x = 3.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(level.arrows[0]), closeTo(90.0, 1e-6));

      ctrl.ball.x = 1.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(level.arrows[0]), closeTo(0.0, 1e-6));

      // Step on P_PERM -> A2 rotates +180° permanently even after leaving plate
      ctrl.ball.x = 4.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.plateStates['P_PERM']!.isLatched, isTrue);
      expect(ctrl.effectiveArrowAngle(level.arrows[1]), closeTo(180.0, 1e-6));

      ctrl.ball.x = 5.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(level.arrows[1]), closeTo(180.0, 1e-6));
      expect(ctrl.isTargetDisabled('PIT_2'), isTrue);

      // Walk across closed PIT_2 safely after leaving P_PERM_PIT
      ctrl.ball.x = 7.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.falls, 0);

      // Rewind to spawn checkpoint (before P_PERM) restores unlatched state
      ctrl.rewindToCheckpoint();
      expect(ctrl.plateStates['P_PERM']!.isLatched, isFalse);
      expect(ctrl.effectiveArrowAngle(level.arrows[1]), closeTo(0.0, 1e-6));
      expect(ctrl.isTargetDisabled('PIT_2'), isFalse);
    });

    test('Timed plate tracks remaining duration and multi-trigger door highlights sibling plate & tripwire', () {
      final level = LevelLoader.fromJson({
        'id': 'plate_indicators_test',
        'order': 98,
        'name': 'Plate Indicators Test',
        'grid': [
          '###########',
          '#S.......E#',
          '###########',
        ],
        'objects': [
          {
            'type': 'plate',
            'id': 'P_TIMED',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'minWeight': 1.0,
              'requiredDwell': 0.0,
              'durationMode': 'timed',
              'effectDuration': 2.0,
              'targets': ['A1'],
            },
          },
          {
            'type': 'arrow',
            'id': 'A1',
            'x': 3.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'dir': 'right'},
          },
          {
            'type': 'plate',
            'id': 'P_SIB',
            'x': 5.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'minWeight': 1.0, 'requiredDwell': 0.0},
          },
          {
            'type': 'tripwire',
            'id': 'TW_DOOR',
            'x': 7.0,
            'y': 1.0,
            'w': 0.25,
            'h': 1.0,
            'props': {'action': 'door', 'target': 'D1', 'duration': 2.0},
          },
          {
            'type': 'door',
            'id': 'D1',
            'x': 8.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'plates': ['P_TIMED', 'P_SIB'],
              'logic': 'and',
            },
          },
        ],
      });

      final ctrl = GameController(level: level);
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();

      final timedState = ctrl.plateStates['P_TIMED']!;
      expect(timedState.timedEffectRemainingSeconds, closeTo(2.0, 0.05));
      expect(ctrl.objectHighlightIntensity('P_SIB'), greaterThan(0.9));
      expect(ctrl.objectHighlightIntensity('TW_DOOR'), greaterThan(0.9));
      expect(ctrl.objectHighlightIntensity('D1'), greaterThan(0.9));
      expect(ctrl.objectHighlightIntensity('P_TIMED'), 0.0);

      // Move off plate -> timed duration & highlight both count down cleanly
      ctrl.ball.x = 1.5;
      ctrl.ball.y = 1.5;
      for (var i = 0; i < 60; i++) {
        ctrl.stepTick();
      }
      expect(timedState.timedEffectRemainingSeconds, closeTo(1.0, 0.05));

      for (var i = 0; i < 120; i++) {
        ctrl.stepTick();
      }
      expect(timedState.timedEffectRemainingSeconds, 0.0);
      expect(ctrl.objectHighlightIntensity('P_SIB'), 0.0);
      expect(ctrl.objectHighlightIntensity('TW_DOOR'), 0.0);
    });

    test('Semi-permanent arrow rotation plate persists rotation and accumulates across multiple presses', () {
      final level = LevelLoader.fromJson({
        'id': 'semi_perm_arrow_test',
        'order': 1,
        'name': 'Semi Permanent Arrow Test',
        'grid': [
          '########',
          '#S....E#',
          '#......#',
          '########',
        ],
        'objects': [
          {
            'type': 'plate',
            'id': 'P_STEP',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'durationMode': 'semiPermanent',
              'targetAction': 'rotateArrow',
              'arrowRotationDelta': 90.0,
              'targets': ['A1'],
            },
          },
          {
            'type': 'arrow',
            'id': 'A1',
            'x': 4.0,
            'y': 2.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'dir': 'right'},
          },
          {
            'type': 'checkpoint',
            'id': 'CP1',
            'x': 3.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
          },
        ],
      });

      final ctrl = GameController(level: level);
      final arrow = level.arrows.single;
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(0.0, 1e-6));

      // Press 1 -> +90° and stays +90° after leaving plate
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(90.0, 1e-6));
      expect(ctrl.plateStates['P_STEP']!.isLatched, isFalse);

      ctrl.ball.x = 1.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(90.0, 1e-6));

      // Activate checkpoint after first rotation (180° hasn't happened yet)
      ctrl.ball.x = 3.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.activeCheckpointId, 'CP1');

      // Press 2 -> +180°, persists after leaving plate
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(180.0, 1e-6));

      ctrl.ball.x = 1.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(180.0, 1e-6));

      // Press 3 -> +270°
      ctrl.ball.x = 2.5;
      ctrl.ball.y = 1.5;
      ctrl.stepTick();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(270.0, 1e-6));

      // Rewind to CP1 -> reverts cleanly back to 90° (does NOT fire extra step)
      ctrl.rewindToCheckpoint();
      expect(ctrl.effectiveArrowAngle(arrow), closeTo(90.0, 1e-6));
    });

    test('Multi-waypoint moving wall traverses pingPong/loop with per-waypoint speed, pause, and strength', () {
      final level = LevelLoader.fromJson({
        'id': 'mwall_wp_test',
        'order': 1,
        'name': 'Multi Waypoint Wall Test',
        'startingBallType': 'grow',
        'grid': [
          '############',
          '#S.........#',
          '#..........#',
          '#..........#',
          '#.........E#',
          '############',
        ],
        'objects': [
          {
            'type': 'mwall',
            'id': 'MW_PING',
            'x': 2.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'speed': 4.0,
              'pause': 0.0,
              'strength': 1.0,
              'loopMode': 'pingPong',
              'waypoints': [
                {'x': 4.0, 'y': 1.0, 'speed': 4.0, 'pause': 0.0, 'strength': 1.0},
                {'x': 4.0, 'y': 3.0, 'speed': 4.0, 'pause': 0.2, 'strength': 4.0},
              ],
            },
          },
          {
            'type': 'mwall',
            'id': 'MW_LOOP',
            'x': 7.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {
              'speed': 6.0,
              'pause': 0.0,
              'strength': 1.5,
              'loopMode': 'loop',
              'waypoints': [
                {'x': 9.0, 'y': 1.0, 'speed': 6.0, 'pause': 0.0, 'strength': 1.5},
                {'x': 9.0, 'y': 3.0, 'speed': 6.0, 'pause': 0.0, 'strength': 1.5},
              ],
            },
          },
        ],
      });

      final ctrl = GameController(level: level)..startRun2();
      final ping = ctrl.movingWallStates['MW_PING']!;
      final loop = ctrl.movingWallStates['MW_LOOP']!;

      // Leg 0->1 has strength 1.0; MW_LOOP completes 0->1 (20t) and enters 1->2
      expect(ping.currentStrength, 1.0);
      waitTicks(ctrl, 31);
      expect(ping.segmentIndex, 1);
      expect(ping.currentRect.x, closeTo(4.0, 0.25));
      // Leg 1->2 has strength 4.0
      expect(ping.currentStrength, 4.0);
      expect(loop.segmentIndex, 1);

      // Wait 14 more ticks (45 total): MW_LOOP completes 1->2 (at tick 40) and is on 2->0 leg
      waitTicks(ctrl, 14);
      expect(loop.direction, 1);
      expect(loop.segmentIndex, 2);

      // Wait 20 more ticks (65 total): MW_PING reaches WP2 (4,3), pauses 0.2s, reverses (-1)
      waitTicks(ctrl, 20);
      expect(ping.currentRect.y, closeTo(3.0, 0.25));
      expect(ping.direction, -1);

      // Wait 10 more ticks (75 total): MW_LOOP wraps back to segmentIndex 0 (0->1)
      waitTicks(ctrl, 10);
      expect(loop.segmentIndex, 0);
    });
  });

  group('End-to-end solvability of all five Stage I levels', () {
    test('Level 1 First Loop is completable in Run 1 and Run 2', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_1_first_loop.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: roll onto P1 (2.6, 2.6) and hold >= 2.0s, then loop down via D1 to E
      steerToward(ctrl, 2.6, 2.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 140);
      steerToward(ctrl, 1.5, 4.8);
      steerToward(ctrl, 5.5, 4.8);
      steerToward(ctrl, 5.5, 7.5);
      steerToward(ctrl, 9.5, 7.5);
      steerToward(ctrl, 9.5, 10.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: Ghost holds P1 -> D1 opens -> player exits to E
      ctrl.startRun2();
      steerToward(ctrl, 1.5, 4.8);
      steerToward(ctrl, 5.5, 5.2);
      for (var i = 0; i < 200 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);
      steerToward(ctrl, 5.5, 7.5);
      steerToward(ctrl, 9.5, 7.5);
      steerToward(ctrl, 9.5, 10.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 1B Dice Toybox lets player place up to 6 dice, try effects, and finish', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_1b_dice_toybox.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 3.6, 1.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 70);
      steerToward(ctrl, 5.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      ctrl.startRun2();
      steerToward(ctrl, 5.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);
      steerToward(ctrl, 11.5, 7.5, settle: true, tolerance: 0.15);
      for (var i = 0; i < 160 && !ctrl.doorStates['D_GHOST']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D_GHOST']!.isOpen, isTrue);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 2A Sticky Hands ignores strong winds & rides MW_FERRY', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_2a_sticky_hands.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: dip left pocket -> place Sticky at (2.2, 4.2) -> return & exit via D_R1
      steerToward(ctrl, 1.5, 4.3, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 4.2, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);
      steerToward(ctrl, 1.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 8.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      // Run 2: grab Sticky, stick onto MW_FERRY or walk directly across A_WIND -> Exit
      ctrl.startRun2();
      steerToward(ctrl, 1.5, 4.3, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 4.2, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);
      steerToward(ctrl, 9.5, 5.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 7.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 8.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 2B Sticky Situation is completable in Run 1 and Run 2 with placed Sticky', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_2b_sticky_situation.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: go down left gap (x=2.5, y=5) -> place Sticky at (2.2, 6.5) ->
      // go back up -> take right corridor (11.5, 2..11) through D_R1 -> Exit (9.5, 11.5)
      steerToward(ctrl, 2.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);

      steerToward(ctrl, 2.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 11.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.5, 11.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);

      // Run 2: go down to (2.2, 6.5) for Sticky, wait until MW_BRIDGE is near left shore,
      // attach onto MW_BRIDGE, ride across pit_main (3..8, 7..9), detach onto right shore (8.5, 8.0) -> E!
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);

      // Wait until MW_BRIDGE left edge is reachable near x <= 2.3 and moving right or paused
      for (var i = 0; i < 600; i++) {
        final mw = ctrl.movingWallStates['MW_BRIDGE']!;
        if (mw.currentRect.x <= 2.2 && mw.vx >= 0) break;
        ctrl.stepTick();
      }
      // Roll down onto top of MW_BRIDGE to attach
      for (var i = 0; i < 120 && !ctrl.ball.isAttached; i++) {
        final mw = ctrl.movingWallStates['MW_BRIDGE']!;
        steerToward(
          ctrl,
          mw.currentRect.x + mw.currentRect.w * 0.5,
          mw.currentRect.y - 0.1,
          maxTicks: 10,
          tolerance: 0.05,
        );
      }
      expect(ctrl.ball.isAttached, isTrue);

      // Ride MW_BRIDGE across pit until it reaches right shore (x >= 8.3)
      for (var i = 0; i < 450; i++) {
        final mw = ctrl.movingWallStates['MW_BRIDGE']!;
        if (mw.currentRect.x >= 8.35 || (!ctrl.ball.isAttached && ctrl.ball.x >= 8.2)) {
          break;
        }
        ctrl.stepTick();
      }
      if (ctrl.ball.isAttached) {
        ctrl.keyboardOverride = const InputVector(0.0, -1.0);
        waitTicks(ctrl, 15);
      }
      steerToward(ctrl, 8.8, 6.8, settle: true, tolerance: 0.2);
      steerToward(ctrl, 8.8, 9.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 11.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 2C Ghost Ferry combines Sticky bridge crossing with Ghost plate', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_2c_ghost_ferry.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 3.6, 1.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 140);
      steerToward(ctrl, 2.5, 4.2, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);
      steerToward(ctrl, 2.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 10.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.5, 10.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      ctrl.startRun2();
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);
      for (var i = 0; i < 600; i++) {
        final mw = ctrl.movingWallStates['MW_BRIDGE']!;
        if (mw.currentRect.x <= 1.8 && mw.vx >= 0) break;
        ctrl.stepTick();
      }
      // Push straight south from x=2.2 (west of pit_main at x=3.0) onto MW_BRIDGE!
      ctrl.keyboardOverride = const InputVector(0.0, 1.0);
      for (var i = 0; i < 120 && !ctrl.ball.isAttached; i++) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      expect(ctrl.ball.isAttached, isTrue);
      for (var i = 0; i < 450; i++) {
        final mw = ctrl.movingWallStates['MW_BRIDGE']!;
        if (mw.currentRect.x >= 8.35 && ctrl.ball.x >= 8.35) {
          break;
        }
        ctrl.stepTick();
      }
      if (ctrl.ball.isAttached) {
        ctrl.keyboardOverride = const InputVector(0.0, -1.0);
        waitTicks(ctrl, 20);
      }
      // Step to x=9.5 (open lane x=8..10) -> south through D1 -> E
      steerToward(ctrl, 9.5, 4.8, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 8.4, settle: true, tolerance: 0.15);
      for (var i = 0; i < 250 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);
      steerToward(ctrl, 9.5, 10.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 3A Slip & Boost teaches moving-wall push & arrow chain without pits', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_3a_slip_and_boost.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 3.5, 1.5, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 105);
      steerToward(ctrl, 2.5, 2.2, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);
      steerToward(ctrl, 11.5, 2.2, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 4.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 4.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 8.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 8.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      ctrl.startRun2();
      steerToward(ctrl, 2.5, 2.2, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);
      steerToward(ctrl, 11.5, 2.2, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 4.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 4.0, 4.5, tolerance: 0.3);
      expect(ctrl.ball.arrowChainCount, greaterThanOrEqualTo(2));
      steerToward(ctrl, 9.5, 5.5, settle: true, tolerance: 0.2);
      for (var i = 0; i < 250 && !ctrl.doorStates['D_GHOST']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D_GHOST']!.isOpen, isTrue);
      steerToward(ctrl, 9.5, 8.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 8.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 3B Keep Rolling requires Glide in Run 2 (Normal/Shrink fail timed D1, Glide clears it)', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_3b_keep_rolling.json').readAsStringSync(),
      );

      // Verify Normal and Shrink cannot beat TW_door -> D1 in Run 2
      for (final effect in [DiceEffect.none, DiceEffect.shrink]) {
        final blockedCtrl = GameController(level: level);
        steerToward(blockedCtrl, 17.5, 11.5);
        // Complete Run 1 using a direct normal route
        steerToward(blockedCtrl, 3.5, 1.5, settle: true, tolerance: 0.15);
        waitTicks(blockedCtrl, 100);
        steerToward(blockedCtrl, 11.5, 1.5, settle: true, tolerance: 0.15);
        steerToward(blockedCtrl, 11.5, 4.5, settle: true, tolerance: 0.15);
        if (effect != DiceEffect.none) {
          expect(blockedCtrl.placeDiceTile(effect), isTrue);
        }
        steerToward(blockedCtrl, 1.5, 4.5, settle: true, tolerance: 0.15);
        steerToward(blockedCtrl, 1.5, 6.5, settle: true, tolerance: 0.15);
        steerToward(blockedCtrl, 17.5, 6.5, settle: true, tolerance: 0.2);
        steerToward(blockedCtrl, 17.5, 8.5, settle: true, tolerance: 0.2);
        steerToward(blockedCtrl, 9.5, 8.5, settle: true, tolerance: 0.2);
        steerToward(blockedCtrl, 9.5, 11.5, settle: true, tolerance: 0.2);
        steerToward(blockedCtrl, 17.5, 11.5);
        expect(blockedCtrl.status, PlayStatus.run1CompletePrompt);

        blockedCtrl.startRun2();
        steerToward(blockedCtrl, 11.5, 1.5, settle: true, tolerance: 0.15);
        steerToward(blockedCtrl, 11.5, 4.5, settle: true, tolerance: 0.15);
        expect(blockedCtrl.activeEffect, effect);
        steerToward(blockedCtrl, 1.5, 4.5, settle: true, tolerance: 0.15);
        steerToward(blockedCtrl, 1.5, 6.5, settle: true, tolerance: 0.15);
        // Full throttle right from (1.5, 6.5) across TW_door toward D1 (16, 6)
        steerToward(blockedCtrl, 17.5, 6.5, maxTicks: 180, tolerance: 0.2);
        expect(
          blockedCtrl.ball.x,
          lessThan(16.0),
          reason: '${effect.name} should NOT clear timed D1 without Glide',
        );
      }

      // Now verify full Run 1 + Run 2 solution with placed Glide (#3)
      final ctrl = GameController(level: level);

      // Run 1: charge P1 at (3.5, 1.5) >= 1.5s, roll right -> drop (11.5, 4.5),
      // place Glide at (11.5, 4.5), then loop left -> drop (1.5, 6.5) -> D1 -> D_GHOST -> E
      steerToward(ctrl, 3.5, 1.5, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 110);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);

      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 17.5, 6.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 17.5, 8.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 8.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 11.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 17.5, 11.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: grab Glide at (11.5, 4.5), pass MW_BOOST corridor -> (1.5, 6.5) ->
      // cross TW_door & burst through 1.12s D1 via arrow chaining + momentum!
      ctrl.startRun2();
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);

      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 17.5, 6.5, tolerance: 0.25);
      expect(ctrl.ball.x, greaterThan(16.9));

      steerToward(ctrl, 17.5, 8.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 8.5, settle: true, tolerance: 0.15);
      for (var i = 0; i < 200 && !ctrl.doorStates['D_GHOST']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D_GHOST']!.isOpen, isTrue);
      steerToward(ctrl, 9.5, 11.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 17.5, 11.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 3C Corner Slingshot combines Ghost semiPermanent arrow rotation with Glide chain', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_3c_corner_slingshot.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: press ROT (4.6, 1.6) >= 1s -> dip left (1.5, 3) -> place Glide at (2.5, 5.5) ->
      // return up & exit right via D_R1 (16.5, 3) to E (16.5, 9.5)
      steerToward(ctrl, 4.6, 1.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 70);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 16.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 16.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: wait until Ghost rotates A_TURN to 90 deg (south), grab Glide (2.5, 5.5),
      // blast east down A1..A3 -> redirected south off A_TURN -> TW_exit -> D_EXIT -> E!
      ctrl.startRun2();
      final turnArrow = level.arrows.firstWhere((a) => a.id == 'A_TURN');
      for (var i = 0; i < 200 && ctrl.effectiveArrowAngle(turnArrow) < 89.0; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.effectiveArrowAngle(turnArrow), closeTo(90.0, 1e-6));

      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);

      steerToward(ctrl, 9.5, 5.5, tolerance: 0.3);
      // Brake east drift once inside A_TURN so south acceleration drops cleanly through D_EXIT.
      ctrl.keyboardOverride = const InputVector(-0.3, 1.0);
      for (var i = 0; i < 90 && ctrl.ball.y < 9.3; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      steerToward(ctrl, 11.0, 9.5, settle: true, tolerance: 0.25);
      steerToward(ctrl, 16.5, 9.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 4A Heavyweight introduces Grow stopping MW_WEAK and pressing P_HVY', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_4a_heavyweight.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 5.5, 3.3, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 3.3, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 6.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      // Touch MW_WEAK to confirm Grow halts it, then walk beneath it along y=3.3 to P_HVY.
      steerToward(ctrl, 5.5, 3.3, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.7, 2.2, settle: true, tolerance: 0.2);
      expect(ctrl.plateStates['P_HVY']!.isPressed, isTrue);
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);
      steerToward(ctrl, 11.5, 2.2, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 6.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 4B Pit Geometry teaches 1x3 / 6x1 safe pits vs 2x2 fatal pit', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_4b_pit_shapes.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 3.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 5.5, 1.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 1.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      steerToward(ctrl, 3.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      // Cross 1x3 vertical pit safely -> drop at (9, 5) into bottom chamber -> cross 6x1 pit!
      steerToward(ctrl, 9.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 6.4, settle: true, tolerance: 0.2);
      steerToward(ctrl, 6.5, 6.4, settle: true, tolerance: 0.2);
      steerToward(ctrl, 6.5, 9.2, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 4C Bigger Problems is completable in Run 1 and Run 2 with placed Grow', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_4c_bigger_problems.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: place Grow at (2.5, 2.5), pass D1 (9.5, 5) -> D_R1 (11.5, 8) -> E (11.5, 12.5)
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);

      steerToward(ctrl, 9.5, 3.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 6.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 6.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 12.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      // Run 2: grab Grow at (2.5, 2.5), press heavy plate P_HVY at (9.6, 2.6) to latch D1 open,
      // go down through D1 -> cross 5x1 pit_safe_5x1 at (5.5, 8.5) -> avoid pit_fatal_2x2 -> E!
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);

      steerToward(ctrl, 5.5, 1.5, settle: true, tolerance: 0.25);
      steerToward(ctrl, 9.6, 2.6, settle: true, tolerance: 0.2);
      expect(ctrl.plateStates['P_HVY']!.isPressed, isTrue);
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 9.5, 6.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 5.5, 6.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 5.5, 10.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 10.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 12.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 5A Mousehole & Laser teaches 0.4 crack & tripwire immunity', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_5a_mousehole_laser.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 5.2, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 5.2, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 4.5, 5.2, settle: true, tolerance: 0.1);
      steerToward(ctrl, 6.5, 5.2, settle: true, tolerance: 0.1);
      steerToward(ctrl, 8.8, 5.2, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 5B The Narrow Way is completable in Run 1 and Run 2 with placed Shrink', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_5b_narrow_way.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: hold P1 (2.6, 2.6) >= 2.0s, place Shrink at (4.5, 2.5),
      // take right corridor (10.5, 4 -> 10.5) through D_R1 & D_R2 -> E (5.5, 11.5)
      steerToward(ctrl, 2.6, 2.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 140);
      steerToward(ctrl, 4.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);

      steerToward(ctrl, 10.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 10.5, 10.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 5.5, 11.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: grab Shrink at (4.5, 2.5), squeeze through 0.4 gap at (5.2, 5.5),
      // cross lowSensor TW_1 immune, pass Ghost-opened D1 (4.5, 9) -> E (5.5, 11.5)
      ctrl.startRun2();
      steerToward(ctrl, 4.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);

      steerToward(ctrl, 5.2, 4.5, settle: true, tolerance: 0.1);
      steerToward(ctrl, 5.2, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 4.5, 8.3, settle: true, tolerance: 0.15);
      for (var i = 0; i < 200 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 4.5, 10.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 5.5, 11.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 5C Wind Tunnel Squeeze launches light Shrink through D_TIMED & crack', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_5c_wind_squeeze.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 3.3, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      steerToward(ctrl, 1.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 13.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 13.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 6.5, settle: true, tolerance: 0.15);
      // Normal trips TW_gate at x=2.0 -> picks up Shrink at (3.3, 6.5) -> rockets through D_TIMED!
      steerToward(ctrl, 3.3, 6.5, tolerance: 0.2);
      expect(ctrl.doorStates['D_TIMED']!.isOpen, isTrue);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 11.5, 6.5, tolerance: 0.2);
      expect(ctrl.ball.x, greaterThan(10.8));
      steerToward(ctrl, 11.5, 8.2, settle: true, tolerance: 0.1);
      steerToward(ctrl, 11.5, 9.5, settle: true, tolerance: 0.1);
      steerToward(ctrl, 13.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 6B Ping, Wait, Pong crosses two pits obeying Bounce cooldown', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_6b_cooldown_rhythm.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.bounce), isTrue);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 14.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 14.5, 8.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      ctrl.startRun2();
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.bounce);
      while (!ctrl.ball.isBounceReady) {
        ctrl.stepTick();
      }
      // Clear bumper_hop1 top corner at (1.9, 4.5), then move south to (1.9, 6.2) and bump west -> hops pit_1!
      steerToward(ctrl, 1.9, 4.5, settle: true, tolerance: 0.12);
      steerToward(ctrl, 1.9, 6.2, settle: true, tolerance: 0.12);
      ctrl.keyboardOverride = const InputVector(-1.0, 0.0);
      for (var i = 0; i < 40 && !ctrl.ball.isBounceBoosted; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.ball.isBounceBoosted, isTrue);
      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      while (ctrl.ball.isBounceBoosted) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      while (ctrl.ball.bounceCooldownTicks > 0) {
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      expect(ctrl.ball.x, greaterThan(4.6));

      // Walk north around bumper_mid (x=6.0..6.4, y=5..7.5) to its east side, then bump west -> hops pit_2!
      steerToward(ctrl, 5.4, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.0, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.0, 6.2, settle: true, tolerance: 0.15);
      ctrl.keyboardOverride = const InputVector(-1.0, 0.0);
      for (var i = 0; i < 40 && !ctrl.ball.isBounceBoosted; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.ball.isBounceBoosted, isTrue);
      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 30; i++) {
        ctrl.stepTick();
      }
      steerToward(ctrl, 14.5, 8.5, maxTicks: 160);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 6C Velocity Slingshot uses Glide -> Bounce combo to clear 4-wide pit', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_6c_velocity_slingshot.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: drop cleanly through (1.5, 3.5), place Glide at (2.5, 7.5) & Bounce at (10.5, 8.5),
      // return safely NORTH of A1..A3 (y=4.5) so Run 1 never gets pushed into pit_abyss, exit via D_R1
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);
      steerToward(ctrl, 10.5, 8.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.bounce), isTrue);
      steerToward(ctrl, 10.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 18.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 18.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      // Run 2: grab Glide -> build arrow speed through A1..A3 -> grab Bounce ->
      // slingshot off bumper_super across the 3.5-wide pit_abyss to E!
      ctrl.startRun2();
      steerToward(ctrl, 1.5, 2.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);

      steerToward(ctrl, 10.5, 8.2, tolerance: 0.25);
      expect(ctrl.activeEffect, DiceEffect.bounce);
      expect(ctrl.ball.speed, greaterThan(11.0));
      steerToward(ctrl, 12.2, 8.7, maxTicks: 25);
      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      while (ctrl.ball.isBounceBoosted) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      steerToward(ctrl, 17.5, 6.0, settle: true, tolerance: 0.25);
      steerToward(ctrl, 18.5, 9.5, maxTicks: 160);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });
}
