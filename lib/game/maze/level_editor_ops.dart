import 'dart:math' as math;

import 'level_definition.dart';
import 'level_serializer.dart';
import 'tile.dart';

enum EditableObjectKind {
  wallBox,
  barrier,
  pit,
  plate,
  door,
  movingWall,
  spike,
  tripwire,
  arrow,
  checkpoint,
  diceTile,
}

class SelectedObjectRef {
  const SelectedObjectRef({required this.kind, required this.id});

  final EditableObjectKind kind;
  final String id;

  @override
  bool operator ==(Object other) =>
      other is SelectedObjectRef && other.kind == kind && other.id == id;

  @override
  int get hashCode => Object.hash(kind, id);
}

/// Pure, testable geometry & mutation helpers for the interactive Level Maker.
class LevelEditorOps {
  LevelEditorOps._();

  static double snapFloor(double v, double step) {
    if (step <= 0) return v;
    return ((v / step + 1e-9).floor() * step * 1000.0).round() / 1000.0;
  }

  static double snapRound(double v, double step) {
    if (step <= 0) return v;
    return ((v / step).round() * step * 1000.0).round() / 1000.0;
  }

  /// Picks the smallest-area editable object within [tol] of ([gx], [gy]).
  static SelectedObjectRef? pickObject(
    LevelDefinition level,
    double gx,
    double gy, {
    double tol = 0.08,
  }) {
    SelectedObjectRef? best;
    var bestArea = double.infinity;
    final mwById = {for (final m in level.movingWalls) m.id: m};

    void check(EditableObjectKind kind, String id, MazeRect r) {
      if (gx >= r.x - tol &&
          gx <= r.right + tol &&
          gy >= r.y - tol &&
          gy <= r.bottom + tol) {
        final area = r.w * r.h;
        if (area <= bestArea) {
          bestArea = area;
          best = SelectedObjectRef(kind: kind, id: id);
        }
      }
    }

    for (final s in level.spikes) {
      final r = s.isAttached
          ? s.resolveWorldRect(mwById[s.parentWallId]?.rect)
          : s.rect;
      check(EditableObjectKind.spike, s.id, r);
    }
    for (final tw in level.tripwires) {
      check(EditableObjectKind.tripwire, tw.id, tw.rect);
    }
    for (final mw in level.movingWalls) {
      check(EditableObjectKind.movingWall, mw.id, mw.rect);
    }
    for (final d in level.doors) {
      check(EditableObjectKind.door, d.id, d.rect);
    }
    for (final p in level.plates) {
      check(EditableObjectKind.plate, p.id, p.rect);
    }
    for (final a in level.arrows) {
      check(EditableObjectKind.arrow, a.id, a.rect);
    }
    for (final cp in level.checkpoints) {
      check(EditableObjectKind.checkpoint, cp.id, cp.rect);
    }
    for (final dt in level.diceTiles) {
      check(EditableObjectKind.diceTile, dt.id, dt.rect);
    }
    for (final pit in level.pits) {
      if (pit.id.startsWith('grid_pit_')) continue;
      check(EditableObjectKind.pit, pit.id, pit.rect);
    }
    for (final w in level.walls) {
      if (w.id.startsWith('grid_wall_') &&
          !w.isBarrier &&
          !w.bouncy &&
          !w.phaseCompatible) {
        continue;
      }
      check(
        w.isBarrier ? EditableObjectKind.barrier : EditableObjectKind.wallBox,
        w.id,
        w.rect,
      );
    }

    return best;
  }

  /// Picks a destination waypoint index (`0..effectiveWaypoints.length-1`) for [mw]
  /// near ([gx], [gy]). Searches from the last-added waypoint backward so when multiple
  /// waypoints overlap, the most recently added one is controlled.
  static int? pickMovingWallWaypoint(
    MovingWallDef mw,
    double gx,
    double gy, {
    double tol = 0.08,
  }) {
    final wps = mw.effectiveWaypoints;
    for (var i = wps.length - 1; i >= 0; i--) {
      final wp = wps[i];
      final r = MazeRect(wp.x, wp.y, mw.rect.w, mw.rect.h);
      if (gx >= r.x - tol &&
          gx <= r.right + tol &&
          gy >= r.y - tol &&
          gy <= r.bottom + tol) {
        return i;
      }
    }
    return null;
  }

