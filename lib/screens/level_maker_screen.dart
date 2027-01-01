import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../data/level_catalog.dart';
import '../game/maze/level_definition.dart';
import '../game/maze/level_editor_ops.dart';
import '../game/maze/level_loader.dart';
import '../game/maze/level_serializer.dart';
import '../game/maze/tile.dart';
import '../game/mechanics/dice_effect.dart';
import '../game/sprite_atlas.dart';
import '../providers/app_state_provider.dart';
import '../repositories/custom_level_repository.dart';
import '../repositories/custom_level_repository_impl.dart';
import '../screens/calibration_screen.dart';
import '../utils/level_file_exporter.dart';
import '../widgets/level_editor_canvas.dart';
import '../widgets/level_inspector_panel.dart';

enum _DragKind {
  none,
  pan,
  pinch,
  pinchCooldown,
  move,
  moveWaypoint,
  resize,
  place,
  erase,
}

/// Interactive Level Maker matching `index.html`'s drag/resize/zoom/inspector UX
/// while authoring and exporting the updated `GameConcept` `level_*.json` format.
class LevelMakerScreen extends StatefulWidget {
  const LevelMakerScreen({
    super.key,
    this.customLevelRepository,
  });

  final CustomLevelRepository? customLevelRepository;

  @override
  State<LevelMakerScreen> createState() => _LevelMakerScreenState();
}

class _LevelMakerScreenState extends State<LevelMakerScreen> {
  late final CustomLevelRepository _draftRepo;
  late LevelDefinition _level;
  final List<LevelDefinition> _undoHistory = [];

  final EditorViewport _viewport = EditorViewport();
  bool _viewportInitialized = false;
  Size _lastCanvasSize = Size.zero;

  final FocusNode _focusNode = FocusNode();
  final TextEditingController _jsonLiveCtrl = TextEditingController();

  SpriteAtlas? _sprites;
  int _loadedSpriteRevision = -1;
  EditorTool _activeTool = EditorTool.wall;
  SelectedObjectRef? _selected;
  int? _selectedWaypointIndex;
  double _snapStep = 1.0;
  bool _pickEndMode = false;
  bool _spaceDown = false;
  bool _panMode = false;
  bool _permanentHighlights = false;
  String _statusText =
      'Pick a tool, click or drag to size on grid. Select to move/resize.';

  // Active gesture state
  _DragKind _dragKind = _DragKind.none;
  final Map<int, Offset> _touchPointers = {};
  Offset? _pinchLastMid;
  double? _pinchLastDist;
  LevelDefinition? _preGestureLevel;
  SelectedObjectRef? _preGestureSelected;
  int? _preGestureWaypointIndex;
  Offset? _panStartLocal;
  EditorViewport? _panStartViewport;
  double _moveOffX = 0.0;
  double _moveOffY = 0.0;
  bool _dragUndoPushed = false;
  Offset? _placeStartGrid;
  Offset? _placeCurGrid;
  Offset? _hoverGrid;

  @override
  void initState() {
    super.initState();
    _draftRepo = widget.customLevelRepository ?? CustomLevelRepositoryImpl();
    _level = LevelSerializer.blankTemplate();
    _refreshLiveJson();
    _reloadSpritesIfNeeded();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reloadSpritesIfNeeded();
  }

  void _reloadSpritesIfNeeded() {
    AppStateProvider? provider;
    try {
      provider = context.read<AppStateProvider>();
    } catch (_) {
      return;
    }
    if (_loadedSpriteRevision == provider.customSpriteRevision &&
        _sprites != null) {
      return;
    }
    _loadedSpriteRevision = provider.customSpriteRevision;
    SpriteAtlas.loadAll(
      customPaths: provider.customSprites.effectiveOverrides,
    ).then((atlas) {
      if (!mounted) {
        atlas.dispose();
        return;
      }
      setState(() {
        _sprites?.dispose();
        _sprites = atlas;
      });
    });
  }

  @override
  void dispose() {
    _sprites?.dispose();
    _focusNode.dispose();
    _jsonLiveCtrl.dispose();
    super.dispose();
  }

  void _refreshLiveJson() {
    _jsonLiveCtrl.text = LevelSerializer.toPrettyJson(_level);
  }

  void _pushUndo() {
    _undoHistory.add(_level);
    if (_undoHistory.length > 40) {
      _undoHistory.removeAt(0);
    }
  }

  void _applyLevelChange(
    LevelDefinition next, {
    bool recordUndo = true,
    String? status,
  }) {
    setState(() {
      if (recordUndo) _pushUndo();
      _level = next;
      if (status != null) _statusText = status;
      _refreshLiveJson();
    });
  }

  void _undoEdit() {
    if (_undoHistory.isEmpty) return;
    setState(() {
      _level = _undoHistory.removeLast();
      _selected = null;
      _selectedWaypointIndex = null;
      _pickEndMode = false;
      _statusText = 'Undo (${_undoHistory.length} left)';
      _refreshLiveJson();
    });
  }

  void _fitView() {
    if (_lastCanvasSize.width <= 0 || _lastCanvasSize.height <= 0) return;
    setState(() {
      _viewport.fitToSize(_lastCanvasSize, _level);
    });
  }

