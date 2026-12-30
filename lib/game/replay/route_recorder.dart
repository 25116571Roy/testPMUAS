import '../mechanics/dice_effect.dart';
import '../physics/ball.dart';
import 'replay_sample.dart';

/// Records the player's route and pressure-plate dwell timeline during Run 1.
class RouteRecorder {
  RouteRecorder({required this.fixedDt});

  final double fixedDt;
  final List<ReplaySample> _samples = [];
  final List<PlateEvent> _events = [];
  final Map<String, double> _currentDwell = {};
  final Map<String, double> _maxDwell = {};

  List<ReplaySample> get samples => List.unmodifiable(_samples);
  List<PlateEvent> get events => List.unmodifiable(_events);
  Map<String, double> get maxDwellSeconds => Map.unmodifiable(_maxDwell);

  void clear() {
    _samples.clear();
    _events.clear();
    _currentDwell.clear();
    _maxDwell.clear();
  }

  void recordSample(int tick, Ball ball) {
    _samples.add(
      ReplaySample(
        tick: tick,
        time: tick * fixedDt,
        x: ball.x,
        y: ball.y,
        radius: ball.radius,
        mass: ball.mass,
      ),
    );
  }

  void updatePlateOccupancy({
    required int tick,
    required String plateId,
    required bool isPressed,
    required bool wasPressed,
  }) {
    if (isPressed != wasPressed) {
      _events.add(PlateEvent(tick: tick, plateId: plateId, pressed: isPressed));
    }
    if (isPressed) {
      final updated = (_currentDwell[plateId] ?? 0.0) + fixedDt;
      _currentDwell[plateId] = updated;
      final prevMax = _maxDwell[plateId] ?? 0.0;
      if (updated > prevMax) {
        _maxDwell[plateId] = updated;
      }
    } else {
      _currentDwell[plateId] = 0.0;
    }
  }

  /// Truncates the recording back to [tick] on Run 1 checkpoint rewind.
  void truncateToTick(int tick) {
    while (_samples.isNotEmpty && _samples.last.tick > tick) {
      _samples.removeLast();
    }
    _events.removeWhere((e) => e.tick > tick);
    // Recompute current/max dwell cleanly from retained plate events.
    _currentDwell.clear();
    _maxDwell.clear();
    final activeStartTick = <String, int>{};
    for (final ev in _events) {
      if (ev.pressed) {
        activeStartTick[ev.plateId] = ev.tick;
      } else {
        final start = activeStartTick.remove(ev.plateId);
        if (start != null) {
          final dur = (ev.tick - start) * fixedDt;
          if (dur > (_maxDwell[ev.plateId] ?? 0.0)) {
            _maxDwell[ev.plateId] = dur;
          }
        }
      }
    }
    for (final entry in activeStartTick.entries) {
      final dur = (tick - entry.value) * fixedDt;
      _currentDwell[entry.key] = dur;
      if (dur > (_maxDwell[entry.key] ?? 0.0)) {
        _maxDwell[entry.key] = dur;
      }
    }
  }

  RecordedTimeline buildTimeline({
    List<PlacedDiceTile> placedDiceTiles = const [],
  }) {
    return RecordedTimeline(
      fixedDt: fixedDt,
      samples: List.unmodifiable(_samples),
      plateEvents: List.unmodifiable(_events),
      plateMaxDwellSeconds: Map.unmodifiable(_maxDwell),
      placedDiceTiles: List.unmodifiable(placedDiceTiles),
    );
  }
}