  /// Moves destination waypoint [waypointIndex] of moving wall [wallId] to ([nx], [ny]),
  /// clamping within the board bounds and keeping legacy `toX`/`toY` synced with waypoint 0.
  static LevelDefinition moveMovingWallWaypoint(
    LevelDefinition level,
    String wallId,
    int waypointIndex,
    double nx,
    double ny,
  ) {
    return level.copyWith(
      movingWalls: [
        for (final m in level.movingWalls)
          if (m.id == wallId)
            () {
              final wps = [...m.effectiveWaypoints];
              if (waypointIndex < 0 || waypointIndex >= wps.length) return m;
              final clampedX = nx.clamp(
                0.0,
                math.max(0.0, level.width - m.rect.w),
              );
              final clampedY = ny.clamp(
                0.0,
                math.max(0.0, level.height - m.rect.h),
              );
              final cur = wps[waypointIndex];
              wps[waypointIndex] = MovingWallWaypoint(
                x: (clampedX * 1000.0).round() / 1000.0,
                y: (clampedY * 1000.0).round() / 1000.0,
                speed: cur.speed,
                pause: cur.pause,
                strength: cur.strength,
              );
              return MovingWallDef(
                id: m.id,
                rect: m.rect,
                toX: wps.first.x,
                toY: wps.first.y,
                speed: m.speed,
                duration: m.duration,
                pause: m.pause,
                strength: m.strength,
                waypoints: List.unmodifiable(wps),
                loopMode: m.loopMode,
                attachable: m.attachable,
                phaseCompatible: m.phaseCompatible,
                bouncy: m.bouncy,
                runAvailability: m.runAvailability,
              );
            }()
          else
            m,
      ],
    );
  }

  static MazeRect? getObjectRect(LevelDefinition level, SelectedObjectRef ref) {
    return switch (ref.kind) {
      EditableObjectKind.wallBox || EditableObjectKind.barrier =>
        level.walls.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.pit =>
        level.pits.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.plate =>
        level.plates.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.door =>
        level.doors.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.movingWall =>
        level.movingWalls.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.spike =>
        level.spikes.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.tripwire =>
        level.tripwires.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.arrow =>
        level.arrows.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.checkpoint =>
        level.checkpoints.where((e) => e.id == ref.id).firstOrNull?.rect,
      EditableObjectKind.diceTile =>
        level.diceTiles.where((e) => e.id == ref.id).firstOrNull?.rect,
    };
  }

  /// Paints a rectangle of integer grid cells with [tile].
  static LevelDefinition paintGridRect(
    LevelDefinition level,
    MazeRect rect,
    TileType tile,
  ) {
    final minX = rect.x.floor().clamp(0, level.width - 1);
    final minY = rect.y.floor().clamp(0, level.height - 1);
    final maxX = (rect.right - 1e-4).floor().clamp(0, level.width - 1);
    final maxY = (rect.bottom - 1e-4).floor().clamp(0, level.height - 1);
    var out = level;
    for (var y = minY; y <= maxY; y++) {
      for (var x = minX; x <= maxX; x++) {
        out = LevelSerializer.setGridTile(out, x, y, tile);
      }
    }
    return out;
  }

  /// Erases the topmost object at ([gx], [gy]), or clears a grid wall/pit cell.
  static ({LevelDefinition level, String? erasedId}) eraseAt(
    LevelDefinition level,
    double gx,
    double gy,
  ) {
    final hit = pickObject(level, gx, gy);
    if (hit != null) {
      return (level: deleteObject(level, hit), erasedId: hit.id);
    }
    final ix = gx.floor();
    final iy = gy.floor();
    if (ix >= 0 && ix < level.width && iy >= 0 && iy < level.height) {
      final t = level.mazeMap.tileAt(ix, iy);
      if (t == TileType.wall || t == TileType.pit) {
        return (
          level: LevelSerializer.setGridTile(level, ix, iy, TileType.floor),
          erasedId: null,
        );
      }
    }
    return (level: level, erasedId: null);
  }

  static LevelDefinition moveObject(
    LevelDefinition level,
    SelectedObjectRef ref,
    double nx,
    double ny,
  ) {
    final old = getObjectRect(level, ref);
    if (old == null) return level;
    final clampedX = LevelSerializer.snapValue(nx, 0.001, 0, level.width - old.w);
    final clampedY =
        LevelSerializer.snapValue(ny, 0.001, 0, level.height - old.h);
    final dx = clampedX - old.x;
    final dy = clampedY - old.y;
    final moved = MazeRect(clampedX, clampedY, old.w, old.h);

    return _replaceRect(level, ref, moved, dx: dx, dy: dy);
  }

