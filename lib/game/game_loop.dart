import 'package:flutter/scheduler.dart';

/// Frame-rate independent fixed-step game loop powered by a Flutter [Ticker].
class GameLoop {
  GameLoop({
    required TickerProvider vsync,
    required this.onUpdate,
    this.maxFrameDt = 0.1,
  }) {
    _ticker = vsync.createTicker(_onTick);
  }

  final void Function(double dt) onUpdate;
  final double maxFrameDt;

  late final Ticker _ticker;
  Duration? _lastElapsed;
  bool _paused = false;

  bool get isRunning => _ticker.isActive;
  bool get isPaused => _paused;

  void start() {
    _paused = false;
    _lastElapsed = null;
    if (!_ticker.isActive) {
      _ticker.start();
    }
  }

  void pause() {
    _paused = true;
    _lastElapsed = null;
  }

  void resume() {
    _paused = false;
    _lastElapsed = null;
  }

  void stop() {
    _lastElapsed = null;
    if (_ticker.isActive) {
      _ticker.stop();
    }
  }

  void _onTick(Duration elapsed) {
    if (_paused) {
      _lastElapsed = null;
      return;
    }
    final prev = _lastElapsed;
    _lastElapsed = elapsed;
    if (prev == null) return;

    final rawDt = (elapsed - prev).inMicroseconds / 1000000.0;
    if (rawDt <= 0) return;
    final clampedDt = rawDt > maxFrameDt ? maxFrameDt : rawDt;
    onUpdate(clampedDt);
  }

  void dispose() {
    _ticker.dispose();
  }
}
