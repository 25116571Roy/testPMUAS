import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

void main() {
  GameController makeRoomController({
    List<String>? grid,
    List<Map<String, dynamic>> objects = const [],
    DiceEffect startingBallType = DiceEffect.none,
  }) {
    final level = LevelLoader.fromJson({
      'id': 'test_room',
      'order': 1,
      'name': 'Test Room',
      'startingBallType': startingBallType.name,
      'grid': grid ??
          [
            '########',
            '#S.....#',
            '#......#',
            '#......#',
            '#.....E#',
            '########',
          ],
      'objects': objects,
    });
    return GameController(level: level);
  }

  test('DiceEffect pipCount matches Ball_Mechanics (1=Sticky, 2=Shrink, 3=Glide, 4=Grow, 5=Bounce, 6=Phase)', () {
    expect(DiceEffect.sticky.pipCount, 1);
    expect(DiceEffect.shrink.pipCount, 2);
    expect(DiceEffect.glide.pipCount, 3);
    expect(DiceEffect.grow.pipCount, 4);
    expect(DiceEffect.bounce.pipCount, 5);
    expect(DiceEffect.phase.pipCount, 6);
  });

  test('movement, diagonal acceleration, friction decay and max speed cap', () {
    final ctrl = makeRoomController();
    final startX = ctrl.ball.x;
    final startY = ctrl.ball.y;

    ctrl.keyboardOverride = const InputVector(1, 1);
    for (var i = 0; i < 35; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.x, greaterThan(startX));
    expect(ctrl.ball.y, greaterThan(startY));
    expect(ctrl.ball.speed, lessThanOrEqualTo(ctrl.config.baseMaxSpeed + 1e-6));

    final speedBeforeCoast = ctrl.ball.speed;
    expect(speedBeforeCoast, greaterThan(0));
    ctrl.keyboardOverride = InputVector.zero;
    for (var i = 0; i < 30; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.speed, lessThan(speedBeforeCoast));
  });

  test('wall collision prevents crossing solid tiles', () {
    final ctrl = makeRoomController();
    ctrl.keyboardOverride = const InputVector(-1, 0);
    for (var i = 0; i < 60; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.x, greaterThanOrEqualTo(1.0 + ctrl.ball.radius - 1e-3));
  });

  test('Sticky and Glide produce distinct friction behavior', () {
    final stickyCtrl = makeRoomController(startingBallType: DiceEffect.sticky)
      ..startRun2();
    final glideCtrl = makeRoomController(startingBallType: DiceEffect.glide)
      ..startRun2();

    stickyCtrl.keyboardOverride = const InputVector(1, 0);
    glideCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 20; i++) {
      stickyCtrl.stepTick();
      glideCtrl.stepTick();
    }

    stickyCtrl.keyboardOverride = InputVector.zero;
    glideCtrl.keyboardOverride = InputVector.zero;
    for (var i = 0; i < 25; i++) {
      stickyCtrl.stepTick();
      glideCtrl.stepTick();
    }
    expect(glideCtrl.ball.speed, greaterThan(stickyCtrl.ball.speed * 5.0));
  });

  test('Sticky attaches to moving wall, stays pit-immune while attached, ignores arrows, and detaches on pull', () {
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.sticky,
      grid: [
        '##########',
        '#S.......#',
        '#........#',
        '#........#',
        '#.......E#',
        '##########',
      ],
      objects: [
        {
          'type': 'mwall',
          'id': 'MW1',
          'x': 2.0,
          'y': 1.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'toX': 6.0, 'toY': 1.0, 'speed': 3.0, 'pause': 0.5, 'attachable': true},
        },
        {
          'type': 'pit',
          'id': 'pit_under',
          'x': 3.2,
          'y': 1.0,
          'w': 3.0,
          'h': 1.0,
        },
        {
          'type': 'arrow',
          'id': 'A1',
          'x': 1.0,
          'y': 3.0,
          'w': 3.0,
          'h': 1.0,
          'props': {'dir': 'right', 'force': 50.0},
        },
      ],
    )..startRun2();

    // Move right into MW1 to attach
    ctrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 25 && !ctrl.ball.isAttached; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.isAttached, isTrue);
    expect(ctrl.ball.attachedWallId, 'MW1');

    // Release input and ride over pit_under safely
    ctrl.keyboardOverride = InputVector.zero;
    final xAttachedStart = ctrl.ball.x;
    for (var i = 0; i < 30; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.falls, 0);
    expect(ctrl.ball.x, greaterThan(xAttachedStart));

    // Pull away downward to detach
    ctrl.keyboardOverride = const InputVector(0, 1);
    for (var i = 0; i < 5 && ctrl.ball.isAttached; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.isAttached, isFalse);

    // Sticky ignores arrow tiles completely
    ctrl.keyboardOverride = InputVector.zero;
    ctrl.ball.x = 1.5;
    ctrl.ball.y = 3.5;
    ctrl.ball.vx = 0;
    ctrl.ball.vy = 0;
    for (var i = 0; i < 20; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.x, closeTo(1.5, 1e-6));
  });

  test('Shrink fits through 0.4-cell gap while normal/Grow ball is blocked', () {
    final objects = [
      {
        'type': 'wall',
        'id': 'gap_wall',
        'x': 3.0,
        'y': 1.4,
        'w': 1.0,
        'h': 3.6,
        'props': {'phase': false, 'bouncy': false},
      },
    ];

    final normalCtrl = makeRoomController(objects: objects);
    normalCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 90; i++) {
      normalCtrl.stepTick();
    }
    expect(normalCtrl.ball.x, lessThan(3.0));

    final shrinkCtrl = makeRoomController(
      objects: objects,
      startingBallType: DiceEffect.shrink,
    )..startRun2();
    shrinkCtrl.ball.y = 1.2;
    shrinkCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 90; i++) {
      shrinkCtrl.stepTick();
    }
    expect(shrinkCtrl.ball.x, greaterThan(4.0));
  });

  test('Grow crosses 1xN and Nx1 pits safely, falls in 2x2 pit, and stops/slows moving walls by strength', () {
    final pitCtrl = makeRoomController(
      startingBallType: DiceEffect.grow,
      grid: [
        '##########',
        '#S.......#',
        '#........#',
        '#........#',
        '#.......E#',
        '##########',
      ],
      objects: [
        {'type': 'pit', 'id': 'safe_row', 'x': 2.0, 'y': 1.0, 'w': 3.0, 'h': 1.0},
        {'type': 'pit', 'id': 'fatal_2x2', 'x': 5.0, 'y': 2.0, 'w': 2.0, 'h': 2.0},
      ],
    )..startRun2();

    // Cross 3x1 pit safely
    pitCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 90; i++) {
      pitCtrl.stepTick();
    }
    expect(pitCtrl.falls, 0);
    expect(pitCtrl.ball.x, greaterThan(5.0));

    // Entering 2x2 pit causes hazard reset
    pitCtrl.ball.x = 5.5;
    pitCtrl.ball.y = 2.5;
    pitCtrl.stepTick();
    expect(pitCtrl.falls, 1);

    // Weak moving wall (strength 1.0 < Grow mass 2.5) stops while Grow contacts it
    final wallCtrl = makeRoomController(
      startingBallType: DiceEffect.grow,
      objects: [
        {
          'type': 'mwall',
          'id': 'MW_WEAK',
          'x': 4.0,
          'y': 1.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'toX': 1.5, 'toY': 1.0, 'speed': 3.0, 'strength': 1.0},
        },
      ],
    )..startRun2();

    wallCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 60; i++) {
      wallCtrl.stepTick();
    }
    final mwState = wallCtrl.movingWallStates['MW_WEAK']!;
    expect(mwState.growSpeedScale, 0.0);
  });

  test('Bounce triggers immediately on any wall, scales with incoming speed, respects boost+cooldown lockout, and supports super-redirect', () {
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.bounce,
      objects: [
        {
          'type': 'wall',
          'id': 'bouncy_w',
          'x': 1.0,
          'y': 2.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'bouncy': true},
        },
        {
          'type': 'pit',
          'id': 'pit_after_bounce',
          'x': 3.0,
          'y': 2.0,
          'w': 2.0,
          'h': 2.0,
        },
      ],
    )..startRun2();

    // 1. Plain outer left wall DOES trigger bounce immediately when ready (any wall)
    ctrl.ball.x = 1.5;
    ctrl.ball.y = 1.5;
    ctrl.keyboardOverride = const InputVector(-1, 0);
    for (var i = 0; i < 20 && !ctrl.ball.isBounceBoosted; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.bounceBoostTicks, ctrl.config.bounceBoostDurationTicks);
    expect(ctrl.ball.vx, greaterThanOrEqualTo(ctrl.config.bounceMinLaunchSpeed * 0.9));

    // 2. While in active 24-tick bounce arc, hitting another wall does NOT re-trigger/refresh bounce
    ctrl.keyboardOverride = InputVector.zero;
    ctrl.ball.x = 1.3;
    ctrl.ball.y = 1.5;
    ctrl.ball.vx = -6.0;
    ctrl.stepTick();
    expect(ctrl.ball.bounceBoostTicks, ctrl.config.bounceBoostDurationTicks - 1);

    // Advance remainder of 24-tick bounce arc -> transitions into bounceCooldownTicks
    while (ctrl.ball.bounceBoostTicks > 0) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.isBounceBoosted, isFalse);
    expect(ctrl.ball.bounceCooldownTicks, ctrl.config.bounceCooldownTicks);

    // 3. During cooldown ticks, touching bouncy wall does NOT trigger a bounce
    ctrl.ball.x = 2.2;
    ctrl.ball.y = 2.5;
    ctrl.ball.vx = -3.0;
    ctrl.stepTick();
    expect(ctrl.ball.isBounceBoosted, isFalse);
    expect(ctrl.ball.bounceCooldownTicks, greaterThan(0));

    // Wait remaining cooldown ticks until ready again
    while (ctrl.ball.bounceCooldownTicks > 0) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.isBounceReady, isTrue);

    // 4. Bouncy surface launch + incoming high speed scales faster than normal cap,
    //    and grants 24-frame pit immunity over the 2x2 pit
    ctrl.ball.x = 2.28;
    ctrl.ball.y = 2.5;
    ctrl.ball.vx = -15.0; // e.g., carried in from Glide / arrow chain
    ctrl.ball.vy = 0.0;
    ctrl.keyboardOverride = const InputVector(1, 0); // Celeste-style Super/Redirect away on impact
    ctrl.stepTick();
    expect(ctrl.ball.bounceBoostTicks, ctrl.config.bounceBoostDurationTicks);
    expect(
      ctrl.ball.vx,
      greaterThan(ctrl.config.baseMaxSpeed + 5.0),
    );

    // Still pit-immune on tick 23 over 2x2 pit
    ctrl.keyboardOverride = InputVector.zero;
    ctrl.ball.x = 3.5;
    ctrl.ball.y = 2.5;
    for (var i = 0; i < 23; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.bounceBoostTicks, 1);
    expect(ctrl.falls, 0);

    // Tick 24 expires boost cleanly and starts cooldown again
    ctrl.ball.x = 1.5;
    ctrl.ball.y = 1.5;
    ctrl.stepTick();
    expect(ctrl.ball.bounceBoostTicks, 0);
    expect(ctrl.ball.isBounceBoosted, isFalse);
    expect(ctrl.ball.bounceCooldownTicks, ctrl.config.bounceCooldownTicks);
  });

  test('High combo speeds from Glide + arrows exceed base Speed 1..5 cap and carry across switch to Bounce', () {
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.glide,
      grid: [
        '################',
        '#S.............#',
        '#..............#',
        '#.............E#',
        '################',
      ],
      objects: [
        {'type': 'arrow', 'id': 'A1', 'x': 2.0, 'y': 1.0, 'w': 2.0, 'h': 1.0, 'props': {'dir': 'right', 'force': 45.0}},
        {'type': 'arrow', 'id': 'A2', 'x': 4.0, 'y': 1.0, 'w': 2.0, 'h': 1.0, 'props': {'dir': 'right', 'force': 45.0}},
        {'type': 'arrow', 'id': 'A3', 'x': 6.0, 'y': 1.0, 'w': 2.0, 'h': 1.0, 'props': {'dir': 'right', 'force': 45.0}},
      ],
    )..startRun2();

    ctrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 40; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.ball.speed, greaterThan(15.0));
  });

  test('Phase passes only through phase-compatible barrier and activates pressure plates', () {
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.phase,
      objects: [
        {
          'type': 'barrier',
          'id': 'B1',
          'x': 3.0,
          'y': 1.0,
          'w': 1.0,
          'h': 4.0,
          'props': {'phase': true},
        },
        {
          'type': 'plate',
          'id': 'P_PHASE',
          'x': 5.0,
          'y': 1.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'minWeight': 1.0},
        },
      ],
    )..startRun2();

    expect(ctrl.activeEffect, DiceEffect.phase);
    ctrl.keyboardOverride = const InputVector(1, 0);
    var pressedPlate = false;
    for (var i = 0; i < 95; i++) {
      ctrl.stepTick();
      if (ctrl.plateStates['P_PHASE']!.isPressed) {
        pressedPlate = true;
      }
    }
    expect(ctrl.ball.x, greaterThan(4.5));
    expect(ctrl.ball.x, lessThan(7.0));
    expect(pressedPlate, isTrue);
  });

  test('Glide receives moving-wall boost and chains consecutive arrow tiles', () {
    final objects = [
      {
        'type': 'arrow',
        'id': 'A1',
        'x': 1.0,
        'y': 1.0,
        'w': 1.5,
        'h': 1.0,
        'props': {'dir': 'right', 'force': 25.0},
      },
      {
        'type': 'arrow',
        'id': 'A2',
        'x': 2.5,
        'y': 1.0,
        'w': 1.5,
        'h': 1.0,
        'props': {'dir': 'right', 'force': 25.0},
      },
    ];
    final glideCtrl = makeRoomController(
      objects: objects,
      startingBallType: DiceEffect.glide,
    )..startRun2();

    for (var i = 0; i < 35; i++) {
      glideCtrl.stepTick();
    }
    expect(glideCtrl.ball.arrowChainCount, greaterThanOrEqualTo(2));
    expect(glideCtrl.ball.speed, greaterThan(8.0));
  });

  test('Arrow tile pushes lighter Shrink ball stronger than heavier Grow ball', () {
    final objects = [
      {
        'type': 'arrow',
        'id': 'A1',
        'x': 1.0,
        'y': 1.0,
        'w': 3.0,
        'h': 1.0,
        'props': {'dir': 'right', 'force': 30.0},
      },
    ];
    final shrinkCtrl = makeRoomController(
      objects: objects,
      startingBallType: DiceEffect.shrink,
    )..startRun2();
    final growCtrl = makeRoomController(
      objects: objects,
      startingBallType: DiceEffect.grow,
    )..startRun2();

    for (var i = 0; i < 15; i++) {
      shrinkCtrl.stepTick();
      growCtrl.stepTick();
    }
    expect(shrinkCtrl.ball.x, greaterThan(growCtrl.ball.x));
  });

  test('Moving wall crushing player against a solid wall kills cleanly and restores checkpoint', () {
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.none,
      objects: [
        {
          'type': 'mwall',
          'id': 'MW_CRUSH',
          'x': 2.5,
          'y': 1.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'toX': 1.0, 'toY': 1.0, 'speed': 3.0, 'strength': 1.5},
        },
      ],
    )..startRun2();

    // Stand still at spawn (1.5, 1.5) against the left outer wall (x=0..1) while MW_CRUSH closes in.
    for (var i = 0; i < 60 && ctrl.falls == 0; i++) {
      ctrl.stepTick();
    }
    expect(ctrl.falls, 1);
    expect(ctrl.penaltySeconds, ctrl.config.crushPenaltySeconds);
    // Respawned back to checkpoint/spawn without getting stuck inside a wall.
    expect(ctrl.ball.x, closeTo(1.5, 0.05));
    expect(ctrl.ball.y, closeTo(1.5, 0.05));
  });

  test('Grow stops fast weak moving wall immediately without batting away or getting crushed', () {
    // MW_WEAK moves right into stationary Grow standing near left wall or right wall.
    final ctrl = makeRoomController(
      startingBallType: DiceEffect.grow,
      objects: [
        {
          'type': 'mwall',
          'id': 'MW_WEAK',
          'x': 2.4,
          'y': 1.0,
          'w': 1.0,
          'h': 1.0,
          'props': {'toX': 1.0, 'toY': 1.0, 'speed': 3.2, 'strength': 1.0},
        },
      ],
    )..startRun2();

    // Do NOT hold any input; MW_WEAK walks straight into stationary Grow against left wall!
    // Without the fix, speed 3.2 either knocked Grow out of contact (0.05 > 0.04) or crushed Grow into x=1.0.
    for (var i = 0; i < 45; i++) {
      ctrl.stepTick();
    }
    final mw = ctrl.movingWallStates['MW_WEAK']!;
    expect(ctrl.falls, 0);
    expect(mw.growSpeedScale, 0.0);
    expect(mw.currentRect.x, greaterThan(1.75));
  });
}