  static LevelDefinition resizeObject(
    LevelDefinition level,
    SelectedObjectRef ref,
    double nw,
    double nh,
  ) {
    final old = getObjectRect(level, ref);
    if (old == null) return level;
    final w = math.max(0.1, math.min(nw, level.width - old.x));
    final h = math.max(0.1, math.min(nh, level.height - old.y));
    return _replaceRect(
      level,
      ref,
      MazeRect(old.x, old.y, LevelSerializer.snapValue(w, 0.001, 0.1, 200),
          LevelSerializer.snapValue(h, 0.001, 0.1, 200)),
    );
  }

  static LevelDefinition _replaceRect(
    LevelDefinition level,
    SelectedObjectRef ref,
    MazeRect nextRect, {
    double dx = 0.0,
    double dy = 0.0,
  }) {
    return switch (ref.kind) {
      EditableObjectKind.wallBox || EditableObjectKind.barrier => level.copyWith(
          walls: [
            for (final w in level.walls)
              if (w.id == ref.id)
                WallDef(
                  id: w.id,
                  rect: nextRect,
                  phaseCompatible: w.phaseCompatible,
                  bouncy: w.bouncy,
                  isBarrier: w.isBarrier,
                  runAvailability: w.runAvailability,
                )
              else
                w,
          ],
        ),
      EditableObjectKind.pit => level.copyWith(
          pits: [
            for (final p in level.pits)
              if (p.id == ref.id)
                PitDef(
                  id: p.id,
                  rect: nextRect,
                  runAvailability: p.runAvailability,
                )
              else
                p,
          ],
        ),
      EditableObjectKind.plate => level.copyWith(
          plates: [
            for (final p in level.plates)
              if (p.id == ref.id)
                PressurePlateDef(
                  id: p.id,
                  rect: nextRect,
                  minWeight: p.minWeight,
                  requiredDwellSeconds: p.requiredDwellSeconds,
                  activationDelaySeconds: p.activationDelaySeconds,
                  linkedTargetIds: p.linkedTargetIds,
                  durationMode: p.durationMode,
                  targetAction: p.targetAction,
                  arrowRotationDelta: p.arrowRotationDelta,
                  effectDurationSeconds: p.effectDurationSeconds,
                  refreshWhileOccupied: p.refreshWhileOccupied,
                  endOnRelease: p.endOnRelease,
                  label: p.label,
                  runAvailability: p.runAvailability,
                )
              else
                p,
          ],
        ),
      EditableObjectKind.door => level.copyWith(
          doors: [
            for (final d in level.doors)
              if (d.id == ref.id)
                DoorDef(
                  id: d.id,
                  rect: nextRect,
                  linkedPlateIds: d.linkedPlateIds,
                  logicMode: d.logicMode,
                  phaseCompatible: d.phaseCompatible,
                  openInRun1: d.openInRun1,
                  runAvailability: d.runAvailability,
                )
              else
                d,
          ],
        ),
      EditableObjectKind.movingWall => level.copyWith(
          movingWalls: [
            for (final m in level.movingWalls)
              if (m.id == ref.id)
                MovingWallDef(
                  id: m.id,
                  rect: nextRect,
                  toX: LevelSerializer.snapValue(
                    m.toX + dx,
                    0.001,
                    0,
                    level.width - nextRect.w,
                  ),
                  toY: LevelSerializer.snapValue(
                    m.toY + dy,
                    0.001,
                    0,
                    level.height - nextRect.h,
                  ),
                  speed: m.speed,
                  duration: m.duration,
                  pause: m.pause,
                  strength: m.strength,
                  waypoints: [
                    for (final wp in m.waypoints)
                      MovingWallWaypoint(
                        x: LevelSerializer.snapValue(
                          wp.x + dx,
                          0.001,
                          0,
                          level.width - nextRect.w,
                        ),
                        y: LevelSerializer.snapValue(
                          wp.y + dy,
                          0.001,
                          0,
                          level.height - nextRect.h,
                        ),
                        speed: wp.speed,
                        pause: wp.pause,
                        strength: wp.strength,
                      ),
                  ],
                  loopMode: m.loopMode,
                  attachable: m.attachable,
                  phaseCompatible: m.phaseCompatible,
                  bouncy: m.bouncy,
                  runAvailability: m.runAvailability,
                )
              else
                m,
          ],
        ),
      EditableObjectKind.spike => level.copyWith(
          spikes: [
            for (final s in level.spikes)
              if (s.id == ref.id)
                SpikeDef(
                  id: s.id,
                  rect: nextRect,
                  parentWallId: s.parentWallId,
                  offsetX: s.isAttached ? s.offsetX + dx : s.offsetX,
                  offsetY: s.isAttached ? s.offsetY + dy : s.offsetY,
                  runAvailability: s.runAvailability,
                )
              else
                s,
          ],
        ),
      EditableObjectKind.tripwire => level.copyWith(
          tripwires: [
            for (final t in level.tripwires)
              if (t.id == ref.id)
                TripwireDef(
                  id: t.id,
                  rect: nextRect,
                  action: t.action,
                  targetDoorId: t.targetDoorId,
                  openDuration: t.openDuration,
                  lowSensor: t.lowSensor,
                  runAvailability: t.runAvailability,
                )
              else
                t,
          ],
        ),
      EditableObjectKind.arrow => level.copyWith(
          arrows: [
            for (final a in level.arrows)
              if (a.id == ref.id)
                ArrowTileDef(
                  id: a.id,
                  rect: nextRect,
                  angleDegrees: a.angleDegrees,
                  force: a.force,
                  runAvailability: a.runAvailability,
                )
              else
                a,
          ],
        ),
      EditableObjectKind.checkpoint => level.copyWith(
          checkpoints: [
            for (final c in level.checkpoints)
              if (c.id == ref.id)
                CheckpointDef(
                  id: c.id,
                  rect: nextRect,
                  runAvailability: c.runAvailability,
                )
              else
                c,
          ],
        ),
      EditableObjectKind.diceTile => level.copyWith(
          diceTiles: [
            for (final d in level.diceTiles)
              if (d.id == ref.id)
                DiceTileDef(
                  id: d.id,
                  rect: nextRect,
                  effect: d.effect,
                  triggerOnce: d.triggerOnce,
                  runAvailability: d.runAvailability,
                )
              else
                d,
          ],
        ),
    };
  }

