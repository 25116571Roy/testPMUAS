import 'dart:math' as math;

import '../mechanics/dice_effect.dart';
import 'maze_map.dart';

/// Axis-aligned rectangle in grid-cell coordinates.
class MazeRect {
  const MazeRect(this.x, this.y, this.w, this.h);

  final double x;
  final double y;
  final double w;
  final double h;

  double get right => x + w;
  double get bottom => y + h;
  double get centerX => x + w / 2;
  double get centerY => y + h / 2;

  bool containsPoint(double px, double py) =>
      px >= x && px <= right && py >= y && py <= bottom;

  bool overlapsCircle(double cx, double cy, double r) {
    final px = cx.clamp(x, right);
    final py = cy.clamp(y, bottom);
    final dx = cx - px;
    final dy = cy - py;
    return dx * dx + dy * dy < r * r;
  }

  bool overlapsRect(MazeRect other) {
    return x < other.right &&
        right > other.x &&
        y < other.bottom &&
        bottom > other.y;
  }

  factory MazeRect.fromJson(Map<String, dynamic> json) {
    return MazeRect(
      (json['x'] as num?)?.toDouble() ?? 0.0,
      (json['y'] as num?)?.toDouble() ?? 0.0,
      (json['w'] as num?)?.toDouble() ?? 1.0,
      (json['h'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

/// Controls which run(s) an authored object exists and is active in.
enum RunAvailability {
  both,
  run1Only,
  run2Only;

  String get label => switch (this) {
        RunAvailability.both => 'Both Runs',
        RunAvailability.run1Only => 'Run 1 Only',
        RunAvailability.run2Only => 'Run 2 Only',
      };

  String get shortBadge => switch (this) {
        RunAvailability.both => '',
        RunAvailability.run1Only => 'R1',
        RunAvailability.run2Only => 'R2',
      };

  bool get isActiveInRun1 => this != RunAvailability.run2Only;
  bool get isActiveInRun2 => this != RunAvailability.run1Only;

  static RunAvailability fromName(String? raw) {
    return switch (raw?.trim()) {
      'run1Only' || 'run1' => RunAvailability.run1Only,
      'run2Only' || 'run2' => RunAvailability.run2Only,
      _ => RunAvailability.both,
    };
  }
}

class WallDef {
  const WallDef({
    required this.id,
    required this.rect,
    this.phaseCompatible = false,
    this.bouncy = false,
    this.isBarrier = false,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final bool phaseCompatible;
  final bool bouncy;
  final bool isBarrier;
  final RunAvailability runAvailability;
}

class PitDef {
  const PitDef({
    required this.id,
    required this.rect,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final RunAvailability runAvailability;

  /// Grow's rectangular-pit rule (`Ball_Mechanics.md`):
  /// safe iff at least one authored tile dimension is exactly 1 tile.
  bool get isGrowSafe =>
      (rect.w - 1.0).abs() < 1e-6 || (rect.h - 1.0).abs() < 1e-6;
}

enum PlateDurationMode { whileHeld, timed, permanent, semiPermanent }

enum PlateTargetAction { disable, rotateArrow }

class PressurePlateDef {
  const PressurePlateDef({
    required this.id,
    required this.rect,
    this.minWeight = 1.0,
    this.requiredDwellSeconds = 0.0,
    this.activationDelaySeconds = 0.0,
    this.linkedTargetIds = const [],
    this.durationMode = PlateDurationMode.whileHeld,
    this.targetAction = PlateTargetAction.disable,
    this.arrowRotationDelta = 90.0,
    this.effectDurationSeconds = 0.0,
    this.refreshWhileOccupied = true,
    this.endOnRelease = false,
    this.label,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final double minWeight;
  final double requiredDwellSeconds;
  final double activationDelaySeconds;
  final List<String> linkedTargetIds;
  final PlateDurationMode durationMode;
  final PlateTargetAction targetAction;
  final double arrowRotationDelta;
  final double effectDurationSeconds;
  final bool refreshWhileOccupied;
  final bool endOnRelease;
  final String? label;
  final RunAvailability runAvailability;
}

enum PlateLogicMode { and, or }

class DoorDef {
  const DoorDef({
    required this.id,
    required this.rect,
    this.linkedPlateIds = const [],
    this.logicMode = PlateLogicMode.and,
    this.phaseCompatible = false,
    this.openInRun1 = false,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final List<String> linkedPlateIds;
  final PlateLogicMode logicMode;
  final bool phaseCompatible;

  /// Optional helper: if true, this door starts open during Run 1 (recording)
  /// and closes in Run 2 until its linked plates/tripwires open it.
  final bool openInRun1;
  final RunAvailability runAvailability;
}

/// Single destination waypoint along a [MovingWallDef]'s authored route.
///
/// [speed] and [strength] apply while traveling toward this waypoint;
/// [pause] applies upon arriving at this waypoint.
class MovingWallWaypoint {
  const MovingWallWaypoint({
    required this.x,
    required this.y,
    this.speed = 2.0,
    this.pause = 0.5,
    this.strength = 1.5,
  });

  final double x;
  final double y;
  final double speed;
  final double pause;
  final double strength;
}

enum MovingWallLoopMode { pingPong, loop }

class MovingWallDef {
  const MovingWallDef({
    required this.id,
    required this.rect,
    required this.toX,
    required this.toY,
    this.speed = 2.0,
    this.duration = 0.0,
    this.pause = 0.5,
    this.strength = 1.5,
    this.waypoints = const [],
    this.loopMode = MovingWallLoopMode.pingPong,
    this.attachable = true,
    this.phaseCompatible = false,
    this.bouncy = true,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final double toX;
  final double toY;
  final double speed;
  final double duration;
  final double pause;
  final double strength;
  final List<MovingWallWaypoint> waypoints;
  final MovingWallLoopMode loopMode;
  final bool attachable;
  final bool phaseCompatible;
  final bool bouncy;
  final RunAvailability runAvailability;

  /// Ordered destination waypoints after the wall's origin `(rect.x, rect.y)`.
  List<MovingWallWaypoint> get effectiveWaypoints => waypoints.isNotEmpty
      ? waypoints
      : [
          MovingWallWaypoint(
            x: toX,
            y: toY,
            speed: speed,
            pause: pause,
            strength: strength,
          ),
        ];

  /// Full node sequence starting with origin `(rect.x, rect.y)` at index 0.
  List<MovingWallWaypoint> get routeNodes => [
        MovingWallWaypoint(
          x: rect.x,
          y: rect.y,
          speed: speed,
          pause: pause,
          strength: strength,
        ),
        ...effectiveWaypoints,
      ];

  double get pathDistance {
    final dx = toX - rect.x;
    final dy = toY - rect.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  double get oneWayDuration {
    final dist = pathDistance;
    if (dist < 1e-6) return 0.0;
    if (duration > 0) return duration;
    return speed > 0 ? dist / speed : 0.0;
  }

  MazeRect rectAtProgress(double progress) {
    final p = progress.clamp(0.0, 1.0);
    return MazeRect(
      rect.x + (toX - rect.x) * p,
      rect.y + (toY - rect.y) * p,
      rect.w,
      rect.h,
    );
  }
}

class SpikeDef {
  const SpikeDef({
    required this.id,
    required this.rect,
    this.parentWallId,
    this.offsetX = 0.0,
    this.offsetY = 0.0,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final String? parentWallId;
  final double offsetX;
  final double offsetY;
  final RunAvailability runAvailability;

  bool get isAttached => parentWallId != null && parentWallId!.isNotEmpty;

  MazeRect resolveWorldRect(MazeRect? parentRect) {
    if (parentRect == null) return rect;
    return MazeRect(
      parentRect.x + offsetX,
      parentRect.y + offsetY,
      rect.w,
      rect.h,
    );
  }
}

enum TripwireAction { reset, openDoor }

class TripwireDef {
  const TripwireDef({
    required this.id,
    required this.rect,
    this.action = TripwireAction.reset,
    this.targetDoorId = '',
    this.openDuration = 0.0,
    this.lowSensor = false,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final TripwireAction action;
  final String targetDoorId;
  final double openDuration;

  /// Legacy visual cue; per `Ball_Mechanics.md`, Shrink is immune to all tripwires.
  final bool lowSensor;
  final RunAvailability runAvailability;
}

class ArrowTileDef {
  const ArrowTileDef({
    required this.id,
    required this.rect,
    required this.angleDegrees,
    this.force = 30.0,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final double angleDegrees;
  final double force;
  final RunAvailability runAvailability;

  double get dirX => math.cos(angleDegrees * math.pi / 180.0);
  double get dirY => math.sin(angleDegrees * math.pi / 180.0);

  static double parseDirection(String? dir) {
    return switch (dir?.toLowerCase()) {
      'right' => 0,
      'downright' => 45,
      'down' => 90,
      'downleft' => 135,
      'left' => 180,
      'upleft' => 225,
      'up' => 270,
      'upright' => 315,
      _ => 0,
    };
  }
}

class CheckpointDef {
  const CheckpointDef({
    required this.id,
    required this.rect,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final RunAvailability runAvailability;
}

/// Pre-authored dice-changing floor tile placed in a level / Level Maker.
class DiceTileDef {
  const DiceTileDef({
    required this.id,
    required this.rect,
    this.effect = DiceEffect.sticky,
    this.triggerOnce = true,
    this.runAvailability = RunAvailability.both,
  });

  final String id;
  final MazeRect rect;
  final DiceEffect effect;
  final bool triggerOnce;
  final RunAvailability runAvailability;
}

/// Complete data-driven definition for a single Loop Dice Maze level.
class LevelDefinition {
  const LevelDefinition({
    required this.id,
    required this.order,
    required this.name,
    required this.subtitle,
    required this.mazeMap,
    required this.spawnRect,
    required this.exitRect,
    required this.walls,
    required this.pits,
    required this.plates,
    required this.doors,
    required this.movingWalls,
    required this.spikes,
    required this.tripwires,
    required this.arrows,
    required this.checkpoints,
    this.diceTiles = const [],
    this.startingBallType = DiceEffect.none,
    this.dicePlacementPoolSize = 4,
    this.allowedDiceFaces = DiceEffect.allFaces,
    this.allowMultipleDiceOnTile = false,
    this.tutorialHints = const [],
  });

  final String id;
  final int order;
  final String name;
  final String subtitle;
  final MazeMap mazeMap;
  final MazeRect spawnRect;
  final MazeRect exitRect;
  final List<WallDef> walls;
  final List<PitDef> pits;
  final List<PressurePlateDef> plates;
  final List<DoorDef> doors;
  final List<MovingWallDef> movingWalls;
  final List<SpikeDef> spikes;
  final List<TripwireDef> tripwires;
  final List<ArrowTileDef> arrows;
  final List<CheckpointDef> checkpoints;
  final List<DiceTileDef> diceTiles;

  /// Run 2 starting ball profile authored in level data.
  final DiceEffect startingBallType;

  /// Shared Run 1 placement budget across all dice face buttons.
  final int dicePlacementPoolSize;

  /// Allowed dice faces in Run 1 (defaults to all 6).
  final List<DiceEffect> allowedDiceFaces;

  /// Whether multiple placed dice tiles may occupy one grid tile.
  final bool allowMultipleDiceOnTile;

  final List<String> tutorialHints;

  int get width => mazeMap.width;
  int get height => mazeMap.height;
}
