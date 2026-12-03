import '../maze/level_definition.dart';

/// Runtime state of a pressure plate in the simulation.
class PressurePlateState {
  PressurePlateState(this.def);

  final PressurePlateDef def;

  bool pressedByPlayer = false;
  bool pressedByGhost = false;
  double currentDwellSeconds = 0.0;
  double maxRecordedDwellSeconds = 0.0;

  bool get isPressed => pressedByPlayer || pressedByGhost;

  bool get hasSufficientRecordedDwell =>
      def.requiredDwellSeconds <= 0 ||
      maxRecordedDwellSeconds >= def.requiredDwellSeconds;

  void reset() {
    pressedByPlayer = false;
    pressedByGhost = false;
    currentDwellSeconds = 0.0;
    maxRecordedDwellSeconds = 0.0;
  }
}