  static LevelDefinition deleteObject(
    LevelDefinition level,
    SelectedObjectRef ref,
  ) {
    return switch (ref.kind) {
      EditableObjectKind.wallBox || EditableObjectKind.barrier => level.copyWith(
          walls: level.walls.where((w) => w.id != ref.id).toList(),
        ),
      EditableObjectKind.pit => level.copyWith(
          pits: level.pits.where((p) => p.id != ref.id).toList(),
        ),
      EditableObjectKind.plate => level.copyWith(
          plates: level.plates.where((p) => p.id != ref.id).toList(),
        ),
      EditableObjectKind.door => level.copyWith(
          doors: level.doors.where((d) => d.id != ref.id).toList(),
        ),
      EditableObjectKind.movingWall => level.copyWith(
          movingWalls: level.movingWalls.where((m) => m.id != ref.id).toList(),
        ),
      EditableObjectKind.spike => level.copyWith(
          spikes: level.spikes.where((s) => s.id != ref.id).toList(),
        ),
      EditableObjectKind.tripwire => level.copyWith(
          tripwires: level.tripwires.where((t) => t.id != ref.id).toList(),
        ),
      EditableObjectKind.arrow => level.copyWith(
          arrows: level.arrows.where((a) => a.id != ref.id).toList(),
        ),
      EditableObjectKind.checkpoint => level.copyWith(
          checkpoints: level.checkpoints.where((c) => c.id != ref.id).toList(),
        ),
      EditableObjectKind.diceTile => level.copyWith(
          diceTiles: level.diceTiles.where((d) => d.id != ref.id).toList(),
        ),
    };
  }

  static bool isIdTaken(
    LevelDefinition level,
    String candidateId,
    SelectedObjectRef except,
  ) {
    final ids = <String>[
      for (final w in level.walls)
        if (!(except.kind == EditableObjectKind.wallBox ||
                except.kind == EditableObjectKind.barrier) ||
            w.id != except.id)
          w.id,
      for (final p in level.pits)
        if (except.kind != EditableObjectKind.pit || p.id != except.id) p.id,
      for (final p in level.plates)
        if (except.kind != EditableObjectKind.plate || p.id != except.id) p.id,
      for (final d in level.doors)
        if (except.kind != EditableObjectKind.door || d.id != except.id) d.id,
      for (final m in level.movingWalls)
        if (except.kind != EditableObjectKind.movingWall || m.id != except.id)
          m.id,
      for (final s in level.spikes)
        if (except.kind != EditableObjectKind.spike || s.id != except.id) s.id,
      for (final t in level.tripwires)
        if (except.kind != EditableObjectKind.tripwire || t.id != except.id)
          t.id,
      for (final a in level.arrows)
        if (except.kind != EditableObjectKind.arrow || a.id != except.id) a.id,
      for (final c in level.checkpoints)
        if (except.kind != EditableObjectKind.checkpoint || c.id != except.id)
          c.id,
      for (final d in level.diceTiles)
        if (except.kind != EditableObjectKind.diceTile || d.id != except.id)
          d.id,
    ];
    return ids.contains(candidateId);
  }
}
