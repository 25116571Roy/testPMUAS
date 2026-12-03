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

  factory MazeRect.fromJson(Map<String, dynamic> json) {
    return MazeRect(
      (json['x'] as num).toDouble(),
      (json['y'] as num).toDouble(),
      (json['w'] as num?)?.toDouble() ?? 1.0,
      (json['h'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class WallDef {
  const WallDef({
    required this.id,
    required this.rect,
    this.phaseCompatible = false,
    this.bouncy = true,
    this.isBarrier = false,
  });

  final String id;
  final MazeRect rect;
  final bool phaseCompatible;
  final bool bouncy;
  final bool isBarrier;
}

class PitDef {
  const PitDef({
    required this.id,
    required this.rect,
    this.crossSpeed = 0,
  });

  final String id;
  final MazeRect rect;
  final double crossSpeed;
}

class PressurePlateDef {
  const PressurePlateDef({
    required this.id,
    required this.rect,
    this.minWeight = 1.0,
    this.requiredDwellSeconds = 0.0,
    this.label,
  });

  final String id;
  final MazeRect rect;
  final double minWeight;
  final double requiredDwellSeconds;
  final String? label;
}

class DoorDef {
  const DoorDef({
    required this.id,
    required this.rect,
    this.linkedPlateIds = const [],
    this.phaseCompatible = false,
    this.openInRun1 = false,
  });

  final String id;
  final MazeRect rect;
  final List<String> linkedPlateIds;
  final bool phaseCompatible;

  /// Optional helper: if true, this door starts open during Run 1 (recording)
  /// and closes in Run 2 until its linked plates/tripwires open it.
  final bool openInRun1;
}

class MovingWallDef {
  const MovingWallDef({
    required this.id,
    required this.rect,
    required this.toX,
    required this.toY,
    this.speed = 2.0,
    this.duration = 0.0,
    this.pause = 0.5,
    this.phaseCompatible = false,
    this.bouncy = true,
  });

  final String id;
  final MazeRect rect;
  final double toX;
  final double toY;
  final double speed;
  final double duration;
  final double pause;
  final bool phaseCompatible;
  final bool bouncy;

  MazeRect rectAtTime(double t) {
    final dx = toX - rect.x;
    final dy = toY - rect.y;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1e-6) return rect;
    final oneWay = duration > 0 ? duration : (speed > 0 ? dist / speed : 0.0);
    if (oneWay <= 0) return rect;
    final p = math.max(0.0, pause);
    final period = 2.0 * (oneWay + p);
    final u = ((t % period) + period) % period;
    final double s;
    if (u < oneWay) {
      s = u / oneWay;
    } else if (u < oneWay + p) {
      s = 1.0;
    } else if (u < 2 * oneWay + p) {
      s = 1.0 - (u - oneWay - p) / oneWay;
    } else {
      s = 0.0;
    }
    return MazeRect(rect.x + dx * s, rect.y + dy * s, rect.w, rect.h);
  }

  ({double vx, double vy}) velocityAtTime(double t) {
    const eps = 1.0 / 240.0;
    final a = rectAtTime(t);
    final b = rectAtTime(t - eps);
    return (vx: (a.x - b.x) / eps, vy: (a.y - b.y) / eps);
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
  });

  final String id;
  final MazeRect rect;
  final TripwireAction action;
  final String targetDoorId;
  final double openDuration;

  /// When true, the Shrunken ball can pass underneath without triggering it.
  final bool lowSensor;
}

class ArrowTileDef {
  const ArrowTileDef({
    required this.id,
    required this.rect,
    required this.angleDegrees,
    this.force = 30.0,
  });

  final String id;
  final MazeRect rect;
  final double angleDegrees;
  final double force;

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
  const CheckpointDef({required this.id, required this.rect});

  final String id;
  final MazeRect rect;
}

enum DiceTriggerMode { sequence, fixed }

class DiceTriggerDef {
  const DiceTriggerDef({
    required this.id,
    required this.rect,
    this.mode = DiceTriggerMode.sequence,
    this.fixedEffect = DiceEffect.sticky,
    this.once = true,
  });

  final String id;
  final MazeRect rect;
  final DiceTriggerMode mode;
  final DiceEffect fixedEffect;
  final bool once;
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
    required this.tripwires,
    required this.arrows,
    required this.checkpoints,
    required this.diceTriggers,
    required this.diceSequence,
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
  final List<TripwireDef> tripwires;
  final List<ArrowTileDef> arrows;
  final List<CheckpointDef> checkpoints;
  final List<DiceTriggerDef> diceTriggers;
  final DiceSequenceConfig diceSequence;
  final List<String> tutorialHints;

  int get width => mazeMap.width;
  int get height => mazeMap.height;
}
