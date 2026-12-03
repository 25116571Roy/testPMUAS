import '../mechanics/dice_effect.dart';

/// Resolved physical parameters for the ball under the current [DiceEffect].
class EffectiveBallParams {
  const EffectiveBallParams({
    required this.radius,
    required this.mass,
    required this.friction,
    required this.accel,
    required this.maxSpeed,
    required this.isBouncy,
    required this.restitution,
    required this.boostMult,
    required this.boostDuration,
    required this.isPhase,
  });

  final double radius;
  final double mass;
  final double friction;
  final double accel;
  final double maxSpeed;
  final bool isBouncy;
  final double restitution;
  final double boostMult;
  final double boostDuration;
  final bool isPhase;
}

/// Immutable base movement & penalty configuration.
/// Kept separate from effect modifiers so effects can be tuned independently.
class MovementConfig {
  const MovementConfig({
    this.fixedDt = 1.0 / 60.0,
    this.substeps = 2,
    this.baseRadius = 0.275,
    this.baseMass = 1.0,
    this.baseFriction = 3.5,
    this.baseAccel = 20.0,
    this.baseMaxSpeed = 10.0,
    this.ghostTouchPenaltySeconds = 3.0,
    this.pitPenaltySeconds = 2.0,
    this.run2RewindPenaltySeconds = 3.0,
  });

  final double fixedDt;
  final int substeps;
  final double baseRadius;
  final double baseMass;
  final double baseFriction;
  final double baseAccel;
  final double baseMaxSpeed;
  final double ghostTouchPenaltySeconds;
  final double pitPenaltySeconds;
  final double run2RewindPenaltySeconds;

  EffectiveBallParams resolveForEffect(DiceEffect effect) {
    return switch (effect) {
      DiceEffect.none => EffectiveBallParams(
          radius: baseRadius,
          mass: baseMass,
          friction: baseFriction,
          accel: baseAccel,
          maxSpeed: baseMaxSpeed,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: false,
        ),
      DiceEffect.sticky => EffectiveBallParams(
          radius: baseRadius,
          mass: baseMass,
          friction: 9.0,
          accel: 22.0,
          maxSpeed: baseMaxSpeed * 0.85,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: false,
        ),
      DiceEffect.glide => EffectiveBallParams(
          radius: baseRadius,
          mass: baseMass,
          friction: 0.45,
          accel: 13.0,
          maxSpeed: baseMaxSpeed * 1.15,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: false,
        ),
      DiceEffect.shrink => EffectiveBallParams(
          radius: baseRadius * 0.5,
          mass: baseMass * 0.4,
          friction: baseFriction,
          accel: baseAccel * 1.05,
          maxSpeed: baseMaxSpeed,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: false,
        ),
      DiceEffect.grow => EffectiveBallParams(
          radius: baseRadius * 1.55,
          mass: baseMass * 2.5,
          friction: baseFriction * 1.15,
          accel: baseAccel * 0.9,
          maxSpeed: baseMaxSpeed * 0.9,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: false,
        ),
      DiceEffect.bounce => EffectiveBallParams(
          radius: baseRadius,
          mass: baseMass,
          friction: baseFriction * 0.45,
          accel: baseAccel * 1.15,
          maxSpeed: baseMaxSpeed,
          isBouncy: true,
          restitution: 0.92,
          boostMult: 1.4,
          boostDuration: 0.6,
          isPhase: false,
        ),
      DiceEffect.phase => EffectiveBallParams(
          radius: baseRadius,
          mass: baseMass,
          friction: baseFriction,
          accel: baseAccel,
          maxSpeed: baseMaxSpeed,
          isBouncy: false,
          restitution: 0.0,
          boostMult: 1.0,
          boostDuration: 0.0,
          isPhase: true,
        ),
    };
  }
}
