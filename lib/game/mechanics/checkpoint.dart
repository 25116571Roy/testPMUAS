import 'dice_effect.dart';
import 'moving_wall_state.dart';
import 'pressure_plate.dart';

/// Complete atomic snapshot of simulation state captured at a checkpoint.
class CheckpointState {
  const CheckpointState({
    required this.tick,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.activeEffect,
    required this.bounceBoostTicks,
    required this.bounceCooldownTicks,
    required this.attachedWallId,
    required this.attachCooldownTicks,
    this.stickyCoyoteTicks = 0,
    required this.lastArrowId,
    required this.arrowChainCount,
    required this.consumedPlacedDiceIds,
    required this.consumedAuthoredDiceIds,
    required this.placedDiceTiles,
    required this.plateSnapshots,
    required this.doorOpenUntilTicks,
    required this.movingWallSnapshots,
    required this.targetDisableRemainingSeconds,
    required this.heldDisabledTargets,
    required this.permanentlyDisabledTargets,
    required this.timedArrowRotations,
    required this.timedArrowRotationRemainingSeconds,
    required this.heldArrowRotations,
    required this.permanentArrowRotations,
    required this.prevPlateActivated,
    required this.ghostTick,
    this.checkpointId,
  });

  final int tick;
  final double x;
  final double y;
  final double vx;
  final double vy;
  final DiceEffect activeEffect;
  final int bounceBoostTicks;
  final int bounceCooldownTicks;
  final String? attachedWallId;
  final int attachCooldownTicks;
  final int stickyCoyoteTicks;
  final String? lastArrowId;
  final int arrowChainCount;
  final Set<String> consumedPlacedDiceIds;
  final Set<String> consumedAuthoredDiceIds;
  final List<PlacedDiceTile> placedDiceTiles;
  final Map<String, PlateSnapshot> plateSnapshots;
  final Map<String, int> doorOpenUntilTicks;
  final Map<String, MovingWallSnapshot> movingWallSnapshots;
  final Map<String, double> targetDisableRemainingSeconds;
  final Set<String> heldDisabledTargets;
  final Set<String> permanentlyDisabledTargets;
  final Map<String, double> timedArrowRotations;
  final Map<String, double> timedArrowRotationRemainingSeconds;
  final Map<String, double> heldArrowRotations;
  final Map<String, double> permanentArrowRotations;
  final Map<String, bool> prevPlateActivated;
  final int ghostTick;
  final String? checkpointId;
}
