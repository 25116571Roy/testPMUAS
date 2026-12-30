import '../mechanics/dice_effect.dart';

/// Single deterministic sample captured during Run 1.
class ReplaySample {
  const ReplaySample({
    required this.tick,
    required this.time,
    required this.x,
    required this.y,
    required this.radius,
    required this.mass,
  });

  final int tick;
  final double time;
  final double x;
  final double y;
  final double radius;
  final double mass;
}

/// Plate occupancy transition captured during Run 1.
class PlateEvent {
  const PlateEvent({
    required this.tick,
    required this.plateId,
    required this.pressed,
  });

  final int tick;
  final String plateId;
  final bool pressed;
}

/// Immutable timeline produced by Run 1 for Run 2 ghost playback and dice layout.
class RecordedTimeline {
  const RecordedTimeline({
    required this.fixedDt,
    required this.samples,
    required this.plateEvents,
    required this.plateMaxDwellSeconds,
    this.placedDiceTiles = const [],
  });

  final double fixedDt;
  final List<ReplaySample> samples;
  final List<PlateEvent> plateEvents;
  final Map<String, double> plateMaxDwellSeconds;
  final List<PlacedDiceTile> placedDiceTiles;

  bool get isEmpty => samples.isEmpty;
  int get length => samples.length;
  double get durationSeconds => samples.isEmpty ? 0.0 : samples.last.time;
}
