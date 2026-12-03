import '../maze/level_definition.dart';

/// Runtime state of a puzzle door or movable barrier.
class DoorState {
  DoorState(this.def);

  final DoorDef def;
  bool isOpen = false;
  int openUntilTick = 0;

  void reset() {
    isOpen = false;
    openUntilTick = 0;
  }
}
