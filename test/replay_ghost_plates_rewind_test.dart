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
        // PD-style damping to stop cleanly on plates without overshooting.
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

  group('Recording, Ghost, Plates, Doors & Rewind', () {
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
      // Stand on P1 for 2 seconds (120 ticks)
      steerToward(ctrl, 2.5, 1.5, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 130);
      expect(ctrl.plateStates['P1']!.maxRecordedDwellSeconds, greaterThanOrEqualTo(1.5));

      // Go through D1 to Exit
      steerToward(ctrl, 4.5, 1.5);
      steerToward(ctrl, 4.5, 4.5);
      steerToward(ctrl, 6.5, 4.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Start Run 2
      ctrl.startRun2();
      expect(ctrl.phase, RunPhase.run2Ghost);
      expect(ctrl.doorStates['D1']!.isOpen, isFalse);

      // Move toward door area while ghost walks onto P1 and opens D1
      steerToward(ctrl, 4.5, 2.5);
      // Wait briefly until Ghost holds P1 open
      for (var i = 0; i < 120 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.plateStates['P1']!.pressedByGhost, isTrue);
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 4.5, 4.5);
      steerToward(ctrl, 6.5, 4.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Checkpoints and rewind restore ball, dice, ghost & recording cleanly', () {
      final level = LevelLoader.fromJson({
        'id': 'cp_test',
        'order': 1,
        'name': 'Checkpoint Test',
        'grid': [
          '##########',
          '#S.......#',
          '#.......E#',
          '##########',
        ],
        'sequence': {
          'effects': ['shrink', 'glide'],
          'loop': false,
        },
        'objects': [
          {'type': 'checkpoint', 'id': 'CP1', 'x': 4.0, 'y': 1.0, 'w': 1.0, 'h': 1.0},
          {
            'type': 'trigger',
            'id': 'T1',
            'x': 6.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'mode': 'sequence', 'once': true},
          },
        ],
      });

      final ctrl = GameController(level: level);
      steerToward(ctrl, 4.5, 1.5);
      expect(ctrl.activeCheckpointId, 'CP1');
      final cpTick = ctrl.tick;
      steerToward(ctrl, 7.5, 1.5);
      expect(ctrl.tick, greaterThan(cpTick));

      // Run 1 rewind is free and truncates recorder
      ctrl.rewindToCheckpoint();
      expect(ctrl.tick, lessThanOrEqualTo(cpTick));
      expect(ctrl.penaltySeconds, 0.0);
      expect(ctrl.recorder.samples.last.tick, ctrl.tick);

      // Complete Run 1 -> start Run 2
      steerToward(ctrl, 8.5, 2.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      ctrl.startRun2();

      // Reach CP1 (still normal effect)
      steerToward(ctrl, 4.5, 1.5);
      final r2CpTick = ctrl.tick;
      expect(ctrl.activeEffect, DiceEffect.none);

      // Trigger Shrink at x=6.5
      steerToward(ctrl, 6.8, 1.5);
      expect(ctrl.activeEffect, DiceEffect.shrink);

      // Rewind in Run 2 adds penalty and restores dice & ghost tick!
      ctrl.rewindToCheckpoint();
      expect(ctrl.tick, lessThanOrEqualTo(r2CpTick));
      expect(ctrl.ghostPlayer!.currentTick, ctrl.tick);
      expect(ctrl.activeCheckpointId, 'CP1');
      expect(ctrl.activeEffect, DiceEffect.none);
      expect(ctrl.penaltySeconds, ctrl.config.run2RewindPenaltySeconds);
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
      ctrl.update(5.0); // large elapsed time while paused must be ignored
      expect(ctrl.tick, tickBeforePause);
      expect(ctrl.ball.x, xBeforePause);

      ctrl.resumeGame();
      expect(ctrl.status, PlayStatus.playing);
    });

    test('Heavy plate requires Grow and low tripwire lets Shrink pass', () {
      final level = LevelLoader.fromJson({
        'id': 'heavy_trip_test',
        'order': 1,
        'name': 'Heavy & Tripwire',
        'grid': [
          '##########',
          '#S......E#',
          '##########',
        ],
        'sequence': {
          'effects': ['shrink', 'grow'],
          'loop': false,
          'startWithFirst': true,
        },
        'objects': [
          {
            'type': 'tripwire',
            'id': 'TW1',
            'x': 3.0,
            'y': 1.0,
            'w': 0.25,
            'h': 1.0,
            'props': {'action': 'reset', 'lowSensor': true},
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
          {
            'type': 'trigger',
            'id': 'T_grow',
            'x': 4.0,
            'y': 1.0,
            'w': 1.0,
            'h': 1.0,
            'props': {'mode': 'sequence', 'once': true},
          },
        ],
      });

      final ctrl = GameController(level: level)..startRun2();
      expect(ctrl.activeEffect, DiceEffect.shrink);

      // Shrink passes straight through lowSensor tripwire at x=3.0 without resetting
      steerToward(ctrl, 4.5, 1.5);
      expect(ctrl.falls, 0);
      expect(ctrl.activeEffect, DiceEffect.grow);

      // Grow presses heavy plate (minWeight 1.8 <= mass 2.5)
      steerToward(ctrl, 5.5, 1.5);
      expect(ctrl.plateStates['P_HVY']!.pressedByPlayer, isTrue);
    });
  });

  group('End-to-end solvability of all three handcrafted MVP levels', () {
    test('Level 1 Tutorial is completable in Run 1 and Run 2', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_1_tutorial.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: step on P1, wait >= 2.0s, go around y=3 island via left gap (1.5, 4.8) -> D1 (5.5, 6.5) -> E
      steerToward(ctrl, 2.6, 2.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 130);
      steerToward(ctrl, 1.5, 4.8);
      steerToward(ctrl, 5.5, 4.8);
      steerToward(ctrl, 5.5, 7.5);
      steerToward(ctrl, 9.5, 7.5);
      steerToward(ctrl, 9.5, 11.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: Ghost holds P1 -> D1 opens -> player goes around y=3 island through D1 to E
      ctrl.startRun2();
      steerToward(ctrl, 1.5, 4.8);
      steerToward(ctrl, 5.5, 5.2);
      for (var i = 0; i < 160 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      steerToward(ctrl, 5.5, 7.5);
      steerToward(ctrl, 9.5, 7.5);
      steerToward(ctrl, 9.5, 11.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 2 The Attic is completable in Run 1 and Run 2', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_2_attic.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: hold P1 >= 2.5s, take x=9.5 hallway down to E=(5.5, 13.5)
      steerToward(ctrl, 2.1, 2.6, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 160);
      steerToward(ctrl, 9.5, 2.3);
      steerToward(ctrl, 9.5, 13.5);
      steerToward(ctrl, 5.5, 13.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: grab Shrink at (3.5, 4.5), squeeze through 0.4 gap at (5.2, 5.5),
      // wait at D1 (5.5, 7.4) until Ghost opens it, grab Bounce at (5.5, 9.5),
      // bounce off y=8 wall downward across pit at y=11 to E=(5.5, 13.5)
      ctrl.startRun2();
      steerToward(ctrl, 2.2, 4.5);
      steerToward(ctrl, 3.5, 4.5);
      expect(ctrl.activeEffect, DiceEffect.shrink);

      steerToward(ctrl, 5.2, 4.5);
      steerToward(ctrl, 5.2, 6.5);
      steerToward(ctrl, 5.5, 7.4);
      for (var i = 0; i < 180 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 5.5, 9.5);
      expect(ctrl.activeEffect, DiceEffect.bounce);

      // Wind up from y=10.3 into the wall at y=8..9 (x=6..8) to bounce downward across pit
      steerToward(ctrl, 6.5, 10.3, settle: true, tolerance: 0.15);
      ctrl.keyboardOverride = const InputVector(0, -1);
      for (var i = 0; i < 60; i++) {
        ctrl.stepTick();
        if (ctrl.ball.vy > 0 && ctrl.ball.boostTimer > 0) break;
      }
      // Steer straight down across pit with Bounce boost!
      ctrl.keyboardOverride = const InputVector(0, 1);
      for (var i = 0; i < 60; i++) {
        ctrl.stepTick();
        if (ctrl.ball.y > 12.2) break;
      }
      expect(ctrl.falls, 0);
      steerToward(ctrl, 5.5, 13.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 3 The Cellar is completable in Run 1 and Run 2', () {
      final level = LevelLoader.fromJsonString(
        File('assets/levels/level_3_cellar.json').readAsStringSync(),
      );
      final ctrl = GameController(level: level);

      // Run 1: hold P1 >= 2.5s, take x=9.5 hallway down to y=14.5 -> E=(2.5, 14.5)
      steerToward(ctrl, 2.1, 2.3);
      waitTicks(ctrl, 160);
      steerToward(ctrl, 9.5, 2.3);
      steerToward(ctrl, 9.5, 14.5);
      steerToward(ctrl, 2.5, 14.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: pass D1 (opened by Ghost on P1) -> Shrink -> under TW_low -> CP1 ->
      // Glide + Arrow -> past Moving Wall -> Sticky -> around pit_mid -> TW_door -> D2 -> Phase -> E!
      ctrl.startRun2();
      steerToward(ctrl, 4.5, 2.5);
      for (var i = 0; i < 180 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);

      steerToward(ctrl, 4.5, 4.5);
      expect(ctrl.activeEffect, DiceEffect.shrink);

      // Pass under low tripwire to CP1 (4.5, 6.5)
      steerToward(ctrl, 4.5, 6.5);
      expect(ctrl.activeCheckpointId, 'CP1');
      expect(ctrl.falls, 0);

      // Grab Glide at (4.5, 7.5), ride arrow into (7.2, 7.5)
      steerToward(ctrl, 4.5, 7.5);
      expect(ctrl.activeEffect, DiceEffect.glide);
      steerToward(ctrl, 7.2, 7.5);
      steerToward(ctrl, 7.2, 10.0);
      expect(ctrl.activeEffect, DiceEffect.sticky);

      // Navigate above pit_mid (y=9.2) to (3.1, 9.2), then down through TW_door (3.1, 10.1)
      steerToward(ctrl, 3.1, 9.2);
      steerToward(ctrl, 3.1, 10.2);
      expect(ctrl.doorStates['D2']!.isOpen, isTrue);

      // Through D2 (2.5, 11.5) -> Phase at (2.5, 12.5) -> straight through B_phase to E (2.5, 14.5)
      steerToward(ctrl, 2.5, 12.5);
      expect(ctrl.activeEffect, DiceEffect.phase);
      steerToward(ctrl, 2.5, 14.5);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });
}
