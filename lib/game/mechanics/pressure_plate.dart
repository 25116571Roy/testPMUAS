import '../maze/level_definition.dart';

/// Runtime state of a pressure plate in the simulation.
class PressurePlateState {
  PressurePlateState(this.def);

  final PressurePlateDef def;

  bool pressedByPlayer = false;
  bool pressedByGhost = false;
  double occupancySeconds = 0.0;
  bool isActivated = false;
  bool isLatched = false;

  double currentDwellSeconds = 0.0;
  double maxRecordedDwellSeconds = 0.0;
  double timedEffectRemainingSeconds = 0.0;

  bool get isOccupied => pressedByPlayer || pressedByGhost;

  /// Whether this plate's output signal is currently active (held, timed, or permanent latch).
  bool get isPressed =>
      isActivated || isLatched || timedEffectRemainingSeconds > 0.0;

  bool get hasSufficientRecordedDwell =>
      def.requiredDwellSeconds <= 0 ||
      maxRecordedDwellSeconds >= def.requiredDwellSeconds;

  void reset() {
    pressedByPlayer = false;
    pressedByGhost = false;
    occupancySeconds = 0.0;
    isActivated = false;
    isLatched = false;
    currentDwellSeconds = 0.0;
    maxRecordedDwellSeconds = 0.0;
    timedEffectRemainingSeconds = 0.0;
  }

  PlateSnapshot snapshot() => PlateSnapshot(
        occupancySeconds: occupancySeconds,
        isActivated: isActivated,
        isLatched: isLatched,
        timedEffectRemainingSeconds: timedEffectRemainingSeconds,
      );

  void restoreFrom(PlateSnapshot snap) {
    occupancySeconds = snap.occupancySeconds;
    isActivated = snap.isActivated;
    isLatched = snap.isLatched;
    timedEffectRemainingSeconds = snap.timedEffectRemainingSeconds;
  }
}

class PlateSnapshot {
  const PlateSnapshot({
    required this.occupancySeconds,
    required this.isActivated,
    required this.isLatched,
    this.timedEffectRemainingSeconds = 0.0,
  });

  final double occupancySeconds;
  final bool isActivated;
  final bool isLatched;
  final double timedEffectRemainingSeconds;
}
