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

  /// Remaining simulation ticks for Bounce's 24-frame boosted state.
  int bounceBoostTicks = 0;

  /// Cooldown ticks after a bounce ends before another bounce can trigger.
  int bounceCooldownTicks = 0;

  /// ID of the wall/door/moving wall Sticky is currently clinging to, if any.
  String? attachedWallId;

  /// ID of the wall Sticky most recently pushed away from (avoids instant re-snap).
  String? lastDetachedWallId;

  /// Cooldown ticks preventing immediate re-attach to [lastDetachedWallId] after pushing away.
  int attachCooldownTicks = 0;

  /// Celeste-style coyote grace ticks keeping pit immunity briefly after leaving a wall.
  int stickyCoyoteTicks = 0;

  /// Cooldown ticks preventing multi-substep Glide wall-boost stacking.
  int glideWallBoostCooldownTicks = 0;

  /// Glide consecutive arrow-chain tracking.
  String? lastArrowId;
  int arrowChainCount = 0;

  /// Normalized facing direction for pixel-art eye rendering.
  double facingX = 0.0;
  double facingY = 1.0;

  double get speed => math.sqrt(vx * vx + vy * vy);
  bool get isBounceBoosted => bounceBoostTicks > 0;
  bool get isBounceReady => bounceBoostTicks == 0 && bounceCooldownTicks == 0;
  bool get isAttached => attachedWallId != null;

  void reset(double nx, double ny, EffectiveBallParams params) {
    x = nx;
    y = ny;
    vx = 0.0;
    vy = 0.0;
    bounceBoostTicks = 0;
    bounceCooldownTicks = 0;
    attachedWallId = null;
    lastDetachedWallId = null;
    attachCooldownTicks = 0;
    stickyCoyoteTicks = 0;
    glideWallBoostCooldownTicks = 0;
    lastArrowId = null;
    arrowChainCount = 0;
    facingX = 0.0;
    facingY = 1.0;
    applyParams(params);
  }

  void applyParams(EffectiveBallParams params) {
    radius = params.radius;
    mass = params.mass;
  }
}
