import '../mechanics/dice_effect.dart';

/// Resolved physical parameters for the ball under the current [DiceEffect].
///
/// Speed (1..5), Friction (1..5), collision radius, effective mass, and
/// interaction flags are kept as independent data fields per `Ball_Mechanics.md`.
class EffectiveBallParams {
  const EffectiveBallParams({
    required this.speedLevel,
    required this.frictionLevel,
    required this.radius,
    required this.mass,
    required this.friction,
    required this.accel,
    required this.maxSpeed,
    required this.isBouncy,
    required this.restitution,
    required this.bouncySurfaceRestitution,
    required this.bounceMinLaunchSpeed,
    required this.bouncySurfaceMinLaunchSpeed,
    required this.normalWallKick,
    required this.bouncySurfaceWallKick,
    required this.bounceAirControlFactor,
    required this.canAttachMovingWall,
    required this.ignoresArrows,
    required this.immuneToTripwires,
    required this.receivesMovingWallBoost,
    required this.chainsArrows,
    required this.usesGrowPitRule,
    required this.isPhase,
  });

  final int speedLevel;
  final int frictionLevel;
  final double radius;
  final double mass;
  final double friction;
  final double accel;
  final double maxSpeed;
  final bool isBouncy;
  final double restitution;
  final double bouncySurfaceRestitution;
  final double bounceMinLaunchSpeed;
  final double bouncySurfaceMinLaunchSpeed;
  final double normalWallKick;
  final double bouncySurfaceWallKick;
  final double bounceAirControlFactor;
  final bool canAttachMovingWall;
  final bool ignoresArrows;
  final bool immuneToTripwires;
  final bool receivesMovingWallBoost;
  final bool chainsArrows;
  final bool usesGrowPitRule;
  final bool isPhase;
}

/// Immutable base movement, profile scaling, and penalty configuration.
///
/// Kept separate from rendering and simulation loops so numeric tuning can be
/// adjusted cleanly in one place.
class MovementConfig {
  const MovementConfig({
    this.fixedDt = 1.0 / 60.0,
    this.substeps = 2,
    this.baseRadius = 0.275,
    this.baseMass = 1.0,
    this.baseFriction = 3.5,
    this.baseAccel = 20.0,
    this.baseMaxSpeed = 10.0,
    this.hardSpeedLimit = 55.0,
    // --- Bounce & Combo Tuning (adjust these variables for playtest) ---
    this.bounceBoostDurationTicks = 24,
    this.bounceCooldownTicks = 10,
    this.bounceRestitution = 0.96,
    this.bouncySurfaceRestitution = 1.10,
    this.bounceMinLaunchSpeed = 9.0,
    this.bouncySurfaceMinLaunchSpeed = 11.5,
    this.normalWallKick = 0.75,
    this.bouncySurfaceWallKick = 2.0,
    this.bounceBoostFriction = 0.95,
    this.bounceAirControlFactor = 0.55,
    this.bounceTechInputThreshold = 0.5,
    this.bounceTechAwayDotThreshold = 0.25,
    this.bounceTechSteerBlend = 0.45,
    this.bounceTechBonusSpeed = 3.5,
    // -------------------------------------------------------------------
    this.stickyDetachInputThreshold = 0.55,
    this.stickyDetachAwayDotThreshold = 0.35,
    this.stickyDetachCooldownTicks = 8,
    this.stickyGrabMargin = 0.16,
    this.stickyWallCoyoteTicks = 9,
    this.glideWallBoostSpeed = 4.5,
    this.glideWallBoostCap = 24.0,
    this.glideArrowChainStep = 2.0,
    this.glideArrowChainMaxBonus = 6.0,
    this.growWallStrengthTolerance = 0.3,
    this.ghostTouchPenaltySeconds = 3.0,
    this.pitPenaltySeconds = 2.0,
    this.spikePenaltySeconds = 2.0,
    this.tripwirePenaltySeconds = 2.0,
    this.crushPenaltySeconds = 2.0,
    this.run2RewindPenaltySeconds = 3.0,
  });

  final double fixedDt;
  final int substeps;
  final double baseRadius;
  final double baseMass;
  final double baseFriction;
  final double baseAccel;
  final double baseMaxSpeed;

  /// High safety cap preventing extreme tunneling while keeping combo speeds near-uncapped.
  final double hardSpeedLimit;

  /// Bounce temporary boosted state duration: 24 simulation frames (0.4s at 60Hz).
  final int bounceBoostDurationTicks;

  /// Cooldown frames after a bounce finishes before another bounce can trigger.
  final int bounceCooldownTicks;

  /// Normal-speed restitution & extra kick on ordinary vs `bouncy: true` walls.
  final double bounceRestitution;
  final double bouncySurfaceRestitution;
  final double bounceMinLaunchSpeed;
  final double bouncySurfaceMinLaunchSpeed;
  final double normalWallKick;
  final double bouncySurfaceWallKick;

  /// Low friction & gentler air steering during active bounce arc (prevents dash-feel).
  final double bounceBoostFriction;
  final double bounceAirControlFactor;

  /// Celeste-inspired Wall-Redirect / Super tech triggered when flicking away on impact.
  final double bounceTechInputThreshold;
  final double bounceTechAwayDotThreshold;
  final double bounceTechSteerBlend;
  final double bounceTechBonusSpeed;

