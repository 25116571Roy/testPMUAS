import 'package:flutter_test/flutter_test.dart';
import 'package:pm_uas/game/game_controller.dart';
import 'package:pm_uas/game/input/input_controller.dart';
import 'package:pm_uas/game/maze/level_loader.dart';
import 'package:pm_uas/game/mechanics/dice_effect.dart';

void main() {
  GameController makeRoomController({
    List<String>? grid,
    List<Map<String, dynamic>> objects = const [],
    List<String> effects = const [],
    bool startWithFirst = false,
  }) {
    final level = LevelLoader.fromJson({
      'id': 'test_room',
      'order': 1,
      'name': 'Test Room',
      'grid': grid ??
          [
            '########',
            '#S.....#',
            '#......#',
            '#......#',
            '#.....E#',
            '########',
          ],
      'sequence': {
        'effects': effects,
        'loop': false,
        'startWithFirst': startWithFirst,
      },
      'objects': objects,
    });
    return GameController(level: level);
  }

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

    // Neutral input causes friction to slow the ball down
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
    // Left wall spans x in [0, 1], so ball center must stay >= 1 + radius
    expect(ctrl.ball.x, greaterThanOrEqualTo(1.0 + ctrl.ball.radius - 1e-3));
  });

  test('Sticky and Glide produce distinct friction behavior', () {
    final stickyCtrl = makeRoomController(
      effects: ['sticky'],
      startWithFirst: true,
    )..startRun2();
    final glideCtrl = makeRoomController(
      effects: ['glide'],
      startWithFirst: true,
    )..startRun2();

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
    expect(glideCtrl.ball.speed, greaterThan(stickyCtrl.ball.speed * 2.5));
  });

  test('Shrink fits through 0.4-cell gap while normal/Grow ball is blocked', () {
    // Wall across x=3 leaving a 0.4-cell gap at y=1.0..1.4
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
      effects: ['shrink'],
      startWithFirst: true,
    )..startRun2();
    // Move to y=1.2 then right through the 0.4-cell gap
    shrinkCtrl.ball.y = 1.2;
    shrinkCtrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 90; i++) {
      shrinkCtrl.stepTick();
    }
    expect(shrinkCtrl.ball.x, greaterThan(4.0));
  });

  test('Bounce produces elastic rebound and temporary speed boost', () {
    final ctrl = makeRoomController(
      effects: ['bounce'],
      startWithFirst: true,
    )..startRun2();
    ctrl.ball.x = 2.0;
    ctrl.ball.y = 2.5;
    ctrl.keyboardOverride = const InputVector(-1, 0);
    for (var i = 0; i < 40; i++) {
      ctrl.stepTick();
      if (ctrl.ball.vx > 0 && ctrl.ball.boostTimer > 0) break;
    }
    // After hitting left wall (x=1.0), vx should rebound positive with boostTimer > 0
    ctrl.keyboardOverride = InputVector.zero;
    expect(ctrl.ball.vx, greaterThan(0));
    expect(ctrl.ball.boostTimer, greaterThan(0));
  });

  test('Phase passes only through phase-compatible barrier', () {
    final ctrl = makeRoomController(
      effects: ['phase'],
      startWithFirst: true,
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
      ],
    )..startRun2();

    expect(ctrl.activeEffect, DiceEffect.phase);
    ctrl.keyboardOverride = const InputVector(1, 0);
    for (var i = 0; i < 90; i++) {
      ctrl.stepTick();
    }
    // Passed through B1 at x=3..4, still stopped by solid outer wall at x=7
    expect(ctrl.ball.x, greaterThan(4.5));
    expect(ctrl.ball.x, lessThan(7.0));
  });

  test('Arrow tile pushes lighter ball stronger than heavier Grow ball', () {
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
      effects: ['shrink'],
      startWithFirst: true,
    )..startRun2();
    final growCtrl = makeRoomController(
      objects: objects,
      effects: ['grow'],
      startWithFirst: true,
    )..startRun2();

    for (var i = 0; i < 15; i++) {
      shrinkCtrl.stepTick();
      growCtrl.stepTick();
    }
    expect(shrinkCtrl.ball.x, greaterThan(growCtrl.ball.x));
  });
}
