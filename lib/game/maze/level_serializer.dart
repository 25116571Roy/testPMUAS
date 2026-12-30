import 'dart:convert';
import 'dart:math' as math;

import '../mechanics/dice_effect.dart';
import 'level_definition.dart';
import 'maze_map.dart';
import 'tile.dart';

/// Validation report for a [LevelDefinition] authored in the Level Maker.
class LevelValidationResult {
  const LevelValidationResult({
    this.errors = const [],
    this.warnings = const [],
  });

  final List<String> errors;
  final List<String> warnings;

  bool get isValid => errors.isEmpty;
}

/// Serializes, validates, and mutates [LevelDefinition] instances in the exact
/// JSON schema used by `assets/levels/level_*.json`.
class LevelSerializer {
  LevelSerializer._();

  static const int minGridSize = 4;
  static const int maxGridSize = 24;

  static double _round3(double v) => (v * 1000.0).round() / 1000.0;

  static num _jsonNum(double v) {
    final r = _round3(v);
    if ((r - r.roundToDouble()).abs() < 1e-6) {
      return r.round();
    }
    return r;
  }

  static bool _isUnitGridCell(MazeRect r, int w, int h) {
    final ix = r.x.round();
    final iy = r.y.round();
    return (r.x - ix).abs() < 1e-4 &&
        (r.y - iy).abs() < 1e-4 &&
        (r.w - 1.0).abs() < 1e-4 &&
        (r.h - 1.0).abs() < 1e-4 &&
        ix >= 0 &&
        ix < w &&
        iy >= 0 &&
        iy < h;
  }

  static String? _angleToCardinalDir(double angleDeg) {
    final norm = ((angleDeg % 360) + 360) % 360;
    const dirs = <int, String>{
      0: 'right',
      45: 'downright',
      90: 'down',
      135: 'downleft',
      180: 'left',
      225: 'upleft',
      270: 'up',
      315: 'upright',
    };
    for (final entry in dirs.entries) {
      if ((norm - entry.key).abs() < 0.5) return entry.value;
    }
    return null;
  }

