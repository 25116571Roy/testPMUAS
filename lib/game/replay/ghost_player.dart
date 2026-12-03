import 'replay_sample.dart';

/// Deterministic Run 2 playback controller for the recorded Run 1 ghost.
/// Rule: when playback reaches the end of the timeline, the ghost stays at
/// its final recorded position.
class GhostPlayer {
  GhostPlayer(this.timeline);

  final RecordedTimeline timeline;
  int currentTick = 0;

  bool get hasRecording => !timeline.isEmpty;

  bool get isFinished =>
      !hasRecording || currentTick >= timeline.samples.length - 1;

  double get playbackTimeSeconds => currentTick * timeline.fixedDt;

  double get totalTimeSeconds => timeline.durationSeconds;

  void reset() {
    currentTick = 0;
  }

  void setTick(int tick) {
    if (tick < 0) {
      currentTick = 0;
    } else {
      currentTick = tick;
    }
  }

  void step() {
    if (!hasRecording) return;
    currentTick++;
  }

  /// Returns the ghost sample for [currentTick], clamped to the final sample.
  ReplaySample? get currentSample => sampleAtTick(currentTick);

  ReplaySample? sampleAtTick(int tick) {
    if (!hasRecording) return null;
    final idx = tick.clamp(0, timeline.samples.length - 1);
    return timeline.samples[idx];
  }

  /// Interpolated position for continuous time queries.
  ReplaySample? sampleAtTime(double timeSeconds) {
    if (!hasRecording) return null;
    if (timeSeconds <= 0) return timeline.samples.first;
    final dt = timeline.fixedDt;
    if (dt <= 0) return timeline.samples.first;
    final exactIdx = timeSeconds / dt;
    final low = exactIdx.floor();
    if (low >= timeline.samples.length - 1) {
      return timeline.samples.last;
    }
    final high = low + 1;
    final frac = exactIdx - low;
    final a = timeline.samples[low];
    final b = timeline.samples[high];
    return ReplaySample(
      tick: low,
      time: timeSeconds,
      x: a.x + (b.x - a.x) * frac,
      y: a.y + (b.y - a.y) * frac,
      radius: a.radius + (b.radius - a.radius) * frac,
      mass: a.mass + (b.mass - a.mass) * frac,
    );
  }
}
