import 'dart:math' as math;

/// Normalized 2D movement input vector in grid coordinates (+x right, +y down).
class InputVector {
  const InputVector(this.dx, this.dy);

  static const InputVector zero = InputVector(0.0, 0.0);

  final double dx;
  final double dy;

  double get magnitude => math.sqrt(dx * dx + dy * dy);
  bool get isZero => dx == 0.0 && dy == 0.0;

  InputVector clamped() {
    final mag = magnitude;
    if (mag <= 1.0) return this;
    return InputVector(dx / mag, dy / mag);
  }
}

/// Common interface for Tilt, Virtual Joystick, and test input sources.
abstract class InputController {
  InputVector get currentInput;
  void dispose() {}
}
