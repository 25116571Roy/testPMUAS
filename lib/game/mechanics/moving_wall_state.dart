import 'dart:math' as math;

import '../maze/level_definition.dart';

/// Deterministic runtime state for a single [MovingWallDef] with multi-waypoint support.
///
/// Tracks current segment index, segment progress, traversal direction, endpoint pause,
/// plate-controlled stop timers, and Grow-induced slowdown/stop so checkpoints restore
/// moving walls without drift.
class MovingWallState {
  MovingWallState(this.def) : currentRect = def.rect;

  final MovingWallDef def;

  int segmentIndex = 0;
  double segmentProgress = 0.0;
  int direction = 1;
  double pauseTimer = 0.0;
  double stopTimer = 0.0;
  bool heldStop = false;
  bool foreverStopped = false;
  double growSpeedScale = 1.0;

  MazeRect currentRect;
  double vx = 0.0;
  double vy = 0.0;

  /// Position delta produced by the most recent [step] call.
  double lastDx = 0.0;
  double lastDy = 0.0;

  int _prevStepSegmentIndex = 0;
  double _prevStepSegmentProgress = 0.0;
  int _prevStepDirection = 1;
  double _prevStepPauseTimer = 0.0;
  MazeRect? _prevStepRect;

  /// Backwards-compatible alias for [segmentProgress].
  double get progress => segmentProgress;

  bool get isStoppedByPlate => stopTimer > 0.0 || heldStop || foreverStopped;
  bool get isPausedAtEndpoint => pauseTimer > 0.0;

  int _nextNodeIndex(int fromIdx, int dir, int count) {
    if (count <= 1) return 0;
    if (def.loopMode == MovingWallLoopMode.loop) {
      return (fromIdx + 1) % count;
    }
    if (dir >= 0) {
      return fromIdx + 1 < count ? fromIdx + 1 : fromIdx - 1;
    }
    return fromIdx - 1 >= 0 ? fromIdx - 1 : fromIdx + 1;
  }

  /// Active strength of the segment currently being traversed (toward target waypoint).
  double get currentStrength {
    final nodes = def.routeNodes;
    if (nodes.length <= 1) return def.strength;
    final safeIdx = segmentIndex.clamp(0, nodes.length - 1);
    final targetIdx = _nextNodeIndex(safeIdx, direction, nodes.length);
    return nodes[targetIdx].strength;
  }

  MazeRect _rectAtSegment(int segIdx, double segProg, int dir) {
    final nodes = def.routeNodes;
    if (nodes.length <= 1) return def.rect;
    final safeIdx = segIdx.clamp(0, nodes.length - 1);
    final targetIdx = _nextNodeIndex(safeIdx, dir, nodes.length);
    final a = nodes[safeIdx];
    final b = nodes[targetIdx];
    final p = segProg.clamp(0.0, 1.0);
    return MazeRect(
      a.x + (b.x - a.x) * p,
      a.y + (b.y - a.y) * p,
      def.rect.w,
      def.rect.h,
    );
  }

  void reset() {
    segmentIndex = 0;
    segmentProgress = 0.0;
    direction = 1;
    pauseTimer = 0.0;
    stopTimer = 0.0;
    heldStop = false;
    foreverStopped = false;
    growSpeedScale = 1.0;
    currentRect = def.rect;
    vx = 0.0;
    vy = 0.0;
    lastDx = 0.0;
    lastDy = 0.0;
    _prevStepRect = null;
  }

  void restoreFrom(MovingWallSnapshot snap) {
    segmentIndex = snap.segmentIndex;
    segmentProgress = snap.segmentProgress;
    direction = snap.direction;
    pauseTimer = snap.pauseTimer;
    stopTimer = snap.stopTimer;
    heldStop = snap.heldStop;
    foreverStopped = snap.foreverStopped;
    growSpeedScale = snap.growSpeedScale;
    currentRect = _rectAtSegment(segmentIndex, segmentProgress, direction);
    vx = 0.0;
    vy = 0.0;
    lastDx = 0.0;
    lastDy = 0.0;
    _prevStepRect = null;
  }