  /// Creates a starter bordered chamber template ready for editing.
  static LevelDefinition blankTemplate({
    String id = 'custom_chamber_01',
    int order = 4,
    String name = 'Custom Chamber',
    String subtitle = 'Player-created puzzle chamber',
    int width = 10,
    int height = 10,
  }) {
    final w = width.clamp(minGridSize, maxGridSize);
    final h = height.clamp(minGridSize, maxGridSize);
    final tiles = List.generate(h, (y) {
      return List.generate(w, (x) {
        if (x == 0 || y == 0 || x == w - 1 || y == h - 1) {
          return TileType.wall;
        }
        if (x == 1 && y == 1) return TileType.spawn;
        if (x == w - 2 && y == h - 2) return TileType.exit;
        return TileType.floor;
      });
    });

    final walls = <WallDef>[];
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        if (tiles[y][x] == TileType.wall) {
          walls.add(
            WallDef(
              id: 'grid_wall_${x}_$y',
              rect: MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0),
            ),
          );
        }
      }
    }

    return LevelDefinition(
      id: id,
      order: order,
      name: name,
      subtitle: subtitle,
      mazeMap: MazeMap(width: w, height: h, tiles: tiles),
      spawnRect: const MazeRect(1, 1, 1, 1),
      exitRect: MazeRect((w - 2).toDouble(), (h - 2).toDouble(), 1, 1),
      walls: List.unmodifiable(walls),
      pits: const [],
      plates: const [],
      doors: const [],
      movingWalls: const [],
      spikes: const [],
      tripwires: const [],
      arrows: const [],
      checkpoints: const [],
      startingBallType: DiceEffect.none,
      dicePlacementPoolSize: 4,
      allowedDiceFaces: DiceEffect.allFaces,
      allowMultipleDiceOnTile: false,
      tutorialHints: const [
        'RUN 1: Record your path and place dice tiles for Run 2.',
        'RUN 2: Cooperate with your Ghost and reach EXIT.',
      ],
    );
  }

  /// Updates a grid cell ([x], [y]) to [type] and keeps [walls], [pits],
  /// [spawnRect], and [exitRect] synchronized.
  static LevelDefinition setGridTile(
    LevelDefinition level,
    int x,
    int y,
    TileType type,
  ) {
    final w = level.width;
    final h = level.height;
    if (x < 0 || x >= w || y < 0 || y >= h) return level;

    final tiles = [
      for (var ry = 0; ry < h; ry++)
        [for (var rx = 0; rx < w; rx++) level.mazeMap.tileAt(rx, ry)],
    ];

    if (type == TileType.spawn) {
      for (var ry = 0; ry < h; ry++) {
        for (var rx = 0; rx < w; rx++) {
          if (tiles[ry][rx] == TileType.spawn) {
            tiles[ry][rx] = TileType.floor;
          }
        }
      }
    } else if (type == TileType.exit) {
      for (var ry = 0; ry < h; ry++) {
        for (var rx = 0; rx < w; rx++) {
          if (tiles[ry][rx] == TileType.exit) {
            tiles[ry][rx] = TileType.floor;
          }
        }
      }
    }

    tiles[y][x] = type;

    final gridWallId = 'grid_wall_${x}_$y';
    final nextWalls = level.walls.where((wall) => wall.id != gridWallId).toList();
    if (type == TileType.wall) {
      nextWalls.add(
        WallDef(
          id: gridWallId,
          rect: MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0),
        ),
      );
    }

    final gridPitId = 'grid_pit_${x}_$y';
    final nextPits = level.pits.where((pit) => pit.id != gridPitId).toList();
    if (type == TileType.pit) {
      nextPits.add(
        PitDef(
          id: gridPitId,
          rect: MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0),
        ),
      );
    }

    final nextSpawn = type == TileType.spawn
        ? MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0)
        : level.spawnRect;
    final nextExit = type == TileType.exit
        ? MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0)
        : level.exitRect;

    return level.copyWith(
      mazeMap: MazeMap(width: w, height: h, tiles: tiles),
      spawnRect: nextSpawn,
      exitRect: nextExit,
      walls: List.unmodifiable(nextWalls),
      pits: List.unmodifiable(nextPits),
    );
  }

  /// Resizes the chamber grid to [newWidth] × [newHeight], preserving inner tiles
  /// and objects that fit within the new bounds and keeping a solid outer border.
  static LevelDefinition resizeGrid(
    LevelDefinition level,
    int newWidth,
    int newHeight,
  ) {
    final nw = newWidth.clamp(minGridSize, maxGridSize);
    final nh = newHeight.clamp(minGridSize, maxGridSize);
    final tiles = List.generate(nh, (y) {
      return List.generate(nw, (x) {
        if (x == 0 || y == 0 || x == nw - 1 || y == nh - 1) {
          return TileType.wall;
        }
        if (x < level.width - 1 && y < level.height - 1) {
          final old = level.mazeMap.tileAt(x, y);
          if (old != TileType.spawn && old != TileType.exit) {
            return old;
          }
        }
        return TileType.floor;
      });
    });

    final sx = level.spawnRect.x.round().clamp(1, nw - 2);
    final sy = level.spawnRect.y.round().clamp(1, nh - 2);
    var ex = level.exitRect.x.round().clamp(1, nw - 2);
    var ey = level.exitRect.y.round().clamp(1, nh - 2);
    if (ex == sx && ey == sy) {
      ex = nw - 2;
      ey = nh - 2;
    }
    tiles[sy][sx] = TileType.spawn;
    tiles[ey][ex] = TileType.exit;

    final customWalls = level.walls
        .where(
          (w) =>
              !w.id.startsWith('grid_wall_') &&
              w.rect.x < nw &&
              w.rect.y < nh,
        )
        .toList();
    final gridWalls = <WallDef>[
      for (var y = 0; y < nh; y++)
        for (var x = 0; x < nw; x++)
          if (tiles[y][x] == TileType.wall)
            WallDef(
              id: 'grid_wall_${x}_$y',
              rect: MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0),
            ),
    ];

    final pits = level.pits
        .where((p) => !p.id.startsWith('grid_pit_') && p.rect.x < nw && p.rect.y < nh)
        .toList();

    return level.copyWith(
      mazeMap: MazeMap(width: nw, height: nh, tiles: tiles),
      spawnRect: MazeRect(sx.toDouble(), sy.toDouble(), 1.0, 1.0),
      exitRect: MazeRect(ex.toDouble(), ey.toDouble(), 1.0, 1.0),
      walls: List.unmodifiable([...gridWalls, ...customWalls]),
      pits: List.unmodifiable(pits),
      plates: level.plates.where((p) => p.rect.x < nw && p.rect.y < nh).toList(),
      doors: level.doors.where((d) => d.rect.x < nw && d.rect.y < nh).toList(),
      movingWalls:
          level.movingWalls.where((m) => m.rect.x < nw && m.rect.y < nh).toList(),
      spikes: level.spikes.where((s) => s.rect.x < nw && s.rect.y < nh).toList(),
      tripwires:
          level.tripwires.where((t) => t.rect.x < nw && t.rect.y < nh).toList(),
      arrows: level.arrows.where((a) => a.rect.x < nw && a.rect.y < nh).toList(),
      checkpoints:
          level.checkpoints.where((c) => c.rect.x < nw && c.rect.y < nh).toList(),
      diceTiles:
          level.diceTiles.where((d) => d.rect.x < nw && d.rect.y < nh).toList(),
    );
  }

  /// Validates chamber structure, spawn/exit placement, and object links.
  static LevelValidationResult validate(LevelDefinition level) {
    final errors = <String>[];
    final warnings = <String>[];

    if (level.id.trim().isEmpty) {
      errors.add('Level ID cannot be empty.');
    }
    if (level.name.trim().isEmpty) {
      errors.add('Level Name cannot be empty.');
    }
    if (level.width < minGridSize || level.height < minGridSize) {
      errors.add('Grid dimensions must be at least ${minGridSize}x$minGridSize.');
    }
    if (level.dicePlacementPoolSize < 0) {
      errors.add('Dice placement pool cannot be negative.');
    }
    if (level.allowedDiceFaces.isEmpty) {
      errors.add('At least one dice face must be allowed.');
    }

    bool inBounds(MazeRect r) =>
        r.x >= 0 &&
        r.y >= 0 &&
        r.right <= level.width + 1e-6 &&
        r.bottom <= level.height + 1e-6;

    if (!inBounds(level.spawnRect)) {
      errors.add('Spawn position is outside grid bounds.');
    }
    if (!inBounds(level.exitRect)) {
      errors.add('Exit position is outside grid bounds.');
    }
    if (level.spawnRect.overlapsRect(level.exitRect)) {
      warnings.add('Spawn and Exit overlap on the same tile.');
    }

    for (final w in level.walls) {
      if (w.rect.overlapsCircle(level.spawnRect.centerX, level.spawnRect.centerY, 0.25)) {
        errors.add('Spawn is blocked by wall "${w.id}".');
      }
      if (w.rect.overlapsCircle(level.exitRect.centerX, level.exitRect.centerY, 0.25)) {
        errors.add('Exit is blocked by wall "${w.id}".');
      }
    }

    final plateIds = level.plates.map((p) => p.id).toSet();
    final doorIds = level.doors.map((d) => d.id).toSet();
    final wallIds = level.movingWalls.map((m) => m.id).toSet();
    final targetableIds = <String>{
      ...level.pits.map((p) => p.id),
      ...level.arrows.map((a) => a.id),
      ...level.tripwires.map((t) => t.id),
      ...level.spikes.map((s) => s.id),
      ...level.movingWalls.map((m) => m.id),
    };

    for (final d in level.doors) {
      for (final pid in d.linkedPlateIds) {
        if (!plateIds.contains(pid)) {
          warnings.add('Door "${d.id}" references missing plate "$pid".');
        }
      }
    }
    for (final p in level.plates) {
      for (final tid in p.linkedTargetIds) {
        if (!targetableIds.contains(tid)) {
          warnings.add('Plate "${p.id}" target "$tid" does not match any pit/arrow/tripwire/spike/mwall.');
        }
      }
    }
    for (final tw in level.tripwires) {
      if (tw.action == TripwireAction.openDoor &&
          !doorIds.contains(tw.targetDoorId)) {
        warnings.add('Tripwire "${tw.id}" targets missing door "${tw.targetDoorId}".');
      }
    }
    for (final s in level.spikes) {
      if (s.isAttached && !wallIds.contains(s.parentWallId)) {
        warnings.add('Spike "${s.id}" references missing moving wall "${s.parentWallId}".');
      }
    }

    return LevelValidationResult(
      errors: List.unmodifiable(errors),
      warnings: List.unmodifiable(warnings),
    );
  }

  /// Exports [level] into a JSON map matching `level_1_tutorial.json`..`level_3_cellar.json`.
  static Map<String, dynamic> toJsonMap(LevelDefinition level) {
    final w = level.width;
    final h = level.height;

    final gridChars = List.generate(h, (y) {
      return List.generate(w, (x) {
        switch (level.mazeMap.tileAt(x, y)) {
          case TileType.wall:
            return '#';
          case TileType.pit:
            return 'O';
          case TileType.floor:
          case TileType.spawn:
          case TileType.exit:
          case TileType.plate:
          case TileType.door:
          case TileType.hazard:
            return '.';
        }
      });
    });

    final spawnIsGrid = _isUnitGridCell(level.spawnRect, w, h);
    if (spawnIsGrid) {
      final sx = level.spawnRect.x.round();
      final sy = level.spawnRect.y.round();
      if (gridChars[sy][sx] == '.') {
        gridChars[sy][sx] = 'S';
      }
    }

    final exitIsGrid = _isUnitGridCell(level.exitRect, w, h);
    if (exitIsGrid) {
      final ex = level.exitRect.x.round();
      final ey = level.exitRect.y.round();
      if (gridChars[ey][ex] == '.') {
        gridChars[ey][ex] = 'E';
      }
    }

    final grid = [for (final row in gridChars) row.join()];
    final objects = <Map<String, dynamic>>[];

    if (!spawnIsGrid) {
      objects.add({
        'type': 'spawn',
        'id': 'spawn_custom',
        'x': _jsonNum(level.spawnRect.x),
        'y': _jsonNum(level.spawnRect.y),
        'w': _jsonNum(level.spawnRect.w),
        'h': _jsonNum(level.spawnRect.h),
      });
    }
    if (!exitIsGrid) {
      objects.add({
        'type': 'exit',
        'id': 'exit_custom',
        'x': _jsonNum(level.exitRect.x),
        'y': _jsonNum(level.exitRect.y),
        'w': _jsonNum(level.exitRect.w),
        'h': _jsonNum(level.exitRect.h),
      });
    }

    for (final p in level.plates) {
      final props = <String, dynamic>{
        'minWeight': _jsonNum(p.minWeight),
        'requiredDwell': _jsonNum(p.requiredDwellSeconds),
        if (p.activationDelaySeconds > 0)
          'activationDelay': _jsonNum(p.activationDelaySeconds),
        if (p.linkedTargetIds.isNotEmpty) 'targets': p.linkedTargetIds,
        if (p.linkedTargetIds.isNotEmpty) 'durationMode': p.durationMode.name,
        if (p.linkedTargetIds.isNotEmpty &&
            p.targetAction != PlateTargetAction.disable)
          'targetAction': p.targetAction.name,
        if (p.linkedTargetIds.isNotEmpty &&
            p.targetAction == PlateTargetAction.rotateArrow)
          'arrowRotationDelta': _jsonNum(p.arrowRotationDelta),
        if (p.effectDurationSeconds > 0)
          'effectDuration': _jsonNum(p.effectDurationSeconds),
        if (!p.refreshWhileOccupied) 'refreshOnStay': false,
        if (p.endOnRelease) 'endOnRelease': true,
        if (p.label != null && p.label!.isNotEmpty) 'label': p.label,
        if (p.runAvailability != RunAvailability.both)
          'runMode': p.runAvailability.name,
      };
      objects.add({
        'type': 'plate',
        'id': p.id,
        'x': _jsonNum(p.rect.x),
        'y': _jsonNum(p.rect.y),
        'w': _jsonNum(p.rect.w),
        'h': _jsonNum(p.rect.h),
        'props': props,
      });
    }

    for (final wall in level.walls) {
      if (_isGridWallBacked(wall, level.mazeMap)) continue;
      objects.add({
        'type': wall.isBarrier ? 'barrier' : 'wall',
        'id': wall.id,
        'x': _jsonNum(wall.rect.x),
        'y': _jsonNum(wall.rect.y),
        'w': _jsonNum(wall.rect.w),
        'h': _jsonNum(wall.rect.h),
        'props': {
          'phase': wall.phaseCompatible,
          'bouncy': wall.bouncy,
          if (wall.runAvailability != RunAvailability.both)
            'runMode': wall.runAvailability.name,
        },
      });
    }

    for (final d in level.doors) {
      objects.add({
        'type': 'door',
        'id': d.id,
        'x': _jsonNum(d.rect.x),
        'y': _jsonNum(d.rect.y),
        'w': _jsonNum(d.rect.w),
        'h': _jsonNum(d.rect.h),
        'props': {
          'plates': d.linkedPlateIds,
          'logic': d.logicMode.name,
          'phase': d.phaseCompatible,
          'openInRun1': d.openInRun1,
          if (d.runAvailability != RunAvailability.both)
            'runMode': d.runAvailability.name,
        },
      });
    }

    for (final pit in level.pits) {
      if (_isGridPitBacked(pit, level.mazeMap)) continue;
      objects.add({
        'type': 'pit',
        'id': pit.id,
        'x': _jsonNum(pit.rect.x),
        'y': _jsonNum(pit.rect.y),
        'w': _jsonNum(pit.rect.w),
        'h': _jsonNum(pit.rect.h),
        if (pit.runAvailability != RunAvailability.both)
          'props': {'runMode': pit.runAvailability.name},
      });
    }

    for (final mw in level.movingWalls) {
      final firstWp = mw.effectiveWaypoints.first;
      objects.add({
        'type': 'mwall',
        'id': mw.id,
        'x': _jsonNum(mw.rect.x),
        'y': _jsonNum(mw.rect.y),
        'w': _jsonNum(mw.rect.w),
        'h': _jsonNum(mw.rect.h),
        'props': {
          'toX': _jsonNum(mw.waypoints.isNotEmpty ? firstWp.x : mw.toX),
          'toY': _jsonNum(mw.waypoints.isNotEmpty ? firstWp.y : mw.toY),
          'speed': _jsonNum(mw.speed),
          if (mw.duration > 0) 'duration': _jsonNum(mw.duration),
          'pause': _jsonNum(mw.pause),
          'strength': _jsonNum(mw.strength),
          if (mw.waypoints.isNotEmpty)
            'waypoints': [
              for (final wp in mw.waypoints)
                {
                  'x': _jsonNum(wp.x),
                  'y': _jsonNum(wp.y),
                  'speed': _jsonNum(wp.speed),
                  'pause': _jsonNum(wp.pause),
                  'strength': _jsonNum(wp.strength),
                },
            ],
          if (mw.loopMode != MovingWallLoopMode.pingPong)
            'loopMode': mw.loopMode.name,
          'attachable': mw.attachable,
          'phase': mw.phaseCompatible,
          'bouncy': mw.bouncy,
          if (mw.runAvailability != RunAvailability.both)
            'runMode': mw.runAvailability.name,
        },
      });
    }

    for (final s in level.spikes) {
      final spikeProps = <String, dynamic>{
        if (s.isAttached) ...{
          'parentWallId': s.parentWallId,
          'offsetX': _jsonNum(s.offsetX),
          'offsetY': _jsonNum(s.offsetY),
        },
        if (s.runAvailability != RunAvailability.both)
          'runMode': s.runAvailability.name,
      };
      objects.add({
        'type': 'spike',
        'id': s.id,
        'x': _jsonNum(s.rect.x),
        'y': _jsonNum(s.rect.y),
        'w': _jsonNum(s.rect.w),
        'h': _jsonNum(s.rect.h),
        if (spikeProps.isNotEmpty) 'props': spikeProps,
      });
    }

    for (final tw in level.tripwires) {
      objects.add({
        'type': 'tripwire',
        'id': tw.id,
        'x': _jsonNum(tw.rect.x),
        'y': _jsonNum(tw.rect.y),
        'w': _jsonNum(tw.rect.w),
        'h': _jsonNum(tw.rect.h),
        'props': {
          'action': tw.action == TripwireAction.openDoor ? 'door' : 'reset',
          if (tw.action == TripwireAction.openDoor) 'target': tw.targetDoorId,
          if (tw.action == TripwireAction.openDoor && tw.openDuration > 0)
            'duration': _jsonNum(tw.openDuration),
          'lowSensor': tw.lowSensor,
          if (tw.runAvailability != RunAvailability.both)
            'runMode': tw.runAvailability.name,
        },
      });
    }

    for (final a in level.arrows) {
      final dirStr = _angleToCardinalDir(a.angleDegrees);
      objects.add({
        'type': 'arrow',
        'id': a.id,
        'x': _jsonNum(a.rect.x),
        'y': _jsonNum(a.rect.y),
        'w': _jsonNum(a.rect.w),
        'h': _jsonNum(a.rect.h),
        'props': {
          if (dirStr != null) 'dir': dirStr else 'angle': _jsonNum(a.angleDegrees),
          'force': _jsonNum(a.force),
          if (a.runAvailability != RunAvailability.both)
            'runMode': a.runAvailability.name,
        },
      });
    }

    for (final cp in level.checkpoints) {
      objects.add({
        'type': 'checkpoint',
        'id': cp.id,
        'x': _jsonNum(cp.rect.x),
        'y': _jsonNum(cp.rect.y),
        'w': _jsonNum(cp.rect.w),
        'h': _jsonNum(cp.rect.h),
        if (cp.runAvailability != RunAvailability.both)
          'props': {'runMode': cp.runAvailability.name},
      });
    }

    for (final dt in level.diceTiles) {
      objects.add({
        'type': 'dice',
        'id': dt.id,
        'x': _jsonNum(dt.rect.x),
        'y': _jsonNum(dt.rect.y),
        'w': _jsonNum(dt.rect.w),
        'h': _jsonNum(dt.rect.h),
        'props': {
          'effect': dt.effect.name,
          'face': dt.effect.pipCount,
          if (!dt.triggerOnce) 'once': false,
          if (dt.runAvailability != RunAvailability.both)
            'runMode': dt.runAvailability.name,
        },
      });
    }

    final hasAllFaces = DiceEffect.allFaces
        .every((f) => level.allowedDiceFaces.contains(f));

    return {
      'id': level.id.trim(),
      'order': level.order,
      'name': level.name.trim(),
      'subtitle': level.subtitle.trim(),
      'startingBallType': level.startingBallType.name,
      'dicePlacementPoolSize': level.dicePlacementPoolSize,
      if (!hasAllFaces)
        'allowedDiceFaces': [for (final f in level.allowedDiceFaces) f.name],
      if (level.allowMultipleDiceOnTile) 'allowMultipleDiceOnTile': true,
      'grid': grid,
      'objects': objects,
      if (level.tutorialHints.isNotEmpty) 'tutorialHints': level.tutorialHints,
    };
  }

  static bool _isGridWallBacked(WallDef wall, MazeMap map) {
    if (!wall.id.startsWith('grid_wall_') ||
        wall.isBarrier ||
        wall.phaseCompatible ||
        wall.bouncy ||
        wall.runAvailability != RunAvailability.both) {
      return false;
    }
    final gx = wall.rect.x.round();
    final gy = wall.rect.y.round();
    return wall.id == 'grid_wall_${gx}_$gy' &&
        _isUnitGridCell(wall.rect, map.width, map.height) &&
        map.tileAt(gx, gy) == TileType.wall;
  }

  static bool _isGridPitBacked(PitDef pit, MazeMap map) {
    if (!pit.id.startsWith('grid_pit_') ||
        pit.runAvailability != RunAvailability.both) {
      return false;
    }
    final gx = pit.rect.x.round();
    final gy = pit.rect.y.round();
    return pit.id == 'grid_pit_${gx}_$gy' &&
        _isUnitGridCell(pit.rect, map.width, map.height) &&
        map.tileAt(gx, gy) == TileType.pit;
  }

  /// Formats [level] as indented JSON identical in structure to `assets/levels/*.json`.
  static String toPrettyJson(LevelDefinition level) {
    return const JsonEncoder.withIndent('  ').convert(toJsonMap(level));
  }

  /// Ensures a unique object ID prefix + sequence number.
  static String nextObjectId(LevelDefinition level, String prefix) {
    final existing = <String>{
      ...level.walls.map((e) => e.id),
      ...level.pits.map((e) => e.id),
      ...level.plates.map((e) => e.id),
      ...level.doors.map((e) => e.id),
      ...level.movingWalls.map((e) => e.id),
      ...level.spikes.map((e) => e.id),
      ...level.tripwires.map((e) => e.id),
      ...level.arrows.map((e) => e.id),
      ...level.checkpoints.map((e) => e.id),
      ...level.diceTiles.map((e) => e.id),
    };
    var idx = 1;
    while (existing.contains('$prefix$idx')) {
      idx++;
    }
    return '$prefix$idx';
  }

  /// Snaps [value] to [step] and clamps inside `[minVal, maxVal]`.
  static double snapValue(double value, double step, double minVal, double maxVal) {
    if (step <= 0) return value.clamp(minVal, maxVal);
    final snapped = (value / step).round() * step;
    return _round3(math.max(minVal, math.min(maxVal, snapped)));
  }
}

