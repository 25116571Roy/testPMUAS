import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:sensors_plus/sensors_plus.dart';

import 'input_controller.dart';

/// Reads accelerometer data, applies neutral calibration, dead zone, and sensitivity.
class TiltInput extends ChangeNotifier implements InputController {
  TiltInput({
    Stream<AccelerometerEvent>? eventStream,
    this.sensitivity = 1.0,
    this.deadZone = 0.08,
    this.maxTiltRange = 4.5,
  }) : _customStream = eventStream;

  final Stream<AccelerometerEvent>? _customStream;
  double sensitivity;
  final double deadZone;
  final double maxTiltRange;

  StreamSubscription<AccelerometerEvent>? _sub;
  Timer? _availabilityTimer;

  double _rawX = 0.0;
  double _rawY = 0.0;
  double _rawZ = 9.8;

  double _neutralX = 0.0;
  double _neutralY = 0.0;

  bool _hasReceivedData = false;
  bool _sensorAvailable = true;
  String? _errorMessage;

  double get rawX => _rawX;
  double get rawY => _rawY;
  double get rawZ => _rawZ;
  double get neutralX => _neutralX;
  double get neutralY => _neutralY;
  bool get hasReceivedData => _hasReceivedData;
  bool get sensorAvailable => _sensorAvailable;
  String? get errorMessage => _errorMessage;

  void start() {
    if (_sub != null) return;
    _sensorAvailable = true;
    _errorMessage = null;

    try {
      final stream = _customStream ?? accelerometerEventStream();
      _sub = stream.listen(
        _onEvent,
        onError: (Object err) {
          _sensorAvailable = false;
          _errorMessage = 'Motion sensor unavailable ($err)';
          notifyListeners();
        },
        cancelOnError: false,
      );

      _availabilityTimer?.cancel();
      _availabilityTimer = Timer(const Duration(milliseconds: 1500), () {
        if (!_hasReceivedData) {
          _sensorAvailable = false;
          _errorMessage =
              'No motion sensor detected on this device. Virtual Joystick is recommended.';
          notifyListeners();
        }
      });
    } catch (err) {
      _sensorAvailable = false;
      _errorMessage = 'Unable to access motion sensor ($err)';
      notifyListeners();
    }
  }

  void _onEvent(AccelerometerEvent event) {
    _hasReceivedData = true;
    _sensorAvailable = true;
    _errorMessage = null;
    _rawX = event.x;
    _rawY = event.y;
    _rawZ = event.z;
    notifyListeners();
  }

  /// Captures the current phone orientation as the neutral zero point.
  void calibrateNeutral() {
    _neutralX = _rawX;
    _neutralY = _rawY;
    notifyListeners();
  }

  /// Explicitly sets a neutral calibration offset (useful for tests/session restore).
  void setNeutralOffset(double nx, double ny) {
    _neutralX = nx;
    _neutralY = ny;
    notifyListeners();
  }

  @override
  InputVector get currentInput {
    if (!_hasReceivedData) return InputVector.zero;
    // Android portrait accelerometer:
    // Tilting right yields negative rawX -> positive game +X.
    // Tilting forward (top down) yields negative rawY -> negative game -Y (up).
    final adjX = -(_rawX - _neutralX);
    final adjY = (_rawY - _neutralY);

    var nx = (adjX / maxTiltRange) * sensitivity;
    var ny = (adjY / maxTiltRange) * sensitivity;

    final mag = math.sqrt(nx * nx + ny * ny);
    if (mag < deadZone) return InputVector.zero;

    // Rescale smoothly past the dead zone.
    final scaledMag = ((mag - deadZone) / (1.0 - deadZone)).clamp(0.0, 1.0);
    final scale = scaledMag / mag;
    return InputVector(nx * scale, ny * scale);
  }

  @override
  void dispose() {
    _availabilityTimer?.cancel();
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }
}