  MovingWallSnapshot snapshot() => MovingWallSnapshot(
        segmentIndex: segmentIndex,
        segmentProgress: segmentProgress,
        direction: direction,
        pauseTimer: pauseTimer,
        stopTimer: stopTimer,
        heldStop: heldStop,
        foreverStopped: foreverStopped,
        growSpeedScale: growSpeedScale,
      );

  /// Advances the moving wall deterministically by [dt] seconds.
  void step(double dt) {
    final prevRect = currentRect;
    _prevStepSegmentIndex = segmentIndex;
    _prevStepSegmentProgress = segmentProgress;
    _prevStepDirection = direction;
    _prevStepPauseTimer = pauseTimer;
    _prevStepRect = prevRect;
    lastDx = 0.0;
    lastDy = 0.0;
    vx = 0.0;
    vy = 0.0;

    if (dt <= 0.0) return;

    if (stopTimer > 0.0) {
      stopTimer = (stopTimer - dt).clamp(0.0, double.infinity);
    }
    if (isStoppedByPlate) return;

    final nodes = def.routeNodes;
    if (nodes.length <= 1) return;

    if (pauseTimer > 0.0) {
      pauseTimer = (pauseTimer - dt).clamp(0.0, double.infinity);
      return;
    }

    if (growSpeedScale <= 0.0) return;

    final safeIdx = segmentIndex.clamp(0, nodes.length - 1);
    final targetIdx = _nextNodeIndex(safeIdx, direction, nodes.length);
    final fromNode = nodes[safeIdx];
    final toNode = nodes[targetIdx];
    final dx = toNode.x - fromNode.x;
    final dy = toNode.y - fromNode.y;
    final dist = math.sqrt(dx * dx + dy * dy);

    final segDuration = (def.waypoints.isEmpty && def.duration > 0.0)
        ? def.duration
        : (toNode.speed > 0.0 ? dist / toNode.speed : 0.0);

    if (dist < 1e-6 || segDuration <= 0.0) {
      _arriveAt(targetIdx, nodes.length, toNode.pause);
      currentRect = _rectAtSegment(segmentIndex, segmentProgress, direction);
      return;
    }

    segmentProgress += (dt / segDuration) * growSpeedScale;

    if (segmentProgress >= 1.0) {
      _arriveAt(targetIdx, nodes.length, toNode.pause);
    }

    currentRect = _rectAtSegment(segmentIndex, segmentProgress, direction);
    lastDx = currentRect.x - prevRect.x;
    lastDy = currentRect.y - prevRect.y;
    vx = lastDx / dt;
    vy = lastDy / dt;
  }

  /// Reverts the most recent [step] motion (used when Grow blocks a weaker wall on contact).
  void undoLastStep() {
    final prev = _prevStepRect;
    if (prev == null) return;
    segmentIndex = _prevStepSegmentIndex;
    segmentProgress = _prevStepSegmentProgress;
    direction = _prevStepDirection;
    pauseTimer = _prevStepPauseTimer;
    currentRect = prev;
    vx = 0.0;
    vy = 0.0;
    lastDx = 0.0;
    lastDy = 0.0;
    _prevStepRect = null;
  }

  void _arriveAt(int targetIdx, int count, double arrivalPause) {
    segmentProgress = 0.0;
    pauseTimer = arrivalPause > 0.0 ? arrivalPause : 0.0;
    if (def.loopMode == MovingWallLoopMode.loop) {
      segmentIndex = targetIdx;
      direction = 1;
      return;
    }
    segmentIndex = targetIdx;
    if (targetIdx >= count - 1) {
      direction = -1;
    } else if (targetIdx <= 0) {
      direction = 1;
    }
  }
}

class MovingWallSnapshot {
  const MovingWallSnapshot({
    required this.segmentIndex,
    required this.segmentProgress,
    required this.direction,
    required this.pauseTimer,
    required this.stopTimer,
    required this.heldStop,
    required this.foreverStopped,
    required this.growSpeedScale,
  });

  final int segmentIndex;
  final double segmentProgress;
  final int direction;
  final double pauseTimer;
  final double stopTimer;
  final bool heldStop;
  final bool foreverStopped;
  final double growSpeedScale;
}