  void _showSnack(String msg, {Color color = AppTheme.cyanAccent}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.panelDark,
          content: Text(
            msg,
            style: TextStyle(fontFamily: 'monospace', fontSize: 12, color: color),
          ),
        ),
      );
  }

  // ---------- Pointer / Drag / Resize / Erase / Zoom / Pan ------------------

  MazeRect? _computePreviewRect() {
    if (_dragKind != _DragKind.place ||
        _placeStartGrid == null ||
        _placeCurGrid == null) {
      return null;
    }
    final c0 = _placeStartGrid!;
    final c1 = _placeCurGrid!;
    final x0 = math.min(c0.dx, c1.dx);
    final y0 = math.min(c0.dy, c1.dy);
    final x1 = math.max(c0.dx, c1.dx);
    final y1 = math.max(c0.dy, c1.dy);
    final same = (c0.dx - c1.dx).abs() < 1e-6 && (c0.dy - c1.dy).abs() < 1e-6;

    if (_activeTool == EditorTool.tripwire) {
      if (same) {
        return MazeRect(c0.dx, c0.dy + 0.375, 1.0, 0.25);
      }
      if (x1 - x0 >= y1 - y0) {
        return MazeRect(x0, c0.dy + 0.375, x1 - x0 + _snapStep, 0.25);
      }
      return MazeRect(c0.dx + 0.375, y0, 0.25, y1 - y0 + _snapStep);
    }

    if (_activeTool == EditorTool.spawn || _activeTool == EditorTool.exit) {
      return MazeRect(c0.dx, c0.dy, 1.0, 1.0);
    }

    if (_activeTool == EditorTool.spike && same) {
      return MazeRect(c0.dx + 0.25, c0.dy + 0.25, 0.5, 0.5);
    }

    if (same) {
      final size = _activeTool == EditorTool.wall ? 1.0 : math.max(1.0, _snapStep);
      return MazeRect(c0.dx, c0.dy, size, size);
    }

    return MazeRect(
      x0,
      y0,
      math.max(_snapStep, x1 - x0 + _snapStep),
      math.max(_snapStep, y1 - y0 + _snapStep),
    );
  }

  void _onPointerDown(PointerDownEvent event) {
    final local = event.localPosition;
    _touchPointers[event.pointer] = local;

    // Transition seamlessly into two-finger pinch-to-zoom + pan, canceling any
    // accidental single-finger edit begun by the first finger touching down.
    if (_touchPointers.length >= 2) {
      if (_dragKind != _DragKind.pinch && _preGestureLevel != null) {
        if (_dragUndoPushed && _undoHistory.isNotEmpty) {
          _undoHistory.removeLast();
        }
        _level = _preGestureLevel!;
        _selected = _preGestureSelected;
        _selectedWaypointIndex = _preGestureWaypointIndex;
        _refreshLiveJson();
      }
      _dragUndoPushed = false;
      _placeStartGrid = null;
      _placeCurGrid = null;
      _preGestureLevel = null;
      _preGestureSelected = null;
      _preGestureWaypointIndex = null;
      final pts = _touchPointers.values.take(2).toList();
      setState(() {
        _dragKind = _DragKind.pinch;
        _pinchLastMid = (pts[0] + pts[1]) / 2.0;
        _pinchLastDist = math.max(12.0, (pts[1] - pts[0]).distance);
      });
      return;
    }

    final w = _viewport.screenToWorld(local);

    if (event.buttons == kMiddleMouseButton ||
        event.buttons == kSecondaryMouseButton ||
        _spaceDown ||
        _panMode) {
      _dragKind = _DragKind.pan;
      _panStartLocal = local;
      _panStartViewport = _viewport.copy();
      return;
    }

    _preGestureLevel = _level;
    _preGestureSelected = _selected;
    _preGestureWaypointIndex = _selectedWaypointIndex;

    if (_pickEndMode &&
        _selected != null &&
        _selected!.kind == EditableObjectKind.movingWall) {
      final endX = LevelEditorOps.snapFloor(w.dx, _snapStep)
          .clamp(0.0, _level.width - 0.5);
      final endY = LevelEditorOps.snapFloor(w.dy, _snapStep)
          .clamp(0.0, _level.height - 0.5);
      var newCount = 1;
      _applyLevelChange(
        _level.copyWith(movingWalls: [
          for (final m in _level.movingWalls)
            if (m.id == _selected!.id)
              () {
                final nextWps = [
                  ...m.effectiveWaypoints,
                  MovingWallWaypoint(
                    x: endX,
                    y: endY,
                    speed: m.speed,
                    pause: m.pause,
                    strength: m.strength,
                  ),
                ];
                newCount = nextWps.length;
                return MovingWallDef(
                  id: m.id,
                  rect: m.rect,
                  toX: nextWps.first.x,
                  toY: nextWps.first.y,
                  speed: m.speed,
                  duration: m.duration,
                  pause: m.pause,
                  strength: m.strength,
                  waypoints: List.unmodifiable(nextWps),
                  loopMode: m.loopMode,
                  attachable: m.attachable,
                  phaseCompatible: m.phaseCompatible,
                  bouncy: m.bouncy,
                );
              }()
            else
              m,
        ]),
        status: 'Added waypoint #$newCount at ($endX, $endY)',
      );
      setState(() {
        _pickEndMode = false;
        _selectedWaypointIndex = newCount - 1;
      });
      return;
    }

    if (_activeTool == EditorTool.select) {
      final sel = _selected;
      if (sel != null && sel.kind == EditableObjectKind.movingWall) {
        final mw =
            _level.movingWalls.where((m) => m.id == sel.id).firstOrNull;
        if (mw != null) {
          final wpIdx =
              LevelEditorOps.pickMovingWallWaypoint(mw, w.dx, w.dy);
          if (wpIdx != null) {
            final wp = mw.effectiveWaypoints[wpIdx];
            setState(() {
              _selectedWaypointIndex = wpIdx;
              _dragKind = _DragKind.moveWaypoint;
              _moveOffX = w.dx - wp.x;
              _moveOffY = w.dy - wp.y;
              _dragUndoPushed = false;
              _statusText =
                  'Selected ${mw.id} Waypoint #${wpIdx + 1} (${wp.x}, ${wp.y})';
            });
            return;
          }
        }
      }
      if (sel != null) {
        final selRect = LevelEditorOps.getObjectRect(_level, sel);
        if (selRect != null) {
          final handleScreen =
              _viewport.worldToScreen(selRect.right, selRect.bottom);
          if ((local - handleScreen).distance <= 14.0) {
            _pushUndo();
            _dragKind = _DragKind.resize;
            _dragUndoPushed = true;
            return;
          }
        }
      }
      final hit = LevelEditorOps.pickObject(_level, w.dx, w.dy);
      setState(() {
        _selected = hit;
        _selectedWaypointIndex = null;
        _statusText = hit != null
            ? 'Selected ${hit.kind.name}: ${hit.id}'
            : 'Select / Move';
      });
      if (hit != null) {
        final rect = LevelEditorOps.getObjectRect(_level, hit)!;
        _dragKind = _DragKind.move;
        _moveOffX = w.dx - rect.x;
        _moveOffY = w.dy - rect.y;
        _dragUndoPushed = false;
      }
      return;
    }

    if (_activeTool == EditorTool.erase) {
      _dragKind = _DragKind.erase;
      _dragUndoPushed = false;
      final res = LevelEditorOps.eraseAt(_level, w.dx, w.dy);
      if (!identical(res.level, _level)) {
        _pushUndo();
        _dragUndoPushed = true;
        _applyLevelChange(
          res.level,
          recordUndo: false,
          status: res.erasedId != null
              ? 'Erased ${res.erasedId}'
              : 'Cleared tile',
        );
        if (_selected?.id == res.erasedId) {
          setState(() {
            _selected = null;
            _selectedWaypointIndex = null;
          });
        }
      }
      return;
    }

    final sx = LevelEditorOps.snapFloor(w.dx, _snapStep);
    final sy = LevelEditorOps.snapFloor(w.dy, _snapStep);
    setState(() {
      _dragKind = _DragKind.place;
      _placeStartGrid = Offset(sx, sy);
      _placeCurGrid = Offset(sx, sy);
    });
  }

  void _onPointerMove(PointerMoveEvent event) {
    final local = event.localPosition;
    if (_touchPointers.containsKey(event.pointer)) {
      _touchPointers[event.pointer] = local;
    }

    if (_dragKind == _DragKind.pinch &&
        _touchPointers.length >= 2 &&
        _pinchLastMid != null &&
        _pinchLastDist != null) {
      final pts = _touchPointers.values.take(2).toList();
      final mid = (pts[0] + pts[1]) / 2.0;
      final dist = math.max(12.0, (pts[1] - pts[0]).distance);
      final factor = dist / _pinchLastDist!;
      final panDelta = mid - _pinchLastMid!;
      setState(() {
        _viewport.offsetX += panDelta.dx;
        _viewport.offsetY += panDelta.dy;
        _viewport.zoomAround(mid, factor);
      });
      _pinchLastMid = mid;
      _pinchLastDist = dist;
      return;
    }

    if (_dragKind == _DragKind.pinchCooldown) return;

    final w = _viewport.screenToWorld(local);

    if (_dragKind == _DragKind.pan &&
        _panStartLocal != null &&
        _panStartViewport != null) {
      setState(() {
        _viewport.offsetX =
            _panStartViewport!.offsetX + (local.dx - _panStartLocal!.dx);
        _viewport.offsetY =
            _panStartViewport!.offsetY + (local.dy - _panStartLocal!.dy);
      });
      return;
    }

    if (_dragKind == _DragKind.moveWaypoint &&
        _selected?.kind == EditableObjectKind.movingWall &&
        _selectedWaypointIndex != null) {
      final mw = _level.movingWalls
          .where((m) => m.id == _selected!.id)
          .firstOrNull;
      if (mw != null) {
        final wps = mw.effectiveWaypoints;
        final wpIdx = _selectedWaypointIndex!;
        if (wpIdx >= 0 && wpIdx < wps.length) {
          final nx = LevelEditorOps.snapRound(w.dx - _moveOffX, _snapStep);
          final ny = LevelEditorOps.snapRound(w.dy - _moveOffY, _snapStep);
          final oldWp = wps[wpIdx];
          if ((nx - oldWp.x).abs() > 1e-4 || (ny - oldWp.y).abs() > 1e-4) {
            if (!_dragUndoPushed) {
              _pushUndo();
              _dragUndoPushed = true;
            }
            final nextLevel = LevelEditorOps.moveMovingWallWaypoint(
              _level,
              mw.id,
              wpIdx,
              nx,
              ny,
            );
            final movedMw = nextLevel.movingWalls
                .where((m) => m.id == mw.id)
                .firstOrNull;
            final movedWp = movedMw != null && wpIdx < movedMw.effectiveWaypoints.length
                ? movedMw.effectiveWaypoints[wpIdx]
                : null;
            _applyLevelChange(
              nextLevel,
              recordUndo: false,
              status: movedWp != null
                  ? 'Moved ${mw.id} WP #${wpIdx + 1} to (${movedWp.x}, ${movedWp.y})'
                  : null,
            );
          }
        }
      }
      return;
    }

    if (_dragKind == _DragKind.move && _selected != null) {
      final nx = LevelEditorOps.snapRound(w.dx - _moveOffX, _snapStep);
      final ny = LevelEditorOps.snapRound(w.dy - _moveOffY, _snapStep);
      final oldRect = LevelEditorOps.getObjectRect(_level, _selected!);
      if (oldRect != null &&
          ((nx - oldRect.x).abs() > 1e-4 || (ny - oldRect.y).abs() > 1e-4)) {
        if (!_dragUndoPushed) {
          _pushUndo();
          _dragUndoPushed = true;
        }
        _applyLevelChange(
          LevelEditorOps.moveObject(_level, _selected!, nx, ny),
          recordUndo: false,
        );
      }
      return;
    }

    if (_dragKind == _DragKind.resize && _selected != null) {
      final oldRect = LevelEditorOps.getObjectRect(_level, _selected!);
      if (oldRect != null) {
        final nw = math.max(
          _snapStep,
          LevelEditorOps.snapRound(w.dx - oldRect.x, _snapStep),
        );
        final nh = math.max(
          _snapStep,
          LevelEditorOps.snapRound(w.dy - oldRect.y, _snapStep),
        );
        if ((nw - oldRect.w).abs() > 1e-4 || (nh - oldRect.h).abs() > 1e-4) {
          _applyLevelChange(
            LevelEditorOps.resizeObject(_level, _selected!, nw, nh),
            recordUndo: false,
          );
        }
      }
      return;
    }

    if (_dragKind == _DragKind.erase) {
      final res = LevelEditorOps.eraseAt(_level, w.dx, w.dy);
      if (!identical(res.level, _level)) {
        if (!_dragUndoPushed) {
          _pushUndo();
          _dragUndoPushed = true;
        }
        _applyLevelChange(
          res.level,
          recordUndo: false,
          status: res.erasedId != null ? 'Erased ${res.erasedId}' : 'Cleared tile',
        );
        if (_selected?.id == res.erasedId) {
          setState(() {
            _selected = null;
            _selectedWaypointIndex = null;
          });
        }
      }
      return;
    }

    if (_dragKind == _DragKind.place) {
      setState(() {
        _placeCurGrid = Offset(
          LevelEditorOps.snapFloor(w.dx, _snapStep),
          LevelEditorOps.snapFloor(w.dy, _snapStep),
        );
      });
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    _finishPointer(event.pointer, canceled: false);
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _finishPointer(event.pointer, canceled: true);
  }

  void _finishPointer(int pointerId, {required bool canceled}) {
    _touchPointers.remove(pointerId);

    if (_dragKind == _DragKind.pinch) {
      if (_touchPointers.length >= 2) {
        final pts = _touchPointers.values.take(2).toList();
        _pinchLastMid = (pts[0] + pts[1]) / 2.0;
        _pinchLastDist = math.max(12.0, (pts[1] - pts[0]).distance);
        return;
      }
      _pinchLastMid = null;
      _pinchLastDist = null;
      setState(() {
        _dragKind = _touchPointers.isEmpty
            ? _DragKind.none
            : _DragKind.pinchCooldown;
        _placeStartGrid = null;
        _placeCurGrid = null;
        _dragUndoPushed = false;
      });
      return;
    }

    if (_dragKind == _DragKind.pinchCooldown) {
      if (_touchPointers.isEmpty) {
        setState(() => _dragKind = _DragKind.none);
      }
      return;
    }

    if (!canceled && _dragKind == _DragKind.place) {
      final preview = _computePreviewRect();
      if (preview != null) {
        _commitPlacementRect(preview);
      }
    }
    setState(() {
      _dragKind = _DragKind.none;
      _placeStartGrid = null;
      _placeCurGrid = null;
      _dragUndoPushed = false;
      _preGestureLevel = null;
      _preGestureSelected = null;
      _preGestureWaypointIndex = null;
    });
  }

  void _commitPlacementRect(MazeRect r) {
    final clamped = MazeRect(
      r.x.clamp(0.0, math.max(0.0, _level.width - 0.1)),
      r.y.clamp(0.0, math.max(0.0, _level.height - 0.1)),
      r.w.clamp(0.1, _level.width.toDouble()),
      r.h.clamp(0.1, _level.height.toDouble()),
    );

    switch (_activeTool) {
      case EditorTool.spawn:
        final gx = clamped.x.floor().clamp(0, _level.width - 1);
        final gy = clamped.y.floor().clamp(0, _level.height - 1);
        _applyLevelChange(
          LevelSerializer.setGridTile(_level, gx, gy, TileType.spawn),
          status: 'Moved Spawn S to ($gx, $gy)',
        );
      case EditorTool.exit:
        final gx = clamped.x.floor().clamp(0, _level.width - 1);
        final gy = clamped.y.floor().clamp(0, _level.height - 1);
        _applyLevelChange(
          LevelSerializer.setGridTile(_level, gx, gy, TileType.exit),
          status: 'Moved Exit E to ($gx, $gy)',
        );
      case EditorTool.wall:
        if (_snapStep >= 1.0 &&
            (clamped.x - clamped.x.round()).abs() < 1e-4 &&
            (clamped.y - clamped.y.round()).abs() < 1e-4) {
          _applyLevelChange(
            LevelEditorOps.paintGridRect(_level, clamped, TileType.wall),
            status: 'Painted grid wall',
          );
        } else {
          final id = LevelSerializer.nextObjectId(_level, 'W');
          _applyLevelChange(
            _level.copyWith(walls: [
              ..._level.walls,
              WallDef(id: id, rect: clamped),
            ]),
            status: 'Placed Wall Box $id',
          );
          _selected =
              SelectedObjectRef(kind: EditableObjectKind.wallBox, id: id);
        }
      case EditorTool.wallBox:
        final id = LevelSerializer.nextObjectId(_level, 'W');
        _applyLevelChange(
          _level.copyWith(walls: [
            ..._level.walls,
            WallDef(id: id, rect: clamped),
          ]),
          status: 'Placed Wall Box $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.wallBox, id: id);
      case EditorTool.barrier:
        final id = LevelSerializer.nextObjectId(_level, 'B_');
        _applyLevelChange(
          _level.copyWith(walls: [
            ..._level.walls,
            WallDef(
              id: id,
              rect: clamped,
              phaseCompatible: true,
              isBarrier: true,
            ),
          ]),
          status: 'Placed Phase Barrier $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.barrier, id: id);
      case EditorTool.pit:
        final id = LevelSerializer.nextObjectId(_level, 'pit_');
        _applyLevelChange(
          _level.copyWith(pits: [..._level.pits, PitDef(id: id, rect: clamped)]),
          status: 'Placed Pit $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.pit, id: id);
      case EditorTool.plate:
        final id = LevelSerializer.nextObjectId(_level, 'P');
        _applyLevelChange(
          _level.copyWith(plates: [
            ..._level.plates,
            PressurePlateDef(id: id, rect: clamped, label: id),
          ]),
          status: 'Placed Pressure Plate $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.plate, id: id);
      case EditorTool.door:
        final id = LevelSerializer.nextObjectId(_level, 'D');
        _applyLevelChange(
          _level.copyWith(doors: [
            ..._level.doors,
            DoorDef(
              id: id,
              rect: clamped,
              linkedPlateIds: _level.plates.isNotEmpty
                  ? [_level.plates.first.id]
                  : const [],
            ),
          ]),
          status: 'Placed Door $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.door, id: id);
      case EditorTool.movingWall:
        final id = LevelSerializer.nextObjectId(_level, 'MW');
        final toX = (clamped.x + 2.0).clamp(0.0, _level.width - clamped.w);
        _applyLevelChange(
          _level.copyWith(movingWalls: [
            ..._level.movingWalls,
            MovingWallDef(
              id: id,
              rect: clamped,
              toX: toX,
              toY: clamped.y,
            ),
          ]),
          status: 'Placed Moving Wall $id',
        );
        _selected =
            SelectedObjectRef(kind: EditableObjectKind.movingWall, id: id);
      case EditorTool.spike:
        final id = LevelSerializer.nextObjectId(_level, 'SP');
        _applyLevelChange(
          _level.copyWith(spikes: [
            ..._level.spikes,
            SpikeDef(id: id, rect: clamped),
          ]),
          status: 'Placed Spike $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.spike, id: id);
      case EditorTool.tripwire:
        final id = LevelSerializer.nextObjectId(_level, 'TW');
        _applyLevelChange(
          _level.copyWith(tripwires: [
            ..._level.tripwires,
            TripwireDef(id: id, rect: clamped),
          ]),
          status: 'Placed Tripwire $id',
        );
        _selected =
            SelectedObjectRef(kind: EditableObjectKind.tripwire, id: id);
      case EditorTool.arrow:
        final id = LevelSerializer.nextObjectId(_level, 'A');
        _applyLevelChange(
          _level.copyWith(arrows: [
            ..._level.arrows,
            ArrowTileDef(id: id, rect: clamped, angleDegrees: 0),
          ]),
          status: 'Placed Arrow $id',
        );
        _selected = SelectedObjectRef(kind: EditableObjectKind.arrow, id: id);
      case EditorTool.checkpoint:
        final id = LevelSerializer.nextObjectId(_level, 'CP');
        _applyLevelChange(
          _level.copyWith(checkpoints: [
            ..._level.checkpoints,
            CheckpointDef(id: id, rect: clamped),
          ]),
          status: 'Placed Checkpoint $id',
        );
        _selected =
            SelectedObjectRef(kind: EditableObjectKind.checkpoint, id: id);
      case EditorTool.dice1:
      case EditorTool.dice2:
      case EditorTool.dice3:
      case EditorTool.dice4:
      case EditorTool.dice5:
      case EditorTool.dice6:
        final eff = _activeTool.diceEffect ?? DiceEffect.sticky;
        final id = LevelSerializer.nextObjectId(_level, 'DICE');
        _applyLevelChange(
          _level.copyWith(diceTiles: [
            ..._level.diceTiles,
            DiceTileDef(id: id, rect: clamped, effect: eff),
          ]),
          status: 'Placed Dice ${eff.pipCount}:${eff.shortCode} ($id)',
        );
        _selected =
            SelectedObjectRef(kind: EditableObjectKind.diceTile, id: id);
      case EditorTool.select:
      case EditorTool.erase:
        break;
    }
  }

  void _deleteSelected() {
    final sel = _selected;
    if (sel == null) return;
    _applyLevelChange(
      LevelEditorOps.deleteObject(_level, sel),
      status: 'Deleted ${sel.id}',
    );
    setState(() {
      _selected = null;
      _selectedWaypointIndex = null;
    });
  }

  void _nudgeSelected(double dx, double dy) {
    final sel = _selected;
    if (sel == null) return;
    if (sel.kind == EditableObjectKind.movingWall &&
        _selectedWaypointIndex != null) {
      final mw =
          _level.movingWalls.where((m) => m.id == sel.id).firstOrNull;
      final wpIdx = _selectedWaypointIndex!;
      if (mw != null && wpIdx >= 0 && wpIdx < mw.effectiveWaypoints.length) {
        final wp = mw.effectiveWaypoints[wpIdx];
        _applyLevelChange(
          LevelEditorOps.moveMovingWallWaypoint(
            _level,
            mw.id,
            wpIdx,
            wp.x + dx * _snapStep,
            wp.y + dy * _snapStep,
          ),
        );
        return;
      }
    }
    final rect = LevelEditorOps.getObjectRect(_level, sel);
    if (rect == null) return;
    _applyLevelChange(
      LevelEditorOps.moveObject(
        _level,
        sel,
        rect.x + dx * _snapStep,
        rect.y + dy * _snapStep,
      ),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final primaryFocus = FocusManager.instance.primaryFocus;
    if (primaryFocus != null && primaryFocus != _focusNode) {
      // Let TextFields handle typing normally.
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.space) {
        setState(() => _spaceDown = true);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.delete ||
          key == LogicalKeyboardKey.backspace) {
        _deleteSelected();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.escape) {
        setState(() {
          _activeTool = EditorTool.select;
          _pickEndMode = false;
        });
        return KeyEventResult.handled;
      }
      final isCtrl = HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isMetaPressed;
      if (isCtrl && key == LogicalKeyboardKey.keyZ) {
        _undoEdit();
        return KeyEventResult.handled;
      }
    } else if (event is KeyUpEvent) {
      if (key == LogicalKeyboardKey.space) {
        setState(() => _spaceDown = false);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  // ---------- Dialogs: Chamber Settings, Export, Import, Drafts -------------

  Future<void> _openChamberSettingsDialog() async {
    final updated = await showDialog<LevelDefinition>(
      context: context,
      builder: (ctx) => _ChamberSettingsDialog(level: _level),
    );
    if (!mounted || updated == null) return;

    final sizeChanged =
        updated.width != _level.width || updated.height != _level.height;
    setState(() {
      _pushUndo();
      _level = updated;
      if (_selected != null &&
          LevelEditorOps.getObjectRect(updated, _selected!) == null) {
        _selected = null;
        _selectedWaypointIndex = null;
      }
      _statusText = sizeChanged
          ? 'Resized chamber to ${updated.width}x${updated.height}'
          : 'Updated chamber settings';
      _refreshLiveJson();
    });
    if (sizeChanged) {
      _fitView();
    }
  }

  Future<void> _openExportDialog() async {
    final validation = LevelSerializer.validate(_level);
    final prettyJson = LevelSerializer.toPrettyJson(_level);
    final defaultDir = await LevelFileExporter.defaultDirectory();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => _ExportLevelDialog(
        levelId: _level.id,
        validation: validation,
        prettyJson: prettyJson,
        defaultDir: defaultDir,
      ),
    );
  }

  Future<void> _openImportDialog() async {
    final imported = await showDialog<LevelDefinition>(
      context: context,
      builder: (ctx) => const _ImportLevelDialog(),
    );
    if (!mounted || imported == null) return;

    setState(() {
      _pushUndo();
      _level = imported;
      _selected = null;
      _selectedWaypointIndex = null;
      _statusText = 'Loaded ${imported.name}';
      _refreshLiveJson();
    });
    _fitView();
  }

  Future<void> _openDraftsDialog() async {
    var drafts = await _draftRepo.loadAll();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          backgroundColor: AppTheme.panelDark,
          title: const Text(
            'CUSTOM DRAFTS',
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: AppTheme.purpleAccent,
            ),
          ),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: 'SAVE CURRENT',
                          compact: true,
                          filled: true,
                          accentColor: AppTheme.greenAccent,
                          onPressed: () async {
                            final jsonStr = LevelSerializer.toPrettyJson(_level);
                            await _draftRepo.save(
                              CustomLevelDraft(
                                id: _level.id,
                                name: _level.name,
                                updatedAtIso: DateTime.now().toIso8601String(),
                                jsonString: jsonStr,
                              ),
                            );
                            drafts = await _draftRepo.loadAll();
                            setModalState(() {});
                            _showSnack('Saved draft "${_level.name}"');
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PixelButton(
                          label: 'NEW BLANK',
                          compact: true,
                          accentColor: AppTheme.amberAccent,
                          onPressed: () {
                            _applyLevelChange(
                              LevelSerializer.blankTemplate(),
                              status: 'Created new blank chamber',
                            );
                            _selected = null;
                            Navigator.of(ctx).pop();
                            _fitView();
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (drafts.isEmpty)
                    const Text(
                      'No local drafts saved yet.',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    )
                  else
                    for (final d in drafts)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.bgDark,
                          border: Border.all(color: AppTheme.panelBorder),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.name,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      color: AppTheme.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    d.id,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: AppTheme.textMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              tooltip: 'Load draft',
                              icon: const Icon(
                                Icons.folder_open,
                                size: 18,
                                color: AppTheme.cyanAccent,
                              ),
                              onPressed: () {
                                final parsed =
                                    LevelLoader.fromJsonString(d.jsonString);
                                _applyLevelChange(
                                  parsed,
                                  status: 'Loaded "${d.name}"',
                                );
                                _selected = null;
                                Navigator.of(ctx).pop();
                                _fitView();
                              },
                            ),
                            IconButton(
                              tooltip: 'Delete draft',
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: AppTheme.redAccent,
                              ),
                              onPressed: () async {
                                await _draftRepo.delete(d.id);
                                drafts = await _draftRepo.loadAll();
                                setModalState(() {});
                              },
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CLOSE'),
            ),
          ],
        ),
      ),
    );
  }

  void _openMobileInspectorSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.panelDark,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 14,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 16,
        ),
        child: SingleChildScrollView(
          child: StatefulBuilder(
            builder: (ctx, setSheetState) => LevelInspectorPanel(
              level: _level,
              selected: _selected,
              selectedWaypointIndex: _selectedWaypointIndex,
              onSelectWaypoint: (idx) {
                setState(() => _selectedWaypointIndex = idx);
                setSheetState(() {});
              },
              onLevelChanged: (next) {
                _applyLevelChange(next);
                setSheetState(() {});
              },
              onSelectionRenamed: (ref) {
                setState(() => _selected = ref);
                setSheetState(() {});
              },
              onDeleteSelected: () {
                _deleteSelected();
                Navigator.of(ctx).pop();
              },
              onPickMovingWallEnd: () {
                Navigator.of(ctx).pop();
                setState(() {
                  _pickEndMode = true;
                  _statusText = 'Tap map to set Moving Wall END position.';
                });
              },
              onStatusMessage: (m) => _showSnack(m, color: AppTheme.redAccent),
            ),
          ),
        ),
      ),
    );
  }

  void _playtestLevel() {
    final validation = LevelSerializer.validate(_level);
    if (!validation.isValid) {
      _showSnack(validation.errors.first, color: AppTheme.redAccent);
      return;
    }
    final entry = LevelEntry(
      id: _level.id,
      order: _level.order,
      name: _level.name,
      subtitle: _level.subtitle,
      assetPath: '',
    );
    Navigator.of(context).pushNamed(
      AppRoutes.game,
      arguments: GameLaunchArgs(
        entry: entry,
        customLevel: _level,
        isPlaytest: true,
      ),
    );
  }

  // ---------- Build UI (Adaptive Desktop 3-column vs Mobile compact) -------

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 840;
          return Scaffold(
            appBar: AppBar(
              title: const Text(
                'LEVEL MAKER',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                  fontSize: 15,
                ),
              ),
              actions: [
                IconButton(
                  tooltip: _permanentHighlights
                      ? 'Trigger Highlights: PERMANENT (tap for Temporary)'
                      : 'Trigger Highlights: TEMPORARY (tap for Permanent)',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: () => setState(() {
                    _permanentHighlights = !_permanentHighlights;
                    _statusText = _permanentHighlights
                        ? 'Trigger highlights: PERMANENT (all links & conditions shown)'
                        : 'Trigger highlights: TEMPORARY (selected object links only)';
                  }),
                  icon: Icon(
                    Icons.hub,
                    size: 19,
                    color: _permanentHighlights
                        ? AppTheme.cyanAccent
                        : AppTheme.textMuted,
                  ),
                ),
                IconButton(
                  tooltip: 'Undo (Ctrl+Z)',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  onPressed: _undoHistory.isNotEmpty ? _undoEdit : null,
                  icon: const Icon(Icons.undo, size: 19),
                ),
                IconButton(
                  tooltip: 'Fit View',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  onPressed: _fitView,
                  icon: const Icon(Icons.fit_screen, size: 19),
                ),
                if (isWide) ...[
                  IconButton(
                    tooltip: 'Drafts',
                    onPressed: _openDraftsDialog,
                    icon: const Icon(Icons.folder, size: 19),
                  ),
                  IconButton(
                    tooltip: 'Import JSON',
                    onPressed: _openImportDialog,
                    icon: const Icon(Icons.file_open, size: 19),
                  ),
                ],
                IconButton(
                  tooltip: 'Export JSON',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  onPressed: _openExportDialog,
                  icon: const Icon(Icons.code, size: 20, color: AppTheme.amberAccent),
                ),
                IconButton(
                  tooltip: 'Playtest',
                  padding: const EdgeInsets.all(4),
                  constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                  onPressed: _playtestLevel,
                  icon: const Icon(
                    Icons.play_arrow,
                    size: 24,
                    color: AppTheme.greenAccent,
                  ),
                ),
              ],
            ),
            body: SafeArea(
              child: isWide ? _buildDesktopBody() : _buildMobileBody(),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDesktopBody() {
    return Row(
      children: [
        // Left sidebar: Tools grid + Chamber quick config
        SizedBox(
          width: 260,
          child: Material(
            color: const Color(0xFF151821),
            child: Container(
              decoration: const BoxDecoration(
                border: Border(right: BorderSide(color: AppTheme.panelBorder)),
              ),
              child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'TOOLS',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF8FA0C8),
                  ),
                ),
                const SizedBox(height: 6),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 3.1,
                  children: [
                    for (final tool in EditorTool.values) _buildSwatchToolButton(tool),
                  ],
                ),
                const SizedBox(height: 8),
                PixelButton(
                  label: _undoHistory.isEmpty
                      ? 'UNDO CHANGE'
                      : 'UNDO CHANGE (${_undoHistory.length})',
                  compact: true,
                  icon: Icons.undo,
                  accentColor: _undoHistory.isNotEmpty
                      ? AppTheme.amberAccent
                      : AppTheme.panelBorder,
                  onPressed: _undoHistory.isNotEmpty ? _undoEdit : null,
                ),
                const SizedBox(height: 6),
                const Text(
                  'Click or drag to size. Select: drag to move (or tap a moving-wall waypoint # to move it), bottom-right square to resize, Del removes. Right/Middle-drag or Space+drag pans; wheel zooms.',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppTheme.textMuted,
                  ),
                ),
                const SizedBox(height: 14),
                const Text(
                  'CHAMBER',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF8FA0C8),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_level.name} (${_level.width}x${_level.height})\n'
                  'Run 2 Start: ${_level.startingBallType.displayName}\n'
                  'Dice Pool: ${_level.dicePlacementPoolSize}',
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text(
                      'Snap:',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: _buildSnapDropdown()),
                  ],
                ),
                const SizedBox(height: 8),
                PixelButton(
                  label: _permanentHighlights
                      ? 'HIGHLIGHTS: PERMANENT'
                      : 'HIGHLIGHTS: TEMPORARY',
                  compact: true,
                  icon: Icons.hub,
                  accentColor: _permanentHighlights
                      ? AppTheme.cyanAccent
                      : AppTheme.amberAccent,
                  onPressed: () => setState(() {
                    _permanentHighlights = !_permanentHighlights;
                    _statusText = _permanentHighlights
                        ? 'Trigger highlights: PERMANENT (all links & conditions shown)'
                        : 'Trigger highlights: TEMPORARY (selected object links only)';
                  }),
                ),
                const SizedBox(height: 6),
                PixelButton(
                  label: 'CHAMBER SETTINGS',
                  compact: true,
                  icon: Icons.tune,
                  accentColor: AppTheme.cyanAccent,
                  onPressed: _openChamberSettingsDialog,
                ),
              ],
            ),
          ),
            ),
          ),
        ),
        // Center interactive stage
        Expanded(child: _buildInteractiveStage()),
        // Right sidebar: Live Inspector + Live JSON
        SizedBox(
          width: 300,
          child: Material(
            color: const Color(0xFF151821),
            child: Container(
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: AppTheme.panelBorder)),
              ),
              child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'INSPECTOR',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF8FA0C8),
                  ),
                ),
                const SizedBox(height: 4),
                LevelInspectorPanel(
                  level: _level,
                  selected: _selected,
                  selectedWaypointIndex: _selectedWaypointIndex,
                  onSelectWaypoint: (idx) =>
                      setState(() => _selectedWaypointIndex = idx),
                  onLevelChanged: _applyLevelChange,
                  onSelectionRenamed: (ref) => setState(() => _selected = ref),
                  onDeleteSelected: _deleteSelected,
                  onPickMovingWallEnd: () => setState(() {
                    _pickEndMode = true;
                    _statusText = 'Click map to set Moving Wall END position.';
                  }),
                  onStatusMessage: (m) => _showSnack(m, color: AppTheme.redAccent),
                ),
                const Divider(color: AppTheme.panelBorder, height: 22),
                const Text(
                  'LEVEL JSON',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: Color(0xFF8FA0C8),
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _jsonLiveCtrl,
                  maxLines: 9,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppTheme.textPrimary,
                  ),
                  decoration: const InputDecoration(
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    PixelButton(
                      label: 'APPLY',
                      compact: true,
                      filled: true,
                      accentColor: AppTheme.cyanAccent,
                      onPressed: () {
                        try {
                          final parsed =
                              LevelLoader.fromJsonString(_jsonLiveCtrl.text);
                          _applyLevelChange(parsed, status: 'Applied JSON');
                          _selected = null;
                          _fitView();
                        } catch (e) {
                          _showSnack('Invalid JSON: $e',
                              color: AppTheme.redAccent);
                        }
                      },
                    ),
                    PixelButton(
                      label: 'EXPORT',
                      compact: true,
                      accentColor: AppTheme.amberAccent,
                      onPressed: _openExportDialog,
                    ),
                    PixelButton(
                      label: 'DRAFTS',
                      compact: true,
                      accentColor: AppTheme.purpleAccent,
                      onPressed: _openDraftsDialog,
                    ),
                  ],
                ),
              ],
            ),
          ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMobileBody() {
    return Column(
      children: [
        _buildMobileMetaBar(),
        Expanded(child: _buildInteractiveStage()),
        if (_selected != null) _buildMobileSelectedBar(),
        _buildMobileToolStrip(),
      ],
    );
  }

  Widget _buildInteractiveStage() {
    return Stack(
      children: [
        Positioned.fill(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final size = constraints.biggest;
              _lastCanvasSize = size;
              if (!_viewportInitialized && size.width > 0 && size.height > 0) {
                _viewportInitialized = true;
                _viewport.fitToSize(size, _level);
              }
              return MouseRegion(
                onHover: (ev) {
                  if (_dragKind != _DragKind.none) return;
                  final w = _viewport.screenToWorld(ev.localPosition);
                  setState(() {
                    _hoverGrid = (_activeTool == EditorTool.select ||
                            _activeTool == EditorTool.erase)
                        ? null
                        : Offset(
                            LevelEditorOps.snapFloor(w.dx, _snapStep),
                            LevelEditorOps.snapFloor(w.dy, _snapStep),
                          );
                  });
                },
                onExit: (_) => setState(() => _hoverGrid = null),
                child: Listener(
                  onPointerSignal: (signal) {
                    if (signal is PointerScrollEvent) {
                      final factor =
                          signal.scrollDelta.dy < 0 ? 1.14 : (1.0 / 1.14);
                      setState(() {
                        _viewport.zoomAround(signal.localPosition, factor);
                      });
                    }
                  },
                  onPointerDown: _onPointerDown,
                  onPointerMove: _onPointerMove,
                  onPointerUp: _onPointerUp,
                  onPointerCancel: _onPointerCancel,
                  child: CustomPaint(
                    size: size,
                    painter: LevelEditorPainter(
                      level: _level,
                      viewport: _viewport,
                      sprites: _sprites,
                      selected: _selected,
                      selectedWaypointIndex: _selectedWaypointIndex,
                      snapStep: _snapStep,
                      hoverGrid: _hoverGrid,
                      previewRect: _computePreviewRect(),
                      previewColor: _activeTool.swatchColor,
                      pickEndMode: _pickEndMode,
                      permanentHighlights: _permanentHighlights,
                    ),
                  ),
                ),
              );
            },
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              color: const Color(0xD80A0C12),
              child: Text(
                _statusText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: Color(0xFFAAB4C8),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSwatchToolButton(EditorTool tool) {
    final active = !_panMode && _activeTool == tool;
    return InkWell(
      onTap: () => setState(() {
        _panMode = false;
        _activeTool = tool;
        _pickEndMode = false;
        if (tool != EditorTool.select) {
          _selectedWaypointIndex = null;
        }
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF3B6A3B) : const Color(0xFF2A3042),
          border: Border.all(
            color: active ? const Color(0xFF5AA85A) : const Color(0xFF3A4258),
          ),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Row(
          children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(
                color: tool.swatchColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                tool.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSnapDropdown() {
    return DropdownButton<double>(
      value: _snapStep,
      isDense: true,
      dropdownColor: AppTheme.panelDark,
      style: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 11,
        color: AppTheme.cyanAccent,
      ),
      items: const [
        DropdownMenuItem(value: 1.0, child: Text('1 cell')),
        DropdownMenuItem(value: 0.5, child: Text('1/2 cell')),
        DropdownMenuItem(value: 0.25, child: Text('1/4 cell')),
        DropdownMenuItem(value: 0.1, child: Text('0.1 cell')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _snapStep = v);
      },
    );
  }

  Widget _buildMobileMetaBar() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: const BoxDecoration(
        color: AppTheme.panelDark,
        border: Border(bottom: BorderSide(color: AppTheme.panelBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${_level.name} • ${_level.width}x${_level.height} • '
                  'Start: ${_level.startingBallType.shortCode} • '
                  'Pool: ${_level.dicePlacementPoolSize}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              _buildSnapDropdown(),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: PixelButton(
                  label: 'SETTINGS',
                  compact: true,
                  icon: Icons.tune,
                  accentColor: AppTheme.cyanAccent,
                  onPressed: _openChamberSettingsDialog,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: PixelButton(
                  label: 'DRAFTS',
                  compact: true,
                  icon: Icons.folder,
                  accentColor: AppTheme.purpleAccent,
                  onPressed: _openDraftsDialog,
                ),
              ),
              const SizedBox(width: 5),
              Expanded(
                child: PixelButton(
                  label: 'IMPORT',
                  compact: true,
                  icon: Icons.file_open,
                  accentColor: AppTheme.amberAccent,
                  onPressed: _openImportDialog,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMobileSelectedBar() {
    final sel = _selected!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: const BoxDecoration(
        color: Color(0xFF1A2232),
        border: Border(top: BorderSide(color: AppTheme.cyanAccent)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            Text(
              (sel.kind == EditableObjectKind.movingWall &&
                      _selectedWaypointIndex != null)
                  ? '${sel.id} • WP #${_selectedWaypointIndex! + 1}'
                  : '${sel.kind.name.toUpperCase()}: ${sel.id}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: AppTheme.amberAccent,
              ),
            ),
            if (sel.kind == EditableObjectKind.movingWall &&
                _selectedWaypointIndex != null) ...[
              const SizedBox(width: 6),
              PixelButton(
                label: 'BASE',
                compact: true,
                accentColor: AppTheme.cyanAccent,
                onPressed: () => setState(() {
                  _selectedWaypointIndex = null;
                  _statusText = 'Selected ${sel.id} base wall';
                }),
              ),
            ],
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'Nudge Left',
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.chevron_left, size: 18),
              onPressed: () => _nudgeSelected(-1, 0),
            ),
            IconButton(
              tooltip: 'Nudge Up',
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.keyboard_arrow_up, size: 18),
              onPressed: () => _nudgeSelected(0, -1),
            ),
            IconButton(
              tooltip: 'Nudge Down',
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.keyboard_arrow_down, size: 18),
              onPressed: () => _nudgeSelected(0, 1),
            ),
            IconButton(
              tooltip: 'Nudge Right',
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              padding: EdgeInsets.zero,
              icon: const Icon(Icons.chevron_right, size: 18),
              onPressed: () => _nudgeSelected(1, 0),
            ),
            if (sel.kind == EditableObjectKind.movingWall) ...[
              const SizedBox(width: 4),
              PixelButton(
                label: '+ MAP WP',
                compact: true,
                accentColor: AppTheme.amberAccent,
                onPressed: () => setState(() {
                  _pickEndMode = true;
                  _statusText = 'Tap map to add Moving Wall waypoint.';
                }),
              ),
            ],
            const SizedBox(width: 6),
            PixelButton(
              label: 'INSPECT',
              compact: true,
              accentColor: AppTheme.cyanAccent,
              onPressed: _openMobileInspectorSheet,
            ),
            const SizedBox(width: 6),
            PixelButton(
              label: 'DEL',
              compact: true,
              accentColor: AppTheme.redAccent,
              onPressed: _deleteSelected,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileToolStrip() {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: const BoxDecoration(
        color: AppTheme.panelDark,
        border: Border(top: BorderSide(color: AppTheme.panelBorder, width: 2)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: _undoHistory.isNotEmpty ? _undoEdit : null,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  border: Border.all(
                    color: _undoHistory.isNotEmpty
                        ? AppTheme.amberAccent
                        : AppTheme.panelBorder,
                    width: _undoHistory.isNotEmpty ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.undo,
                      size: 15,
                      color: _undoHistory.isNotEmpty
                          ? AppTheme.amberAccent
                          : AppTheme.textMuted.withValues(alpha: 0.4),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _undoHistory.isEmpty
                          ? 'Undo'
                          : 'Undo(${_undoHistory.length})',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: _undoHistory.isNotEmpty
                            ? AppTheme.amberAccent
                            : AppTheme.textMuted.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: InkWell(
              onTap: () => setState(() => _panMode = !_panMode),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _panMode
                      ? AppTheme.amberAccent.withValues(alpha: 0.25)
                      : AppTheme.bgDark,
                  border: Border.all(
                    color: _panMode ? AppTheme.amberAccent : AppTheme.panelBorder,
                    width: _panMode ? 2 : 1,
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.pan_tool,
                      size: 15,
                      color: _panMode ? AppTheme.amberAccent : AppTheme.textMuted,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Pan',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color:
                            _panMode ? AppTheme.amberAccent : AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          for (final tool in EditorTool.values)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: InkWell(
                onTap: () => setState(() {
                  _panMode = false;
                  _activeTool = tool;
                  _pickEndMode = false;
                  if (tool != EditorTool.select) {
                    _selectedWaypointIndex = null;
                  }
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: (!_panMode && _activeTool == tool)
                        ? const Color(0xFF3B6A3B)
                        : AppTheme.bgDark,
                    border: Border.all(
                      color: (!_panMode && _activeTool == tool)
                          ? const Color(0xFF5AA85A)
                          : AppTheme.panelBorder,
                      width: (!_panMode && _activeTool == tool) ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: tool.swatchColor,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            tool.icon,
                            size: 14,
                            color: (!_panMode && _activeTool == tool)
                                ? Colors.white
                                : AppTheme.textMuted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tool.label,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ChamberSettingsDialog extends StatefulWidget {
  const _ChamberSettingsDialog({required this.level});

  final LevelDefinition level;

  @override
  State<_ChamberSettingsDialog> createState() => _ChamberSettingsDialogState();
}

class _ChamberSettingsDialogState extends State<_ChamberSettingsDialog> {
  late final TextEditingController _idCtrl;
  late final TextEditingController _orderCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _subCtrl;
  late final TextEditingController _widthCtrl;
  late final TextEditingController _heightCtrl;
  late final TextEditingController _poolCtrl;
  late final TextEditingController _hint1Ctrl;
  late final TextEditingController _hint2Ctrl;

  late DiceEffect _startBall;
  late final Set<DiceEffect> _allowedFaces;
  late bool _allowMulti;

  @override
  void initState() {
    super.initState();
    final lv = widget.level;
    _idCtrl = TextEditingController(text: lv.id);
    _orderCtrl = TextEditingController(text: '${lv.order}');
    _nameCtrl = TextEditingController(text: lv.name);
    _subCtrl = TextEditingController(text: lv.subtitle);
    _widthCtrl = TextEditingController(text: '${lv.width}');
    _heightCtrl = TextEditingController(text: '${lv.height}');
    _poolCtrl = TextEditingController(text: '${lv.dicePlacementPoolSize}');
    _hint1Ctrl = TextEditingController(
      text: lv.tutorialHints.isNotEmpty ? lv.tutorialHints[0] : '',
    );
    _hint2Ctrl = TextEditingController(
      text: lv.tutorialHints.length > 1 ? lv.tutorialHints[1] : '',
    );
    _startBall = lv.startingBallType;
    _allowedFaces = lv.allowedDiceFaces.toSet();
    _allowMulti = lv.allowMultipleDiceOnTile;
  }

  @override
  void dispose() {
    _idCtrl.dispose();
    _orderCtrl.dispose();
    _nameCtrl.dispose();
    _subCtrl.dispose();
    _widthCtrl.dispose();
    _heightCtrl.dispose();
    _poolCtrl.dispose();
    _hint1Ctrl.dispose();
    _hint2Ctrl.dispose();
    super.dispose();
  }

  void _applyAndClose() {
    FocusManager.instance.primaryFocus?.unfocus();
    final lv = widget.level;
    final nw = int.tryParse(_widthCtrl.text.trim()) ?? lv.width;
    final nh = int.tryParse(_heightCtrl.text.trim()) ?? lv.height;
    var updated = lv;
    if (nw != lv.width || nh != lv.height) {
      updated = LevelSerializer.resizeGrid(updated, nw, nh);
    }
    final hints = [
      if (_hint1Ctrl.text.trim().isNotEmpty) _hint1Ctrl.text.trim(),
      if (_hint2Ctrl.text.trim().isNotEmpty) _hint2Ctrl.text.trim(),
    ];
    updated = updated.copyWith(
      id: _idCtrl.text.trim().isEmpty ? lv.id : _idCtrl.text.trim(),
      order: int.tryParse(_orderCtrl.text.trim()) ?? lv.order,
      name: _nameCtrl.text.trim().isEmpty ? lv.name : _nameCtrl.text.trim(),
      subtitle: _subCtrl.text.trim(),
      startingBallType: _startBall,
      dicePlacementPoolSize:
          (int.tryParse(_poolCtrl.text.trim()) ?? lv.dicePlacementPoolSize)
              .clamp(0, 99),
      allowedDiceFaces: [
        for (final f in DiceEffect.allFaces)
          if (_allowedFaces.contains(f)) f,
      ],
      allowMultipleDiceOnTile: _allowMulti,
      tutorialHints: List.unmodifiable(hints),
    );
    Navigator.of(context).pop(updated);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.panelDark,
      title: const Text(
        'CHAMBER SETTINGS',
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
          fontSize: 15,
          color: AppTheme.cyanAccent,
        ),
      ),
      content: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _DialogTextField(label: 'Level ID', controller: _idCtrl),
              _DialogTextField(
                label: 'Order',
                controller: _orderCtrl,
                isNumber: true,
              ),
              _DialogTextField(label: 'Name', controller: _nameCtrl),
              _DialogTextField(label: 'Subtitle', controller: _subCtrl),
              Row(
                children: [
                  Expanded(
                    child: _DialogTextField(
                      label: 'Width (4-24)',
                      controller: _widthCtrl,
                      isNumber: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _DialogTextField(
                      label: 'Height (4-24)',
                      controller: _heightCtrl,
                      isNumber: true,
                    ),
                  ),
                ],
              ),
              DropdownButtonFormField<DiceEffect>(
                initialValue: _startBall,
                dropdownColor: AppTheme.panelDark,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'Run 2 Starting Ball Type',
                  labelStyle: TextStyle(fontFamily: 'monospace', fontSize: 11),
                ),
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: AppTheme.textPrimary,
                ),
                items: [
                  for (final eff in DiceEffect.values)
                    DropdownMenuItem(
                      value: eff,
                      child: Text(
                        eff == DiceEffect.none
                            ? 'Normal (none)'
                            : '${eff.displayName} (#${eff.pipCount})',
                      ),
                    ),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _startBall = v);
                },
              ),
              const SizedBox(height: 8),
              _DialogTextField(
                label: 'Dice Placement Pool Size',
                controller: _poolCtrl,
                isNumber: true,
              ),
              const Text(
                'Allowed Dice Faces in Run 1',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final f in DiceEffect.allFaces)
                    FilterChip(
                      label: Text(
                        '${f.pipCount}:${f.shortCode}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                        ),
                      ),
                      selected: _allowedFaces.contains(f),
                      selectedColor: f.color.withValues(alpha: 0.3),
                      onSelected: (on) {
                        setState(() {
                          if (on) {
                            _allowedFaces.add(f);
                          } else if (_allowedFaces.length > 1) {
                            _allowedFaces.remove(f);
                          }
                        });
                      },
                    ),
                ],
              ),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Allow multiple dice on same tile',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppTheme.textPrimary,
                  ),
                ),
                value: _allowMulti,
                onChanged: (v) => setState(() => _allowMulti = v),
              ),
              _DialogTextField(label: 'Run 1 Hint', controller: _hint1Ctrl),
              _DialogTextField(label: 'Run 2 Hint', controller: _hint2Ctrl),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('CANCEL'),
        ),
        PixelButton(
          label: 'APPLY',
          compact: true,
          filled: true,
          accentColor: AppTheme.greenAccent,
          onPressed: _applyAndClose,
        ),
      ],
    );
  }
}

class _ExportLevelDialog extends StatefulWidget {
  const _ExportLevelDialog({
    required this.levelId,
    required this.validation,
    required this.prettyJson,
    required this.defaultDir,
  });

  final String levelId;
  final LevelValidationResult validation;
  final String prettyJson;
  final String defaultDir;

  @override
  State<_ExportLevelDialog> createState() => _ExportLevelDialogState();
}

class _ExportLevelDialogState extends State<_ExportLevelDialog> {
  late final TextEditingController _dirCtrl;
  late final TextEditingController _fileCtrl;
  String? _exportStatus;

  @override
  void initState() {
    super.initState();
    _dirCtrl = TextEditingController(text: widget.defaultDir);
    _fileCtrl = TextEditingController(text: '${widget.levelId}.json');
  }

  @override
  void dispose() {
    _dirCtrl.dispose();
    _fileCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final validation = widget.validation;
    return AlertDialog(
      backgroundColor: AppTheme.panelDark,
      title: const Text(
        'EXPORT LEVEL JSON',
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
          fontSize: 15,
          color: AppTheme.amberAccent,
        ),
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!validation.isValid || validation.warnings.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(8),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: (validation.isValid
                            ? AppTheme.amberAccent
                            : AppTheme.redAccent)
                        .withValues(alpha: 0.14),
                    border: Border.all(
                      color: validation.isValid
                          ? AppTheme.amberAccent
                          : AppTheme.redAccent,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final e in validation.errors)
                        Text(
                          'ERROR: $e',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.redAccent,
                          ),
                        ),
                      for (final w in validation.warnings)
                        Text(
                          'WARN: $w',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.amberAccent,
                          ),
                        ),
                    ],
                  ),
                ),
              Container(
                height: 200,
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.bgDark,
                  border: Border.all(color: AppTheme.panelBorder),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    widget.prettyJson,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 10,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              _DialogTextField(label: 'File Name', controller: _fileCtrl),
              _DialogTextField(label: 'Export Directory', controller: _dirCtrl),
              if (_exportStatus != null) ...[
                const SizedBox(height: 6),
                Text(
                  _exportStatus!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppTheme.greenAccent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        PixelButton(
          label: 'COPY JSON',
          compact: true,
          icon: Icons.copy,
          accentColor: AppTheme.cyanAccent,
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.prettyJson));
            if (mounted) {
              setState(() => _exportStatus = 'Copied JSON to clipboard!');
            }
          },
        ),
        PixelButton(
          label: 'SAVE .JSON',
          compact: true,
          filled: true,
          icon: Icons.save_alt,
          accentColor: AppTheme.greenAccent,
          onPressed: () async {
            final res = await LevelFileExporter.saveJsonFile(
              fileName: _fileCtrl.text,
              jsonContent: widget.prettyJson,
              directoryPath: _dirCtrl.text,
            );
            if (mounted) setState(() => _exportStatus = res.message);
          },
        ),
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('CLOSE'),
        ),
      ],
    );
  }
}

class _ImportLevelDialog extends StatefulWidget {
  const _ImportLevelDialog();

  @override
  State<_ImportLevelDialog> createState() => _ImportLevelDialogState();
}

class _ImportLevelDialogState extends State<_ImportLevelDialog> {
  final TextEditingController _jsonCtrl = TextEditingController();
  String? _errorMsg;

  @override
  void dispose() {
    _jsonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.panelDark,
      title: const Text(
        'IMPORT LEVEL JSON',
        style: TextStyle(
          fontFamily: 'monospace',
          fontWeight: FontWeight.bold,
          fontSize: 15,
          color: AppTheme.cyanAccent,
        ),
      ),
      content: SizedBox(
        width: 400,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Load built-in chamber:',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final entry in LevelCatalog.entries)
                    PixelButton(
                      label: entry.displayCode,
                      compact: true,
                      accentColor: AppTheme.amberAccent,
                      onPressed: () async {
                        final loaded = await LevelCatalog.loadLevel(entry);
                        if (!context.mounted) return;
                        FocusManager.instance.primaryFocus?.unfocus();
                        Navigator.of(context).pop(loaded);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'Or paste Flutter or index.html sandbox JSON:',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: AppTheme.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _jsonCtrl,
                maxLines: 8,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: AppTheme.textPrimary,
                ),
                decoration: const InputDecoration(
                  hintText: '{ "id": "...", "grid": [...] }',
                  border: OutlineInputBorder(),
                ),
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 6),
                Text(
                  _errorMsg!,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppTheme.redAccent,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('CANCEL'),
        ),
        PixelButton(
          label: 'IMPORT PASTE',
          compact: true,
          filled: true,
          accentColor: AppTheme.greenAccent,
          onPressed: () {
            try {
              final parsed = LevelLoader.fromJsonString(_jsonCtrl.text);
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.of(context).pop(parsed);
            } catch (e) {
              setState(() => _errorMsg = 'Invalid JSON: $e');
            }
          },
        ),
      ],
    );
  }
}

class _DialogTextField extends StatelessWidget {
  const _DialogTextField({
    required this.label,
    required this.controller,
    this.isNumber = false,
  });

  final String label;
  final TextEditingController controller;
  final bool isNumber;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextField(
        controller: controller,
        keyboardType: isNumber
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 12,
          color: AppTheme.textPrimary,
        ),
        decoration: InputDecoration(
          isDense: true,
          labelText: label,
          labelStyle: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppTheme.textMuted,
          ),
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }
}
