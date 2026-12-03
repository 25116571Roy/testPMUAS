import 'dice_effect.dart';

/// Complete atomic snapshot of simulation state captured at a checkpoint.
class CheckpointState {
  const CheckpointState({
    required this.tick,
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.activeEffect,
    required this.diceSequenceIndex,
    required this.consumedTriggerIds,
    required this.doorOpenUntilTicks,
    required this.ghostTick,
    required this.lastTimedAdvanceTick,
    this.checkpointId,
  });

  final int tick;
  final double x;
  final double y;
  final double vx;
  final double vy;
  final DiceEffect activeEffect;
  final int diceSequenceIndex;
  final Set<String> consumedTriggerIds;
  final Map<String, int> doorOpenUntilTicks;
  final int ghostTick;
  final int lastTimedAdvanceTick;
  final String? checkpointId;
}
