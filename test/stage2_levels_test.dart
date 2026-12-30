import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/data/level_catalog.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/game_state.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_definition.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/maze/level_serializer.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';
import 'package:pm_uas/game/mechanics/moving_wall_state.dart';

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

  /// Pushes toward (tx, ty) until [done] returns true (or [maxTicks] elapse).
  bool pushUntil(
    GameController ctrl,
    double tx,
    double ty,
    bool Function() done, {
    int maxTicks = 300,
  }) {
    for (var i = 0; i < maxTicks; i++) {
      if (ctrl.status != PlayStatus.playing) break;
      if (done()) {
        ctrl.keyboardOverride = InputVector.zero;
        return true;
      }
      final dx = tx - ctrl.ball.x;
      final dy = ty - ctrl.ball.y;
      final dist = math.sqrt(dx * dx + dy * dy);
      ctrl.keyboardOverride =
          dist < 1e-6 ? InputVector.zero : InputVector(dx / dist, dy / dist);
      ctrl.stepTick();
    }
    ctrl.keyboardOverride = InputVector.zero;
    return done();
  }

  void waitTicks(GameController ctrl, int ticks) {
    ctrl.keyboardOverride = InputVector.zero;
    for (var i = 0; i < ticks; i++) {
      if (ctrl.status != PlayStatus.playing) break;
      ctrl.stepTick();
    }
  }

  LevelDefinition load(String file) =>
      LevelLoader.fromJsonString(File('assets/levels/$file').readAsStringSync());

  group('Catalog and validation for all levels (01, 1B, 2A-6C, 07-15)', () {
    test('catalog lists 26 chambers in order and every file validates', () {
      expect(LevelCatalog.entries.length, 26);
      for (var i = 0; i < LevelCatalog.entries.length; i++) {
        final entry = LevelCatalog.entries[i];
        expect(entry.order, i + 1);
        final level = LevelLoader.fromJsonString(
          File(entry.assetPath).readAsStringSync(),
        );
        expect(level.id, entry.id);
        expect(level.order, entry.order);
        final result = LevelSerializer.validate(level);
        expect(result.errors, isEmpty, reason: '${entry.id}: ${result.errors}');
        // Run 1 uses the normal ball only.
        expect(level.dicePlacementPoolSize, greaterThanOrEqualTo(2));
      }
    });

    test('new levels introduce the intended objects', () {
      final l6 = load('level_6a_first_ricochet.json');
      expect(l6.walls.where((w) => w.bouncy).length, 2);
      final l7 = load('level_7_through_the_barrier.json');
      expect(l7.walls.where((w) => w.isBarrier && w.phaseCompatible).length, 1);
      final l10 = load('level_10_a_wall_that_helps.json');
      expect(l10.movingWalls.length, 2);
      expect(l10.movingWalls.every((m) => !m.bouncy), isTrue);
    });
  });
  group('Stage II level 6A - First Ricochet', () {
    const file = 'level_6a_first_ricochet.json';

    void run1(GameController ctrl) {
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.bounce), isTrue);
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 7.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);
    }

    test('Run 1 is solvable with the normal ball', () {
      final ctrl = GameController(level: load(file));
      run1(ctrl);
    });

    test('Run 2: Normal falls into the gap, placed Bounce hops it via the pad', () {
      final level = load(file);

      // Without Bounce: walking straight at the pit must fail.
      final plain = GameController(level: level);
      steerToward(plain, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(plain, 11.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(plain, 11.5, 7.5);
      plain.startRun2();
      steerToward(plain, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(plain, 2.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(plain, 9.5, 6.5, maxTicks: 300);
      expect(plain.falls, greaterThan(0));

      final ctrl = GameController(level: level);
      run1(ctrl);
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.bounce);

      // Build east speed near y=8.25 right up to pit edge, graze bumper_launch near x~5.6, and arc across pit_gap.
      steerToward(ctrl, 2.0, 8.15, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.45, 8.22, tolerance: 0.12);
      final bounced = pushUntil(
        ctrl,
        6.1,
        8.9,
        () => ctrl.ball.isBounceBoosted,
      );
      expect(bounced, isTrue);
      steerToward(ctrl, 9.5, 7.5, maxTicks: 120, tolerance: 0.3);
      expect(ctrl.falls, 0);
      steerToward(ctrl, 11.5, 7.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Bounce boost window is 24 ticks, triggers on ordinary walls too, and enters cooldown', () {
      final ctrl = GameController(level: load(file));
      run1(ctrl);
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      // Ordinary grid wall (north wall of pit room is y=4) triggers bounce immediately when ready.
      steerToward(ctrl, 4.5, 5.4, settle: true, tolerance: 0.2);
      final wallBounced = pushUntil(ctrl, 4.5, 3.0, () => ctrl.ball.isBounceBoosted, maxTicks: 40);
      expect(wallBounced, isTrue);
      while (ctrl.ball.isBounceBoosted || ctrl.ball.bounceCooldownTicks > 0) {
        ctrl.stepTick();
      }
      // Bouncy practice pad on the west wall: boost starts, lasts 24 ticks, then cools down.
      steerToward(ctrl, 2.5, 6.5, settle: true, tolerance: 0.2);
      final hit = pushUntil(ctrl, 0.5, 6.5, () => ctrl.ball.isBounceBoosted);
      expect(hit, isTrue);
      // Stay safely west of pit_gap while observing the exact 24-tick window & cooldown start.
      ctrl.keyboardOverride = const InputVector(-0.3, 0.0);
      var ticks = 0;
      while (ctrl.ball.isBounceBoosted && ticks < 100) {
        ctrl.stepTick();
        ticks++;
      }
      expect(ticks, 24);
      expect(ctrl.falls, 0);
      expect(ctrl.ball.bounceCooldownTicks, ctrl.config.bounceCooldownTicks);
    });
  });

  group('Stage II level 7 - Through the Barrier', () {
    const file = 'level_7_through_the_barrier.json';

    void run1(GameController ctrl) {
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 130);
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.phase), isTrue);
      steerToward(ctrl, 11.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 7.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);
    }

    test('Run 1 is solvable with the normal ball', () {
      run1(GameController(level: load(file)));
    });

    test('Run 2: Phase passes the barrier only; walls and pit still apply', () {
      final level = load(file);
      expect(level.walls.where((w) => w.isBarrier).length, 1);

      // Normal ball cannot pass the barrier.
      final plain = GameController(level: level);
      steerToward(plain, 2.5, 2.5, settle: true, tolerance: 0.15);
      waitTicks(plain, 130);
      steerToward(plain, 11.5, 2.5, settle: true, tolerance: 0.2);
      steerToward(plain, 11.5, 7.5);
      plain.startRun2();
      steerToward(plain, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(plain, 6.5, 6.0, maxTicks: 120, tolerance: 0.1);
      expect(plain.ball.y, lessThan(4.0));

      final ctrl = GameController(level: level);
      run1(ctrl);
      ctrl.startRun2();
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.phase);

      // Ordinary wall beside the barrier still blocks Phase.
      steerToward(ctrl, 4.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 4.5, 5.5, maxTicks: 90, tolerance: 0.1);
      expect(ctrl.ball.y, lessThan(4.0));

      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 5.5, settle: true, tolerance: 0.2);
      expect(ctrl.ball.y, greaterThan(4.9));
      steerToward(ctrl, 8.5, 5.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 8.5, 7.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 9.5, 7.5, settle: true, tolerance: 0.2);
      for (var i = 0; i < 400 && !ctrl.doorStates['D1']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D1']!.isOpen, isTrue);
      steerToward(ctrl, 11.5, 7.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Run 2: Phase does not save you from the pit', () {
      final level = load(file);
      final ctrl = GameController(level: level);
      run1(ctrl);
      ctrl.startRun2();
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 5.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 6.5, 7.5, maxTicks: 120, tolerance: 0.2);
      expect(ctrl.falls, greaterThan(0));
    });
  });

  group('Stage III level 8 - Three Keys', () {
    const file = 'level_8_three_keys.json';

    void completeRun1WithAllFourDice(GameController ctrl) {
      // Press Hub timed plate (7,7) -> (6.5, 6.5) to pause North d1 wind, dash to d2 (5.5, 3.5) and place Grow (#4).
      steerToward(ctrl, 6.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.isTargetDisabled('A_NORTH'), isTrue);
      steerToward(ctrl, 7.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.5, 3.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);

      // Return to Hub and place North Sticky (#1), West Shrink (#2), East Glide (#3).
      steerToward(ctrl, 5.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);

      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);

      // Step around closed D_EXIT (8,8) via (7.5, 7.5) -> (10.5, 7.5).
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);

      // Exit via E (8.5, 8.5) (D_EXIT is openInRun1: true).
      steerToward(ctrl, 8.5, 8.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
    }

    test('Run 1 presses hub plate, places 4 dice, and exits at E (9,9)', () {
      final ctrl = GameController(level: load(file));
      completeRun1WithAllFourDice(ctrl);
    });

    test('Normal ball cannot bypass West slit, East timed door, or active North wind', () {
      final level = load(file);

      // West slit check with Normal
      final westCtrl = GameController(level: level);
      westCtrl.startRun2();
      steerToward(westCtrl, 4.5, 8.5, settle: true, tolerance: 0.15);
      steerToward(westCtrl, 2.0, 8.5, maxTicks: 160, tolerance: 0.15);
      expect(westCtrl.ball.x, greaterThan(3.0));

      // East timed door check with Normal running from Hub west wall
      final eastCtrl = GameController(level: level);
      eastCtrl.startRun2();
      steerToward(eastCtrl, 6.5, 7.5, settle: true, tolerance: 0.15);
      eastCtrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 90; i++) {
        eastCtrl.stepTick();
      }
      eastCtrl.keyboardOverride = InputVector.zero;
      expect(eastCtrl.ball.x, lessThan(14.8));

      // North active wind check with Normal (arrows enabled)
      final northCtrl = GameController(level: level);
      northCtrl.startRun2();
      steerToward(northCtrl, 7.5, 4.6, maxTicks: 90, tolerance: 0.15);
      northCtrl.keyboardOverride = const InputVector(-1.0, 0.0);
      for (var i = 0; i < 120 && northCtrl.falls == 0; i++) {
        northCtrl.stepTick();
      }
      northCtrl.keyboardOverride = InputVector.zero;
      expect(northCtrl.falls, greaterThan(0));
    });

    test('Run 2 solves West (Shrink), East (Glide), & North (Anchor 1->4) and exits at (9,9)', () {
      final ctrl = GameController(level: load(file));
      completeRun1WithAllFourDice(ctrl);

      ctrl.startRun2();

      // 1. West wing: Shrink -> 0.40 slit -> tripwire -> permanent latch L_WEST
      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 4.5, 8.5, settle: true, tolerance: 0.06);
      steerToward(ctrl, 1.5, 8.5, settle: true, tolerance: 0.12);
      expect(ctrl.plateStates['L_WEST']!.isPressed, isTrue);
      steerToward(ctrl, 4.5, 8.5, settle: true, tolerance: 0.08);
      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);

      // 2. East wing: Glide -> Hub run-up -> beat timed D_EAST -> permanent latch L_EAST
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);
      steerToward(ctrl, 6.6, 7.5, settle: true, tolerance: 0.1);
      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 75; i++) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      expect(ctrl.ball.x, greaterThan(14.8), reason: 'Glide must beat D_EAST before 0.26s closes');
      steerToward(ctrl, 15.5, 8.0, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['L_EAST']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_EAST']!.isOpen, isTrue);
      steerToward(ctrl, 9.5, 7.5, settle: true, tolerance: 0.15);

      // 3. North wing (Anchor combo): Sticky ignores d1 arrows -> Grow crosses 1x9 pit -> L_NORTH
      steerToward(ctrl, 7.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);
      steerToward(ctrl, 7.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.5, 3.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      steerToward(ctrl, 5.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 1.5, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['L_NORTH']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_EXIT']!.isOpen, isTrue);

      // Return to Hub as Grow (crosses 1x9 pit & returns through North doorway) -> Exit (9,9)
      steerToward(ctrl, 5.5, 1.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 5.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 8.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 8.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });

  group('Stage III level 9 - The Long Safe Way', () {
    const file = 'level_9_the_long_safe_way.json';

    void completeRun1(GameController ctrl) {
      // Spawn (6.5, 9.5) -> West Phase (#6) at (6.5, 7.5), North Shrink (#2) at (7.5, 6.5)
      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.phase), isTrue);
      steerToward(ctrl, 7.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);

      // Enter North pocket via (7.5, 5.5) -> (6.5, 4.5) -> (6.5, 3.5) -> (8.5, 3.5) -> (8.5, 4.5) place Glide (#3)
      steerToward(ctrl, 7.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 4.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);

      // Return to Hub avoiding pit_hub_2x2 (8..10, 6..8): (7.5, 5.5) -> (7.5, 7.5) -> (7.5, 9.5) -> (10.5, 9.5) -> (10.5, 7.5)
      steerToward(ctrl, 8.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);

      // Exit via E (8.5, 8.5) (D_EXIT is openInRun1: true).
      steerToward(ctrl, 9.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 8.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
    }

    test('pit & geometry rules: Hub 2x2 is Grow-fatal, East/South 1xN are Grow-safe', () {
      final level = load(file);
      expect(level.pits.firstWhere((p) => p.id == 'pit_hub_2x2').isGrowSafe, isFalse);
      expect(level.pits.firstWhere((p) => p.id == 'pit_east_1x5').isGrowSafe, isTrue);
      expect(level.pits.firstWhere((p) => p.id == 'pit_south_1x3').isGrowSafe, isTrue);
    });

    test('Run 1 places 4 dice around pit_hub_2x2 and exits at E (9,9)', () {
      final ctrl = GameController(level: load(file));
      completeRun1(ctrl);
    });

    test('Normal ball fails North timed door D_NORTH, West barrier, and East 1x5 pit', () {
      final level = load(file);

      // Normal fails North Slingshot timed door
      final nCtrl = GameController(level: level);
      nCtrl.startRun2();
      steerToward(nCtrl, 7.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(nCtrl, 6.2, 4.5, settle: true, tolerance: 0.15);
      nCtrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 80; i++) {
        nCtrl.stepTick();
      }
      nCtrl.keyboardOverride = InputVector.zero;
      expect(nCtrl.ball.x, lessThan(13.8), reason: 'Normal must not beat 0.35s D_NORTH without Slingshot');

      // Normal blocked by West barrier
      final wCtrl = GameController(level: level);
      wCtrl.startRun2();
      steerToward(wCtrl, 4.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(wCtrl, 1.5, 7.5, maxTicks: 150, tolerance: 0.15);
      expect(wCtrl.ball.x, greaterThan(3.5));

      // Normal falls in East 1x5 pit
      final eCtrl = GameController(level: level);
      eCtrl.startRun2();
      steerToward(eCtrl, 10.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(eCtrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(eCtrl, 13.5, 7.5, maxTicks: 180, tolerance: 0.15);
      expect(eCtrl.falls, greaterThan(0));
    });

    test('Run 2 solves West (Phase), North (Slingshot 2->3), & East (Grow) and exits at (9,9)', () {
      final ctrl = GameController(level: load(file));
      completeRun1(ctrl);

      ctrl.startRun2();

      // 1. West long corridor as Phase (#6)
      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.phase);
      steerToward(ctrl, 4.5, 7.5, settle: true, tolerance: 0.15);
      // Pass barrier_west_1 (x=3, y=7..8) -> go around TW_WEST_TOP (x=2.2, y=6..9) via y=9.5
      steerToward(ctrl, 2.7, 8.5, settle: true, tolerance: 0.1);
      steerToward(ctrl, 2.7, 9.6, settle: true, tolerance: 0.1);
      steerToward(ctrl, 1.5, 9.6, settle: true, tolerance: 0.15);
      // Down long SW shaft -> skirt under TW_WEST_BOT via y=15.4 -> barrier_west_2 -> L_WEST
      steerToward(ctrl, 1.5, 15.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 15.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 14.5, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['L_WEST']!.isPressed, isTrue);
      // Walk back to Hub
      steerToward(ctrl, 6.5, 15.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 15.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 9.6, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.7, 9.6, settle: true, tolerance: 0.1);
      steerToward(ctrl, 2.7, 8.5, settle: true, tolerance: 0.1);
      steerToward(ctrl, 4.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 7.5, settle: true, tolerance: 0.15);

      // 2. North long Slingshot corridor (Shrink #2 -> A_N1 -> Glide #3 -> TW_N_DOOR -> D_NORTH)
      steerToward(ctrl, 7.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 7.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.2, 4.5, settle: true, tolerance: 0.15);
      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 80; i++) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      expect(ctrl.activeEffect, DiceEffect.glide);
      expect(ctrl.ball.x, greaterThan(13.8), reason: 'Slingshot (2->3) must clear timed D_NORTH');
      // Brake in open columns 15-16 (14..15) and press L_NORTH
      steerToward(ctrl, 15.5, 1.5, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['L_NORTH']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_NORTH']!.isOpen, isTrue);
      // Return around A_N1 via return pocket (8.5, 3.5 -> 6.5, 3.5 -> 6.5, 4.5) and avoid pit_hub_2x2
      steerToward(ctrl, 14.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 4.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 9.5, settle: true, tolerance: 0.15);

      // 3. East long Grow corridor (#4) across 1x5 pit, weak walls, 1x3 pit -> heavy L_EAST
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      steerToward(ctrl, 12.5, 7.5, settle: true, tolerance: 0.15);
      final mwEastY = ctrl.movingWallStates['MW_EAST']!.currentRect.y;
      final eastY = mwEastY > 7.8 ? 6.55 : 9.8;
      steerToward(ctrl, 12.5, eastY, settle: true, tolerance: 0.15);
      steerToward(ctrl, 15.4, eastY, maxTicks: 600, settle: true, tolerance: 0.2);
      steerToward(ctrl, 15.4, 15.2, maxTicks: 800, settle: true, tolerance: 0.2);
      steerToward(ctrl, 11.5, 15.2, maxTicks: 600, settle: true, tolerance: 0.2);
      final mwSouthY = ctrl.movingWallStates['MW_SOUTH']!.currentRect.y;
      final bypassY = mwSouthY > 14.0 ? 13.5 : 15.5;
      steerToward(ctrl, 11.5, bypassY, maxTicks: 200, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.2, bypassY, maxTicks: 400, settle: true, tolerance: 0.15);
      steerToward(ctrl, 8.5, 15.0, maxTicks: 300, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['L_EAST']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_EXIT']!.isOpen, isTrue);

      // Return along long corridor back to Hub & enter Exit (9,9) -> (8.5, 8.5)
      steerToward(ctrl, 9.2, bypassY, maxTicks: 300, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, bypassY, maxTicks: 400, settle: true, tolerance: 0.2);
      steerToward(ctrl, 15.4, 15.2, maxTicks: 600, settle: true, tolerance: 0.2);
      final retEastY =
          ctrl.movingWallStates['MW_EAST']!.currentRect.y > 7.8 ? 6.55 : 9.8;
      steerToward(ctrl, 15.4, retEastY, maxTicks: 800, settle: true, tolerance: 0.2);
      steerToward(ctrl, 12.5, retEastY, maxTicks: 600, settle: true, tolerance: 0.2);
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 10.5, 9.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 8.5, 9.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 8.5, 8.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });

  group('Stage III level 10 - A Wall That Helps', () {
    const file = 'level_10_a_wall_that_helps.json';

    MovingWallState plunger(GameController c) =>
        c.movingWallStates['MW_PLUNGER']!;

    /// Normal-ball dodge into the side pocket while the plunger is at the bottom.
    void enterPocket(GameController ctrl, {DiceEffect? placeInPocket}) {
      steerToward(ctrl, 11.5, 3.5, settle: true, tolerance: 0.2);
      expect(
        pushUntil(ctrl, 11.5, 3.5, () => plunger(ctrl).currentRect.y >= 7.5,
            maxTicks: 600),
        isTrue,
      );
      steerToward(ctrl, 11.5, 6.4, settle: true, tolerance: 0.2);
      steerToward(ctrl, 12.5, 6.5, settle: true, tolerance: 0.15);
      if (placeInPocket != null) {
        expect(ctrl.placeDiceTile(placeInPocket), isTrue);
      }
    }

    /// Full Run 1: Sticky before the ferry, [pocketEffect] in the pocket.
    void run1Full(GameController ctrl, DiceEffect? pocketEffect) {
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);
      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      enterPocket(ctrl, placeInPocket: pocketEffect);
      // Let the plunger pass north, then follow it down through the corridor.
      pushUntil(ctrl, 12.5, 6.5, () => plunger(ctrl).currentRect.y <= 4.6,
          maxTicks: 600);
      steerToward(ctrl, 11.5, 6.5, tolerance: 0.2, maxTicks: 40);
      steerToward(ctrl, 11.5, 12.5, maxTicks: 600, tolerance: 0.3);
      steerToward(ctrl, 11.5, 14.5, maxTicks: 200, tolerance: 0.3);
      steerToward(ctrl, 13.5, 16.5, maxTicks: 300);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);
    }

    /// Pocket -> step out in front of the plunger -> run south to the door.
    void laneB(GameController ctrl) {
      enterPocket(ctrl);
      pushUntil(ctrl, 12.5, 6.5, () => plunger(ctrl).currentRect.y <= 4.5,
          maxTicks: 600);
      for (var i = 0; i < 400 && ctrl.status == PlayStatus.playing; i++) {
        if (ctrl.ball.y < 7.0 && ctrl.ball.x > 12.0) {
          ctrl.keyboardOverride = const InputVector(-1.0, 0.3);
        } else {
          final dx = 11.5 - ctrl.ball.x;
          ctrl.keyboardOverride = InputVector(dx.clamp(-1.0, 1.0) * 0.8, 1.0);
        }
        ctrl.stepTick();
        if (ctrl.ball.y >= 13.0 || (ctrl.ball.y > 12.6 && ctrl.ball.speed < 0.05)) {
          break;
        }
      }
      ctrl.keyboardOverride = InputVector.zero;
    }

    test('Run 1 is solvable by dodging the plunger in the pocket', () {
      final ctrl = GameController(level: load(file));
      run1Full(ctrl, DiceEffect.glide);
    });

    test('Lane B: plunger launches Glide through timed door D_B', () {
      final ctrl = GameController(level: load(file));
      run1Full(ctrl, DiceEffect.glide);
      ctrl.startRun2();
      laneB(ctrl);
      expect(ctrl.activeEffect, DiceEffect.glide);
      expect(ctrl.ball.y, greaterThanOrEqualTo(13.0));
      steerToward(ctrl, 11.5, 14.5, settle: true, tolerance: 0.3, maxTicks: 300);
      steerToward(ctrl, 13.5, 16.5, maxTicks: 400);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Lane B: the normal ball cannot beat the timed door', () {
      final ctrl = GameController(level: load(file));
      run1Full(ctrl, null);
      ctrl.startRun2();
      laneB(ctrl);
      expect(ctrl.activeEffect, DiceEffect.none);
      expect(ctrl.ball.y, lessThan(13.0));
      expect(ctrl.doorStates['D_B']!.isOpen, isFalse);
    });

    test('Lane A: Sticky rides MW_FERRY across the pit', () {
      final ctrl = GameController(level: load(file));
      run1Full(ctrl, DiceEffect.glide);
      ctrl.startRun2();

      steerToward(ctrl, 2.5, 3.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 2.2, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.sticky);

      final ferry = ctrl.movingWallStates['MW_FERRY']!;
      for (var i = 0; i < 600; i++) {
        if (ferry.currentRect.x <= 2.2 && ferry.vx >= 0) break;
        ctrl.stepTick();
      }
      for (var i = 0; i < 120 && !ctrl.ball.isAttached; i++) {
        steerToward(
          ctrl,
          ferry.currentRect.x + ferry.currentRect.w * 0.5,
          ferry.currentRect.y - 0.1,
          maxTicks: 10,
          tolerance: 0.05,
        );
      }
      expect(ctrl.ball.isAttached, isTrue);

      for (var i = 0; i < 450; i++) {
        if (ferry.currentRect.x >= 8.35 ||
            (!ctrl.ball.isAttached && ctrl.ball.x >= 8.2)) {
          break;
        }
        ctrl.stepTick();
      }
      expect(ctrl.falls, 0);
      if (ctrl.ball.isAttached) {
        ctrl.keyboardOverride = const InputVector(0.0, -1.0);
        waitTicks(ctrl, 15);
      }
      // Ferry returns west after its pause; then walk down the south corridor.
      steerToward(ctrl, 8.8, 5.9, settle: true, tolerance: 0.2);
      for (var i = 0; i < 300 && ferry.currentRect.x > 6.5; i++) {
        ctrl.stepTick();
      }
      steerToward(ctrl, 8.8, 9.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 8.8, 12.5, settle: true, tolerance: 0.3);
      steerToward(ctrl, 8.8, 14.5, settle: true, tolerance: 0.3);
      steerToward(ctrl, 13.5, 16.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });

  group('Stage III & IV levels 11-15', () {
    test('Level 11 Weight of a Ghost requires Ghost dwell plates in sequence + Grow heavy plate', () {
      final ctrl = GameController(level: load('level_11_weight_of_a_ghost.json'));

      // Run 1: hold G1 ~2.0s, hold G2 ~2.8s, pass D_ENTER (6.5,5), place Grow at (9.5,6.5), exit
      steerToward(ctrl, 3.55, 2.75, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 130); // ~2.17s > 1.8s
      steerToward(ctrl, 9.25, 2.75, settle: true, tolerance: 0.15);
      waitTicks(ctrl, 240); // ~4.0s dwell for generous Run 2 exit window
      steerToward(ctrl, 6.5, 4.3, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 6.5, 8.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.insufficientDwellPlates, isEmpty);

      // Run 2: wait at D_ENTER until Ghost holds G1, slip down -> grab Grow -> press HVY -> cross D_EXIT -> E
      ctrl.startRun2();
      steerToward(ctrl, 6.5, 4.3, settle: true, tolerance: 0.15);
      for (var i = 0; i < 400 && !ctrl.doorStates['D_ENTER']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D_ENTER']!.isOpen, isTrue);

      steerToward(ctrl, 6.5, 6.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.5, 6.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      steerToward(ctrl, 3.2, 7.0, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['P_HVY']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_FINAL']!.isOpen, isTrue);

      steerToward(ctrl, 6.5, 7.3, settle: true, tolerance: 0.15);
      for (var i = 0; i < 500 && !ctrl.doorStates['D_EXIT']!.isOpen; i++) {
        ctrl.stepTick();
      }
      expect(ctrl.doorStates['D_EXIT']!.isOpen, isTrue);

      steerToward(ctrl, 6.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 12 Don\'t Stop Here combines Glide timed door speed with Sticky arrow brake', () {
      final ctrl = GameController(level: load('level_12_dont_stop_here.json'));

      // Run 1: place Glide at (2, 2), pass open D_RACE, place Sticky at (12.5, 3.5), exit bottom-left
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.glide), isTrue);
      steerToward(ctrl, 12.5, 2.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 12.5, 3.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.sticky), isTrue);
      steerToward(ctrl, 12.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 1.5, 8.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);

      // Run 2: grab Glide -> arrow boost clears 0.9s D_RACE -> grab Sticky at (12.5, 3.5) -> walk past Run-2 A_DANGER -> E
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 2.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.glide);

      ctrl.keyboardOverride = const InputVector(1.0, 0.0);
      for (var i = 0; i < 200 && ctrl.ball.x < 11.8; i++) {
        ctrl.stepTick();
      }
      ctrl.keyboardOverride = InputVector.zero;
      expect(ctrl.ball.x, greaterThan(11.0));

      steerToward(ctrl, 12.5, 3.5, settle: true, tolerance: 0.25);
      expect(ctrl.activeEffect, DiceEffect.sticky);
      steerToward(ctrl, 12.5, 7.5, settle: true, tolerance: 0.2);
      steerToward(ctrl, 1.5, 8.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 13 A Very Narrow Escape uses Shrink for slit+laser then Grow for heavy plate+5x1 pit', () {
      final ctrl = GameController(level: load('level_13_very_narrow_escape.json'));

      // Run 1: place Shrink at (1.5, 2.0), pass D_R1 (6.5, 3), place Grow at (3.5, 5.0), pass D_EXIT -> around pit -> E
      steerToward(ctrl, 1.5, 2.0, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      steerToward(ctrl, 6.5, 2.2, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 5.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 3.5, 5.0, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 10.5, 5.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);

      // Run 2: Shrink passes 0.4 slit & laser -> shift to Grow -> press P_HVY -> cross 5x1 pit -> E
      ctrl.startRun2();
      steerToward(ctrl, 1.5, 2.0, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 1.5, 5.0, settle: true, tolerance: 0.15);
      expect(ctrl.falls, 0);

      steerToward(ctrl, 3.5, 5.0, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      steerToward(ctrl, 8.7, 5.0, settle: true, tolerance: 0.15);
      expect(ctrl.plateStates['P_HVY']!.isPressed, isTrue);
      expect(ctrl.doorStates['D_EXIT']!.isOpen, isTrue);

      steerToward(ctrl, 10.5, 7.3, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 7.3, settle: true, tolerance: 0.15);
      steerToward(ctrl, 6.5, 9.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 14 The Bounce Is the Key hops pit_1+wind and pit_2 using Bounce arc + cooldown', () {
      final ctrl = GameController(level: load('level_14_bounce_is_the_key.json'));

      // Run 1: place Bounce at (2.0, 5.5), go up & right through open D_R1 (11.5, 2) -> E
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.bounce), isTrue);
      steerToward(ctrl, 2.5, 2.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 2.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 12.5, 9.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);

      // Run 2: grab Bounce at (2.0, 5.5), bounce west off bumper_1 across pit_1 & wind -> wait cooldown -> bounce off bumper_2 across pit_2 -> E
      ctrl.startRun2();
      steerToward(ctrl, 2.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.bounce);

      steerToward(ctrl, 2.0, 6.2, settle: true, tolerance: 0.15);
      final bounced1 = pushUntil(
        ctrl,
        1.1,
        6.2,
        () => ctrl.ball.isBounceBoosted,
      );
      expect(bounced1, isTrue);
      steerToward(ctrl, 5.2, 6.2, maxTicks: 120, tolerance: 0.25);
      waitTicks(ctrl, 40);
      expect(ctrl.ball.x, greaterThan(4.4));
      expect(ctrl.falls, 0);

      steerToward(ctrl, 5.8, 4.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.6, 4.4, settle: true, tolerance: 0.15);
      steerToward(ctrl, 7.6, 6.2, settle: true, tolerance: 0.15);
      final bounced2 = pushUntil(
        ctrl,
        6.5,
        6.2,
        () => ctrl.ball.isBounceBoosted,
      );
      expect(bounced2, isTrue);
      steerToward(ctrl, 11.5, 6.2, maxTicks: 120, tolerance: 0.25);
      expect(ctrl.ball.x, greaterThan(10.6));
      expect(ctrl.falls, 0);

      steerToward(ctrl, 12.5, 9.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });

    test('Level 15 The Wrong Profile crosses 5x1 pit as Grow, then shrinks through 0.4 slit', () {
      final ctrl = GameController(level: load('level_15_the_wrong_profile.json'));

      // Run 1: place Grow at (2.0, 5.5), pass D_R1 (10.5, 3), place Shrink at (9.5, 5.5), pass D_R1_EXIT -> E
      steerToward(ctrl, 2.0, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.grow), isTrue);
      steerToward(ctrl, 2.0, 2.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 2.0, settle: true, tolerance: 0.15);
      steerToward(ctrl, 10.5, 5.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 9.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.placeDiceTile(DiceEffect.shrink), isTrue);
      steerToward(ctrl, 10.5, 7.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 10.5);
      expect(ctrl.status, PlayStatus.run1CompletePrompt);
      expect(ctrl.falls, 0);

      // Run 2: grab Grow -> cross 5x1 pit -> confirm Grow cannot enter 0.4 slit -> grab Shrink -> squeeze slit -> E
      ctrl.startRun2();
      steerToward(ctrl, 2.0, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.grow);
      steerToward(ctrl, 8.6, 5.5, settle: true, tolerance: 0.2);
      expect(ctrl.falls, 0);

      // Confirm Grow is blocked at y=8 slit
      steerToward(ctrl, 5.5, 7.5, settle: true, tolerance: 0.15);
      ctrl.keyboardOverride = const InputVector(0.0, 1.0);
      waitTicks(ctrl, 40);
      ctrl.keyboardOverride = InputVector.zero;
      expect(ctrl.ball.y, lessThan(8.2));

      // Grab Shrink at (9.5, 5.5) -> pass slit & TW_EXIT -> E
      steerToward(ctrl, 9.5, 5.5, settle: true, tolerance: 0.15);
      expect(ctrl.activeEffect, DiceEffect.shrink);
      steerToward(ctrl, 5.5, 7.5, settle: true, tolerance: 0.1);
      steerToward(ctrl, 5.5, 10.5, settle: true, tolerance: 0.15);
      steerToward(ctrl, 11.5, 10.5);
      expect(ctrl.falls, 0);
      expect(ctrl.status, PlayStatus.levelComplete);
    });
  });
}
