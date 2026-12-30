/// Types of hazard/penalty events triggered during simulation.
enum HazardEventType {
  pitFall,
  tripwireReset,
  spikeHit,
  ghostTouch,
  wallCrush,
}

class HazardEvent {
  const HazardEvent({
    required this.type,
    required this.message,
    required this.penaltySeconds,
  });

  final HazardEventType type;
  final String message;
  final double penaltySeconds;
}
