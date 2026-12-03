import 'dart:math' as math;

import 'movement_config.dart';

/// Living laboratory ball-creature state in grid-cell coordinates.
class Ball {
  Ball({
    this.x = 0.0,
    this.y = 0.0,
    this.vx = 0.0,
    this.vy = 0.0,
    this.radius = 0.275,
    this.mass = 1.0,
  });

  double x;
  double y;
  double vx;
  double vy;
  double radius;
  double mass;

  double boostTimer = 0.0;
  double boostMult = 1.0;

  /// Normalized facing direction for pixel-art eye rendering.
  double facingX = 0.0;
  double facingY = 1.0;

  double get speed => math.sqrt(vx * vx + vy * vy);

  void reset(double nx, double ny, EffectiveBallParams params) {
    x = nx;
    y = ny;
    vx = 0.0;
    vy = 0.0;
    boostTimer = 0.0;
    boostMult = 1.0;
    facingX = 0.0;
    facingY = 1.0;
    applyParams(params);
  }

  void applyParams(EffectiveBallParams params) {
    radius = params.radius;
    mass = params.mass;
  }
}