  /// Sticky detachment pull-away thresholds, extra grab margin (~6-8px), & Celeste coyote grace.
  final double stickyDetachInputThreshold;
  final double stickyDetachAwayDotThreshold;
  final int stickyDetachCooldownTicks;
  final double stickyGrabMargin;
  final int stickyWallCoyoteTicks;

  /// Glide moving-wall boost & consecutive arrow-chain tuning.
  final double glideWallBoostSpeed;
  final double glideWallBoostCap;
  final double glideArrowChainStep;
  final double glideArrowChainMaxBonus;

  /// Tolerance band when comparing Grow effective mass to moving-wall strength.
  final double growWallStrengthTolerance;

  final double ghostTouchPenaltySeconds;
  final double pitPenaltySeconds;
  final double spikePenaltySeconds;
  final double tripwirePenaltySeconds;
  final double crushPenaltySeconds;
  final double run2RewindPenaltySeconds;

  /// Maps Speed level (1..5) to maximum movement speed cap.
  double maxSpeedForLevel(int level) {
    return switch (level) {
      1 => baseMaxSpeed * 0.1,
      2 => baseMaxSpeed * 0.25,
      3 => baseMaxSpeed * 1.00,
      4 => baseMaxSpeed * 1.25,
      5 => baseMaxSpeed * 1.50,
      _ => baseMaxSpeed,
    };
  }

  /// Maps Friction level (1..5) to exponential deceleration coefficient.
  double frictionForLevel(int level) {
    return switch (level) {
      1 => 0.45,
      2 => 1.80,
      3 => baseFriction,
      4 => 6.50,
      5 => 14.00,
      _ => baseFriction,
    };
  }

  /// Maps (speedLevel, frictionLevel) to responsive acceleration.
  double accelForLevels(int speedLevel, int frictionLevel) {
    final targetSpeed = maxSpeedForLevel(speedLevel);
    final fric = frictionForLevel(frictionLevel);
    // Ensure steady-state accel/friction comfortably reaches targetSpeed,
    // while keeping low-friction Glide controllable rather than twitchy.
    if (frictionLevel == 1) return baseAccel * 0.5;
    if (frictionLevel == 2) return baseAccel * 0.75;
    if (frictionLevel == 3) return baseAccel * (targetSpeed / baseMaxSpeed);
    if (frictionLevel == 4) return targetSpeed * fric * 1.15;
    return targetSpeed * fric * 1.15;
  }

  EffectiveBallParams resolveForEffect(
    DiceEffect effect, {
    bool isBounceBoosted = false,
  }) {
    final (int spdLvl, int fricLvl) = switch (effect) {
      DiceEffect.none => (3, 3),
      DiceEffect.sticky => (2, 5),
      DiceEffect.shrink => (4, 2),
      DiceEffect.glide => (5, 1),
      DiceEffect.grow => (1, 4),
      DiceEffect.bounce => isBounceBoosted ? (5, 1) : (3, 3),
      DiceEffect.phase => (3, 3),
    };

    final radius = switch (effect) {
      DiceEffect.shrink => baseRadius * 0.5, // 0.1375 -> fits 0.4-cell gaps
      DiceEffect.grow => baseRadius * 1.55, // ~0.426
      _ => baseRadius,
    };

    final mass = switch (effect) {
      DiceEffect.shrink => baseMass * 0.4,
      DiceEffect.grow => baseMass * 2.5,
      _ => baseMass,
    };

    final friction = (effect == DiceEffect.bounce && isBounceBoosted)
        ? bounceBoostFriction
        : frictionForLevel(fricLvl);
    final accel = (effect == DiceEffect.bounce && isBounceBoosted)
        ? baseAccel
        : accelForLevels(spdLvl, fricLvl);

    return EffectiveBallParams(
      speedLevel: spdLvl,
      frictionLevel: fricLvl,
      radius: radius,
      mass: mass,
      friction: friction,
      accel: accel,
      maxSpeed: maxSpeedForLevel(spdLvl),
      isBouncy: effect == DiceEffect.bounce,
      restitution: effect == DiceEffect.bounce ? bounceRestitution : 0.0,
      bouncySurfaceRestitution:
          effect == DiceEffect.bounce ? bouncySurfaceRestitution : 0.0,
      bounceMinLaunchSpeed: bounceMinLaunchSpeed,
      bouncySurfaceMinLaunchSpeed: bouncySurfaceMinLaunchSpeed,
      normalWallKick: normalWallKick,
      bouncySurfaceWallKick: bouncySurfaceWallKick,
      bounceAirControlFactor: bounceAirControlFactor,
      canAttachMovingWall: effect == DiceEffect.sticky,
      ignoresArrows:
          effect == DiceEffect.sticky || (effect == DiceEffect.bounce && isBounceBoosted),
      immuneToTripwires: effect == DiceEffect.shrink,
      receivesMovingWallBoost: effect == DiceEffect.glide,
      chainsArrows: effect == DiceEffect.glide,
      usesGrowPitRule: effect == DiceEffect.grow,
      isPhase: effect == DiceEffect.phase,
    );
  }
}