extension LevelDefinitionCopy on LevelDefinition {
  LevelDefinition copyWith({
    String? id,
    int? order,
    String? name,
    String? subtitle,
    MazeMap? mazeMap,
    MazeRect? spawnRect,
    MazeRect? exitRect,
    List<WallDef>? walls,
    List<PitDef>? pits,
    List<PressurePlateDef>? plates,
    List<DoorDef>? doors,
    List<MovingWallDef>? movingWalls,
    List<SpikeDef>? spikes,
    List<TripwireDef>? tripwires,
    List<ArrowTileDef>? arrows,
    List<CheckpointDef>? checkpoints,
    List<DiceTileDef>? diceTiles,
    DiceEffect? startingBallType,
    int? dicePlacementPoolSize,
    List<DiceEffect>? allowedDiceFaces,
    bool? allowMultipleDiceOnTile,
    List<String>? tutorialHints,
  }) {
    return LevelDefinition(
      id: id ?? this.id,
      order: order ?? this.order,
      name: name ?? this.name,
      subtitle: subtitle ?? this.subtitle,
      mazeMap: mazeMap ?? this.mazeMap,
      spawnRect: spawnRect ?? this.spawnRect,
      exitRect: exitRect ?? this.exitRect,
      walls: walls ?? this.walls,
      pits: pits ?? this.pits,
      plates: plates ?? this.plates,
      doors: doors ?? this.doors,
      movingWalls: movingWalls ?? this.movingWalls,
      spikes: spikes ?? this.spikes,
      tripwires: tripwires ?? this.tripwires,
      arrows: arrows ?? this.arrows,
      checkpoints: checkpoints ?? this.checkpoints,
      diceTiles: diceTiles ?? this.diceTiles,
      startingBallType: startingBallType ?? this.startingBallType,
      dicePlacementPoolSize: dicePlacementPoolSize ?? this.dicePlacementPoolSize,
      allowedDiceFaces: allowedDiceFaces ?? this.allowedDiceFaces,
      allowMultipleDiceOnTile:
          allowMultipleDiceOnTile ?? this.allowMultipleDiceOnTile,
      tutorialHints: tutorialHints ?? this.tutorialHints,
    );
  }
}
