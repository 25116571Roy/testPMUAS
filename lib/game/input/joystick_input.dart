import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'input_controller.dart';

/// Virtual on-screen joystick controller with dead zone and instant neutral reset.
class JoystickInput extends ChangeNotifier implements InputController {
  JoystickInput({this.deadZone = 0.12});

  final double deadZone;
  InputVector _rawVector = InputVector.zero;

  InputVector get rawKnobOffset => _rawVector;

  void updateFromOffset(double dx, double dy, double maxRadius) {
    if (maxRadius <= 0) {
      reset();
      return;
    }
    var nx = dx / maxRadius;
    var ny = dy / maxRadius;
    final mag = math.sqrt(nx * nx + ny * ny);
    if (mag > 1.0) {
      nx /= mag;
      ny /= mag;
    }
    _rawVector = InputVector(nx, ny);
    notifyListeners();
  }

  void reset() {
    if (_rawVector.isZero) return;
    _rawVector = InputVector.zero;
    notifyListeners();
  }

  @override
  InputVector get currentInput {
    final mag = _rawVector.magnitude;
    if (mag < deadZone) return InputVector.zero;
    final scaled = ((mag - deadZone) / (1.0 - deadZone)).clamp(0.0, 1.0);
    final factor = scaled / mag;
    return InputVector(_rawVector.dx * factor, _rawVector.dy * factor);
  }
}
