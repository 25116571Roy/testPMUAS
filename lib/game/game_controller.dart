import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'game_state.dart';
import 'input/input_controller.dart';
import 'maze/level_definition.dart';
import 'maze/tile.dart';
import 'mechanics/checkpoint.dart';
import 'mechanics/dice_effect.dart';
import 'mechanics/door.dart';
import 'mechanics/hazard.dart';
import 'mechanics/moving_wall_state.dart';
import 'mechanics/pressure_plate.dart';
import 'physics/ball.dart';
import 'physics/collision_system.dart';
import 'physics/movement_config.dart';
import 'replay/ghost_player.dart';
import 'replay/replay_sample.dart';
import 'replay/route_recorder.dart';

/// Callback type for tactile/audio feedback events.
typedef FeedbackCallback = void Function(String eventKind);

/// Core simulation controller for Loop Dice Maze (independent of rendering).
class GameController extends ChangeNotifier {
  GameController({
    required this.level,
    this.config = const MovementConfig(),
    this._inputController,
    this.onFeedback,
  })  : ball = Ball(),
        recorder = RouteRecorder(fixedDt: config.fixedDt) {
    _initRuntimeStructures();
    startRun1();
  }

  final LevelDefinition level;
  final MovementConfig config;
  InputController? _inputController;
  final FeedbackCallback? onFeedback;

  final Ball ball;
  final RouteRecorder recorder;

  RunPhase phase = RunPhase.run1Recording;
  PlayStatus status = PlayStatus.playing;

  GhostPlayer? ghostPlayer;
  RecordedTimeline? run1Timeline;

  int tick = 0;
  double _accumulator = 0.0;

  double run1TimeSeconds = 0.0;
  double run2TimeSeconds = 0.0;
  double penaltySeconds = 0.0;
  int falls = 0;
  int rewinds = 0;
  int ghostTouches = 0;
  int _run1EndFalls = 0;
  int _run1EndRewinds = 0;

  int get run1EndFalls => _run1EndFalls;
  int get run1EndRewinds => _run1EndRewinds;

  double flashTimer = 0.0;
  String? statusBanner;
  double statusBannerTimer = 0.0;
  String? activeCheckpointId;

  late CheckpointState _checkpointState;

  late List<SolidRect> _staticSolids;
  final Map<String, PressurePlateState> plateStates = {};
  final Map<String, DoorState> doorStates = {};
  final Map<String, MovingWallState> movingWallStates = {};

  /// Active temporary, held, and latched target states.
  final Map<String, double> _targetDisableRemainingSeconds = {};
  final Set<String> _heldDisabledTargets = {};
  final Set<String> _permanentlyDisabledTargets = {};
  final Map<String, double> _timedArrowRotations = {};
  final Map<String, double> _timedArrowRotationRemainingSeconds = {};
  final Map<String, double> _heldArrowRotations = {};
  final Map<String, double> _permanentArrowRotations = {};
  final Map<String, double> _triggerHighlightRemainingSeconds = {};

  /// Run 1 player-placed dice tiles (live during Run 1, frozen layout in Run 2).
  final List<PlacedDiceTile> _placedDiceTiles = [];
  List<PlacedDiceTile> _run1SavedPlacements = const [];
  int _placementCounter = 0;

  final Set<String> _consumedPlacedDiceIds = {};
  final Set<String> _insidePlacedDiceIds = {};
  final Set<String> _consumedAuthoredDiceIds = {};
  final Set<String> _insideAuthoredDiceIds = {};
  final Set<String> _insideTripwires = {};
  final Set<String> _insideCheckpoints = {};
  final Map<String, bool> _prevPlayerPlatePress = {};
  final Map<String, bool> _prevPlateActivated = {};

  bool _crushedThisTick = false;

  int _ghostTouchCooldownTicks = 0;
  bool _ghostSeparatedOnce = false;
  bool _wasTouchingGhost = false;
  DiceEffect _activeEffect = DiceEffect.none;

  int lastCollisionTick = -100;
  double? lastCollisionX;
  double? lastCollisionY;
  double? lastCollisionNx;
  double? lastCollisionNy;
  SolidKind? lastCollisionKind;
  bool lastCollisionBounced = false;
  int totalCollisions = 0;

  /// Active solid colliders for Playtest collision visualization.
  List<SolidRect> get debugActiveSolids => _buildActiveSolids();

  /// Optional external override input (e.g. keyboard WASD for desktop testing).
  InputVector keyboardOverride = InputVector.zero;

  void setInputController(InputController? controller) {
    _inputController = controller;
  }

  double get simulationTimeSeconds => tick * config.fixedDt;

  DiceEffect get activeEffect =>
      phase == RunPhase.run2Ghost ? _activeEffect : DiceEffect.none;

  /// Placed dice tiles visible in the current run.
  List<PlacedDiceTile> get activePlacedDiceTiles =>
      phase == RunPhase.run1Recording
          ? List.unmodifiable(_placedDiceTiles)
          : _run1SavedPlacements;

  /// Remaining shared placements in Run 1.
  int get remainingDicePool =>
      math.max(0, level.dicePlacementPoolSize - _placedDiceTiles.length);

  bool get canUndoDicePlacement =>
      phase == RunPhase.run1Recording &&
      status == PlayStatus.playing &&
      _placedDiceTiles.isNotEmpty;

  PlacedDiceTile? get lastPlacedDiceTile =>
      _placedDiceTiles.isNotEmpty ? _placedDiceTiles.last : null;

  bool isTargetDisabled(String targetId) =>
      (_targetDisableRemainingSeconds[targetId] ?? 0.0) > 0.0 ||
      _heldDisabledTargets.contains(targetId) ||
      _permanentlyDisabledTargets.contains(targetId);

  /// Normalized intensity `[0..1]` for temporary multi-trigger highlights
  /// when a player presses a pressure plate linked to a multi-trigger object.
  double objectHighlightIntensity(String objectId) {
    final rem = _triggerHighlightRemainingSeconds[objectId] ?? 0.0;
    if (rem <= 0.0) return 0.0;
    return (rem / 0.6).clamp(0.0, 1.0);
  }

  /// Effective angle in degrees for [arrow], including any active plate rotation.
  double effectiveArrowAngle(ArrowTileDef arrow) {
    final delta = (_heldArrowRotations[arrow.id] ?? 0.0) +
        (_timedArrowRotations[arrow.id] ?? 0.0) +
        (_permanentArrowRotations[arrow.id] ?? 0.0);
    return (arrow.angleDegrees + delta) % 360.0;
  }

  /// Resolves world rectangle for a spike (stationary or parent-wall attached).
  MazeRect resolveSpikeRect(SpikeDef spike) {
    if (!spike.isAttached) return spike.rect;
    final parent = movingWallStates[spike.parentWallId];
    return spike.resolveWorldRect(parent?.currentRect);
  }

  bool isAuthoredDiceConsumed(String id) =>
      _consumedAuthoredDiceIds.contains(id);

  /// Whether an object with [avail] is active in the current run phase.
  bool isObjectActiveInCurrentPhase(RunAvailability avail) =>
      (phase == RunPhase.run1Recording || phase == RunPhase.run1Summary)
          ? avail.isActiveInRun1
          : avail.isActiveInRun2;

  List<PressurePlateState> get insufficientDwellPlates {
    final timeline = run1Timeline;
    if (timeline == null) return const [];
    return plateStates.values.where((p) {
      if (!p.def.runAvailability.isActiveInRun1) return false;
      if (p.def.requiredDwellSeconds <= 0) return false;
      final recorded = timeline.plateMaxDwellSeconds[p.def.id] ?? 0.0;
      return recorded < p.def.requiredDwellSeconds;
    }).toList();
  }

  void _initRuntimeStructures() {
    _rebuildStaticSolidsForPhase();

    plateStates.clear();
    for (final p in level.plates) {
      plateStates[p.id] = PressurePlateState(p);
    }

    doorStates.clear();
    for (final d in level.doors) {
      doorStates[d.id] = DoorState(d);
    }

    movingWallStates.clear();
    for (final mw in level.movingWalls) {
      movingWallStates[mw.id] = MovingWallState(mw);
    }
  }

  void _rebuildStaticSolidsForPhase() {
    const pad = 12.0;
    final w = level.width.toDouble();
    final h = level.height.toDouble();
    _staticSolids = [
      for (final wall in level.walls)
        if (isObjectActiveInCurrentPhase(wall.runAvailability))
          SolidRect(
            id: wall.id,
            kind: wall.isBarrier ? SolidKind.barrier : SolidKind.wall,
            rect: wall.rect,
            phaseCompatible: wall.phaseCompatible,
            bouncy: wall.bouncy,
          ),
      SolidRect(
        id: 'bound_left',
        kind: SolidKind.bounds,
        rect: MazeRect(-pad, -pad, pad, h + 2 * pad),
      ),
      SolidRect(
        id: 'bound_right',
        kind: SolidKind.bounds,
        rect: MazeRect(w, -pad, pad, h + 2 * pad),
      ),
      SolidRect(
        id: 'bound_top',
        kind: SolidKind.bounds,
        rect: MazeRect(-pad, -pad, w + 2 * pad, pad),
      ),
      SolidRect(
        id: 'bound_bottom',
        kind: SolidKind.bounds,
        rect: MazeRect(-pad, h, w + 2 * pad, pad),
      ),
    ];
  }

  void startRun1() {
    phase = RunPhase.run1Recording;
    status = PlayStatus.playing;
    tick = 0;
    _accumulator = 0.0;
    run1TimeSeconds = 0.0;
    run2TimeSeconds = 0.0;
    penaltySeconds = 0.0;
    falls = 0;
    rewinds = 0;
    ghostTouches = 0;
    _run1EndFalls = 0;
    _run1EndRewinds = 0;
    flashTimer = 0.0;
    statusBanner = 'RUN 1: Record route & place dice tiles!';
    statusBannerTimer = 2.8;
    activeCheckpointId = null;
    ghostPlayer = null;
    run1Timeline = null;

    _placedDiceTiles.clear();
    _run1SavedPlacements = const [];
    _placementCounter = 0;
    _activeEffect = DiceEffect.none;

    recorder.clear();
    _rebuildStaticSolidsForPhase();
    _resetTransientState();

    final params = config.resolveForEffect(DiceEffect.none);
    ball.reset(level.spawnRect.centerX, level.spawnRect.centerY, params);

    _checkpointState = _captureCheckpoint(
      x: ball.x,
      y: ball.y,
      checkpointId: null,
    );
    _updatePlates(recordEvents: false);
    _updateDoors();
    recorder.recordSample(0, ball);
    notifyListeners();
  }

  void startRun2() {
    if (phase == RunPhase.run1Recording || phase == RunPhase.run1Summary) {
      _run1EndFalls = falls;
      _run1EndRewinds = rewinds;
    } else {
      falls = _run1EndFalls;
      rewinds = _run1EndRewinds;
      penaltySeconds = 0.0;
      ghostTouches = 0;
    }

    final timeline = run1Timeline ??
        recorder.buildTimeline(placedDiceTiles: _placedDiceTiles);
    run1Timeline = timeline;
    _run1SavedPlacements = List.unmodifiable(timeline.placedDiceTiles);
    ghostPlayer = GhostPlayer(timeline);

    phase = RunPhase.run2Ghost;
    status = PlayStatus.playing;
    tick = 0;
    _accumulator = 0.0;
    run2TimeSeconds = 0.0;
    _ghostTouchCooldownTicks = 0;
    _ghostSeparatedOnce = false;
    _wasTouchingGhost = false;
    activeCheckpointId = null;

    _rebuildStaticSolidsForPhase();
    _resetTransientState();
    _activeEffect = level.startingBallType;

    final params = config.resolveForEffect(_activeEffect);
    ball.reset(level.spawnRect.centerX, level.spawnRect.centerY, params);

    _checkpointState = _captureCheckpoint(
      x: ball.x,
      y: ball.y,
      checkpointId: null,
    );
    _updatePlates(recordEvents: false);
    _updateDoors();

    statusBanner = _activeEffect != DiceEffect.none
        ? 'RUN 2: Ghost active! Start: ${_activeEffect.displayName}'
        : 'RUN 2: Cooperate with your Ghost!';
    statusBannerTimer = 2.8;
    notifyListeners();
  }

  /// Restores a previously recorded Run 1 timeline and launches directly into Run 2.
  void startRun2FromSavedTimeline({
    required RecordedTimeline timeline,
    required double run1TimeSeconds,
    int run1Falls = 0,
    int run1Rewinds = 0,
  }) {
    this.run1TimeSeconds = run1TimeSeconds;
    _run1EndFalls = run1Falls;
    _run1EndRewinds = run1Rewinds;
    falls = run1Falls;
    rewinds = run1Rewinds;
    penaltySeconds = 0.0;
    ghostTouches = 0;
    run1Timeline = timeline;
    _placedDiceTiles
      ..clear()
      ..addAll(timeline.placedDiceTiles);
    _run1SavedPlacements = List.unmodifiable(timeline.placedDiceTiles);
    phase = RunPhase.run2Ghost;
    startRun2();
  }

  void _resetTransientState() {
    _consumedPlacedDiceIds.clear();
    _insidePlacedDiceIds.clear();
    _consumedAuthoredDiceIds.clear();
    _insideAuthoredDiceIds.clear();
    _insideTripwires.clear();
    _insideCheckpoints.clear();
    _prevPlayerPlatePress.clear();
    _prevPlateActivated.clear();
    _crushedThisTick = false;
    _targetDisableRemainingSeconds.clear();
    _heldDisabledTargets.clear();
    _permanentlyDisabledTargets.clear();
    _timedArrowRotations.clear();
    _timedArrowRotationRemainingSeconds.clear();
    _heldArrowRotations.clear();
    _permanentArrowRotations.clear();
    _triggerHighlightRemainingSeconds.clear();
    for (final p in plateStates.values) {
      p.reset();
    }
    for (final d in doorStates.values) {
      d.reset();
    }
    for (final mw in movingWallStates.values) {
      mw.reset();
    }
  }

  /// Checks whether a dice tile can be placed at grid coordinate ([tx], [ty]).
  bool canPlaceDiceAt(int tx, int ty) {
    if (!level.mazeMap.inBounds(tx, ty)) return false;
    final tileType = level.mazeMap.tileAt(tx, ty);
    if (tileType == TileType.wall || tileType == TileType.pit) {
      return false;
    }

    final cx = tx + 0.5;
    final cy = ty + 0.5;
    for (final w in level.walls) {
      if (!w.runAvailability.isActiveInRun1) continue;
      if (w.rect.containsPoint(cx, cy)) return false;
    }
    for (final pit in level.pits) {
      if (!pit.runAvailability.isActiveInRun1) continue;
      if (pit.rect.containsPoint(cx, cy)) return false;
    }

    if (!level.allowMultipleDiceOnTile) {
      for (final existing in _placedDiceTiles) {
        if (existing.tileX == tx && existing.tileY == ty) {
          return false;
        }
      }
    }
    return true;
  }

  /// Places a dice-changing tile on the grid cell currently occupied by the ball.
  ///
  /// Allowed only during Run 1 gameplay and consumes one use from the shared pool.
  bool placeDiceTile(DiceEffect effect) {
    if (phase != RunPhase.run1Recording || status != PlayStatus.playing) {
      return false;
    }
    if (effect == DiceEffect.none || !level.allowedDiceFaces.contains(effect)) {
      statusBanner = 'Face ${effect.displayName} is locked in this chamber';
      statusBannerTimer = 1.6;
      notifyListeners();
      return false;
    }
    if (remainingDicePool <= 0) {
      statusBanner = 'No dice placements left! Use Undo to retrieve.';
      statusBannerTimer = 1.8;
      onFeedback?.call('invalid');
      notifyListeners();
      return false;
    }

    final tx = ball.x.floor();
    final ty = ball.y.floor();
    if (!canPlaceDiceAt(tx, ty)) {
      statusBanner = 'Cannot place dice tile on this spot!';
      statusBannerTimer = 1.6;
      onFeedback?.call('invalid');
      notifyListeners();
      return false;
    }

    final placed = PlacedDiceTile(
      id: 'placed_${++_placementCounter}',
      tileX: tx,
      tileY: ty,
      effect: effect,
      order: _placedDiceTiles.length + 1,
      placedAtTick: tick,
    );
    _placedDiceTiles.add(placed);
    statusBanner =
        'Placed ${effect.displayName} (#${effect.pipCount}) at ($tx, $ty)';
    statusBannerTimer = 1.6;
    onFeedback?.call('dice_place');
    notifyListeners();
    return true;
  }

  /// Removes the most recently placed dice tile and restores one pool use.
  bool undoLastDicePlacement() {
    if (phase != RunPhase.run1Recording || status != PlayStatus.playing) {
      return false;
    }
    if (_placedDiceTiles.isEmpty) {
      return false;
    }
    final removed = _placedDiceTiles.removeLast();
    statusBanner = 'Retrieved ${removed.effect.displayName} tile';
    statusBannerTimer = 1.5;
    onFeedback?.call('dice_undo');
    notifyListeners();
    return true;
  }

  void pauseGame() {
    if (status == PlayStatus.playing) {
      status = PlayStatus.paused;
      notifyListeners();
    }
  }

  void resumeGame() {
    if (status == PlayStatus.paused) {
      status = PlayStatus.playing;
      notifyListeners();
    }
  }

  /// Pauses (if running) and advances exactly one 60 Hz simulation tick for Playtest debug.
  void stepSingleFrame() {
    if (status == PlayStatus.run1CompletePrompt ||
        status == PlayStatus.levelComplete) {
      return;
    }
    status = PlayStatus.playing;
    stepTick();
    status = PlayStatus.paused;
    notifyListeners();
  }

  CheckpointState _captureCheckpoint({
    required double x,
    required double y,
    required String? checkpointId,
  }) {
    final timers = <String, int>{};
    for (final entry in doorStates.entries) {
      if (entry.value.openUntilTick > tick) {
        timers[entry.key] = entry.value.openUntilTick;
      }
    }
    return CheckpointState(
      tick: tick,
      x: x,
      y: y,
      vx: 0.0,
      vy: 0.0,
      activeEffect: activeEffect,
      bounceBoostTicks: ball.bounceBoostTicks,
      bounceCooldownTicks: ball.bounceCooldownTicks,
      attachedWallId: ball.attachedWallId,
      attachCooldownTicks: ball.attachCooldownTicks,
      lastArrowId: ball.lastArrowId,
      arrowChainCount: ball.arrowChainCount,
      consumedPlacedDiceIds: Set<String>.from(_consumedPlacedDiceIds),
      consumedAuthoredDiceIds: Set<String>.from(_consumedAuthoredDiceIds),
      placedDiceTiles: List<PlacedDiceTile>.from(_placedDiceTiles),
      plateSnapshots: {
        for (final entry in plateStates.entries)
          entry.key: entry.value.snapshot(),
      },
      doorOpenUntilTicks: timers,
      movingWallSnapshots: {
        for (final entry in movingWallStates.entries)
          entry.key: entry.value.snapshot(),
      },
      targetDisableRemainingSeconds:
          Map<String, double>.from(_targetDisableRemainingSeconds),
      heldDisabledTargets: Set<String>.from(_heldDisabledTargets),
      permanentlyDisabledTargets: Set<String>.from(_permanentlyDisabledTargets),
      timedArrowRotations: Map<String, double>.from(_timedArrowRotations),
      timedArrowRotationRemainingSeconds:
          Map<String, double>.from(_timedArrowRotationRemainingSeconds),
      heldArrowRotations: Map<String, double>.from(_heldArrowRotations),
      permanentArrowRotations:
          Map<String, double>.from(_permanentArrowRotations),
      prevPlateActivated: Map<String, bool>.from(_prevPlateActivated),
      ghostTick: ghostPlayer?.currentTick ?? 0,
      checkpointId: checkpointId,
    );
  }

  /// Restores the active checkpoint state atomically.
  /// Run 1 rewind is free; Run 2 rewind applies [config.run2RewindPenaltySeconds].
  void rewindToCheckpoint() {
    if (status != PlayStatus.playing && status != PlayStatus.paused) return;

    rewinds++;
    if (phase == RunPhase.run2Ghost) {
      penaltySeconds += config.run2RewindPenaltySeconds;
      statusBanner =
          'Rewind! +${config.run2RewindPenaltySeconds.toStringAsFixed(0)}s penalty';
    } else {
      statusBanner = 'Rewound to checkpoint (Free in Run 1)';
    }
    statusBannerTimer = 2.0;
    flashTimer = 0.25;

    _restoreCheckpoint(_checkpointState);
    if (status == PlayStatus.paused) {
      status = PlayStatus.playing;
    }
    onFeedback?.call('rewind');
    notifyListeners();
  }

  void _restoreCheckpoint(CheckpointState cp) {
    tick = cp.tick;
    _accumulator = 0.0;
    _activeEffect = cp.activeEffect;

    _consumedPlacedDiceIds
      ..clear()
      ..addAll(cp.consumedPlacedDiceIds);
    _consumedAuthoredDiceIds
      ..clear()
      ..addAll(cp.consumedAuthoredDiceIds);
    _crushedThisTick = false;

    if (phase == RunPhase.run1Recording) {
      _placedDiceTiles
        ..clear()
        ..addAll(cp.placedDiceTiles);
    }

    for (final entry in plateStates.entries) {
      final snap = cp.plateSnapshots[entry.key];
      if (snap != null) {
        entry.value.restoreFrom(snap);
      } else {
        entry.value.reset();
      }
    }

    for (final d in doorStates.values) {
      d.openUntilTick = cp.doorOpenUntilTicks[d.def.id] ?? 0;
    }

    for (final entry in movingWallStates.entries) {
      final snap = cp.movingWallSnapshots[entry.key];
      if (snap != null) {
        entry.value.restoreFrom(snap);
      } else {
        entry.value.reset();
      }
    }

    _targetDisableRemainingSeconds
      ..clear()
      ..addAll(cp.targetDisableRemainingSeconds);
    _heldDisabledTargets
      ..clear()
      ..addAll(cp.heldDisabledTargets);
    _permanentlyDisabledTargets
      ..clear()
      ..addAll(cp.permanentlyDisabledTargets);
    _timedArrowRotations
      ..clear()
      ..addAll(cp.timedArrowRotations);
    _timedArrowRotationRemainingSeconds
      ..clear()
      ..addAll(cp.timedArrowRotationRemainingSeconds);
    _heldArrowRotations
      ..clear()
      ..addAll(cp.heldArrowRotations);
    _permanentArrowRotations
      ..clear()
      ..addAll(cp.permanentArrowRotations);
    _triggerHighlightRemainingSeconds.clear();
    _prevPlateActivated
      ..clear()
      ..addAll(cp.prevPlateActivated);

    ghostPlayer?.setTick(cp.ghostTick);
    _wasTouchingGhost = false;
    _ghostTouchCooldownTicks = 30;

    final params = config.resolveForEffect(
      activeEffect,
      isBounceBoosted: cp.bounceBoostTicks > 0,
    );
    ball.reset(cp.x, cp.y, params);
    ball.vx = cp.vx;
    ball.vy = cp.vy;
    ball.bounceBoostTicks = cp.bounceBoostTicks;
    ball.bounceCooldownTicks = cp.bounceCooldownTicks;
    ball.attachedWallId = cp.attachedWallId;
    ball.attachCooldownTicks = cp.attachCooldownTicks;
    ball.lastArrowId = cp.lastArrowId;
    ball.arrowChainCount = cp.arrowChainCount;

    _insideCheckpoints
      ..clear()
      ..addAll(
        level.checkpoints
            .where((c) => c.rect.containsPoint(ball.x, ball.y))
            .map((c) => c.id),
      );
    _insidePlacedDiceIds
      ..clear()
      ..addAll(
        activePlacedDiceTiles
            .where((t) => t.overlapsCircle(ball.x, ball.y, ball.radius))
            .map((t) => t.id),
      );
    _insideAuthoredDiceIds
      ..clear()
      ..addAll(
        level.diceTiles
            .where(
              (t) =>
                  isObjectActiveInCurrentPhase(t.runAvailability) &&
                  t.rect.overlapsCircle(ball.x, ball.y, ball.radius),
            )
            .map((t) => t.id),
      );
    _insideTripwires
      ..clear()
      ..addAll(
        level.tripwires
            .where((tw) => tw.rect.overlapsCircle(ball.x, ball.y, ball.radius))
            .map((tw) => tw.id),
      );

    if (phase == RunPhase.run1Recording) {
      recorder.truncateToTick(cp.tick);
      _prevPlayerPlatePress.clear();
      _prevPlateActivated.clear();
      _updatePlates(recordEvents: false);
    } else {
      _updatePlates(recordEvents: false);
    }
    _updateDoors();
  }

  /// Advances the simulation by [frameDt] seconds in deterministic fixed steps.
  void update(double frameDt) {
    if (status != PlayStatus.playing) return;
    if (frameDt <= 0) return;

    if (flashTimer > 0) {
      flashTimer = math.max(0.0, flashTimer - frameDt);
    }
    if (statusBannerTimer > 0) {
      statusBannerTimer = math.max(0.0, statusBannerTimer - frameDt);
      if (statusBannerTimer == 0) {
        statusBanner = null;
      }
    }

    _accumulator += math.min(frameDt, 0.1);
    while (_accumulator >= config.fixedDt) {
      if (status != PlayStatus.playing) break;
      stepTick();
      _accumulator -= config.fixedDt;
    }
    notifyListeners();
  }

  InputVector _readEffectiveInput() {
    if (!keyboardOverride.isZero) {
      return keyboardOverride.clamped();
    }
    return (_inputController?.currentInput ?? InputVector.zero).clamped();
  }

  /// Executes a single deterministic simulation tick (1/60s).
  void stepTick() {
    if (status != PlayStatus.playing) return;

    // Decrement tick-based temporary states cleanly at fixed 60 Hz.
    if (ball.attachCooldownTicks > 0) {
      ball.attachCooldownTicks--;
    }
    if (ball.glideWallBoostCooldownTicks > 0) {
      ball.glideWallBoostCooldownTicks--;
    }

    final subCount = math.max(1, config.substeps);
    final subDt = config.fixedDt / subCount;
    final touchedMovingWallIds = <String>{};
    var triggeredBounceThisTick = false;
    _crushedThisTick = false;

    for (var i = 0; i < subCount; i++) {
      if (_physicsSubstep(subDt, touchedMovingWallIds)) {
        triggeredBounceThisTick = true;
      }
      if (_crushedThisTick) break;
    }

    // Update Grow moving-wall resistance/push/slow/stop state for next tick.
    _updateGrowWallResistance(touchedMovingWallIds);

    if (!triggeredBounceThisTick && ball.bounceBoostTicks > 0) {
      ball.bounceBoostTicks--;
      if (ball.bounceBoostTicks == 0 && activeEffect == DiceEffect.bounce) {
        // Start post-bounce cooldown and immediately restore Bounce base Speed 3 / Friction 3.
        ball.bounceCooldownTicks = config.bounceCooldownTicks;
        ball.applyParams(
          config.resolveForEffect(DiceEffect.bounce, isBounceBoosted: false),
        );
      }
    } else if (!triggeredBounceThisTick && ball.bounceCooldownTicks > 0) {
      ball.bounceCooldownTicks--;
    }

    tick++;
    if (phase == RunPhase.run1Recording) {
      run1TimeSeconds = tick * config.fixedDt;
    } else if (phase == RunPhase.run2Ghost) {
      run2TimeSeconds += config.fixedDt;
      ghostPlayer?.step();
      if (_ghostTouchCooldownTicks > 0) {
        _ghostTouchCooldownTicks--;
      }
    }

    _decrementTargetDisables(config.fixedDt);
    _updatePlates(recordEvents: phase == RunPhase.run1Recording);
    _updateDoors();

    if (_checkHazards()) {
      return;
    }

    _updateCheckpointsAndTriggers();

    if (phase == RunPhase.run1Recording) {
      recorder.recordSample(tick, ball);
    }

    _checkExit();
  }

  bool _physicsSubstep(double dt, Set<String> touchedMovingWallIds) {
    var triggeredBounce = false;
    final params = config.resolveForEffect(
      activeEffect,
      isBounceBoosted: ball.isBounceBoosted,
    );
    ball.applyParams(params);

    // Sync Grow contact resistance before stepping moving walls so halted walls
    // do not advance into Grow on the next substep.
    if (activeEffect == DiceEffect.grow) {
      _updateGrowWallResistance(touchedMovingWallIds);
    }

    // Advance stateful moving walls by subDt.
    for (final mw in movingWallStates.values) {
      if (!isObjectActiveInCurrentPhase(mw.def.runAvailability)) continue;
      mw.step(dt);
      if (activeEffect == DiceEffect.grow &&
          (mw.lastDx != 0.0 || mw.lastDy != 0.0) &&
          mw.currentRect.overlapsCircle(ball.x, ball.y, ball.radius + 0.005)) {
        final diff = ball.mass - mw.currentStrength;
        if (diff > config.growWallStrengthTolerance) {
          mw.undoLastStep();
          mw.growSpeedScale = 0.0;
          touchedMovingWallIds.add(mw.def.id);
        } else if (diff.abs() <= config.growWallStrengthTolerance) {
          mw.growSpeedScale = 0.35;
          touchedMovingWallIds.add(mw.def.id);
        }
      }
    }

    final inp = _readEffectiveInput();
    if (!inp.isZero) {
      final mag = inp.magnitude;
      if (mag > 0.05) {
        ball.facingX = inp.dx / mag;
        ball.facingY = inp.dy / mag;
      }
    }

    // Sticky attachment riding & pull-away/endpoint detachment.
    if (params.canAttachMovingWall && ball.attachedWallId != null) {
      final mw = movingWallStates[ball.attachedWallId];
      if (mw == null || mw.isPausedAtEndpoint || mw.isStoppedByPlate) {
        ball.attachedWallId = null;
        ball.attachCooldownTicks = config.stickyDetachCooldownTicks;
      } else {
        var shouldDetach = false;
        if (inp.magnitude >= config.stickyDetachInputThreshold) {
          final wx = ball.x - mw.currentRect.centerX;
          final wy = ball.y - mw.currentRect.centerY;
          final wLen = math.sqrt(wx * wx + wy * wy);
          if (wLen > 1e-6) {
            final nx = wx / wLen;
            final ny = wy / wLen;
            final dot = (inp.dx / inp.magnitude) * nx +
                (inp.dy / inp.magnitude) * ny;
            // Detach when pulling away or sliding perpendicularly, but stay attached
            // while actively pressing into the wall.
            if (dot > -0.2) {
              shouldDetach = true;
            }
          }
        }

        if (shouldDetach) {
          ball.attachedWallId = null;
          ball.attachCooldownTicks = config.stickyDetachCooldownTicks;
          ball.vx = inp.dx * params.maxSpeed * 0.65;
          ball.vy = inp.dy * params.maxSpeed * 0.65;
        } else {
          ball.x += mw.lastDx;
          ball.y += mw.lastDy;
          ball.vx = 0.0;
          ball.vy = 0.0;
          final solidsWithoutParent =
              _buildActiveSolids(excludeWallId: mw.def.id);
          final rideCol =
              CollisionSystem.resolve(ball, solidsWithoutParent, params);
          if (rideCol.hitCount > 0) {
            final allSolids = _buildActiveSolids();
            CollisionSystem.resolve(ball, allSolids, params);
            if (CollisionSystem.detectCrush(ball, allSolids, params)) {
              _crushedThisTick = true;
              return false;
            }
          }
          // Detach if static geometry forced the ball away from the wall.
          if (!mw.currentRect.overlapsCircle(ball.x, ball.y, ball.radius + 0.14)) {
            ball.attachedWallId = null;
            ball.attachCooldownTicks = config.stickyDetachCooldownTicks;
          }
          return false;
        }
      }
    }

    // Player input acceleration: base Speed 1..5 caps only the velocity added along the
    // player's held direction, preserving high speeds from arrows, Glide, or Bounce combos!
    if (!inp.isZero) {
      final mag = inp.magnitude;
      final uix = inp.dx / mag;
      final uiy = inp.dy / mag;
      final controlScale =
          ball.isBounceBoosted ? params.bounceAirControlFactor : 1.0;
      final addSpeed = mag * params.accel * controlScale * dt;
      final prevProj = ball.vx * uix + ball.vy * uiy;
      final nextVx = ball.vx + uix * addSpeed;
      final nextVy = ball.vy + uiy * addSpeed;
      final nextProj = nextVx * uix + nextVy * uiy;
      final projCap = math.max(prevProj, params.maxSpeed);
      if (nextProj > projCap) {
        final excess = nextProj - projCap;
        ball.vx = nextVx - uix * excess;
        ball.vy = nextVy - uiy * excess;
      } else {
        ball.vx = nextVx;
        ball.vy = nextVy;
      }
    }

    var ax = 0.0;
    var ay = 0.0;

    // Directional arrow tile forces (Sticky and Bounce-boosted ignore arrows;
    // Glide chains acceleration across consecutive arrow tiles).
    String? currentArrowId;
    if (!params.ignoresArrows) {
      for (final arrow in level.arrows) {
        if (!isObjectActiveInCurrentPhase(arrow.runAvailability)) continue;
        if (isTargetDisabled(arrow.id)) continue;
        if (!arrow.rect.containsPoint(ball.x, ball.y)) continue;
        currentArrowId = arrow.id;
        var f = arrow.force / ball.mass;
        if (params.chainsArrows) {
          if (ball.lastArrowId != arrow.id) {
            ball.lastArrowId = arrow.id;
            ball.arrowChainCount = math.min(ball.arrowChainCount + 1, 4);
          }
          final bonus = math.min(
            config.glideArrowChainMaxBonus,
            ball.arrowChainCount * config.glideArrowChainStep,
          );
          f += bonus;
        }
        final angRad = effectiveArrowAngle(arrow) * math.pi / 180.0;
        ax += math.cos(angRad) * f;
        ay += math.sin(angRad) * f;
      }
    }
    if (currentArrowId == null && !params.chainsArrows) {
      ball.lastArrowId = null;
      ball.arrowChainCount = 0;
    }

    ball.vx += ax * dt;
    ball.vy += ay * dt;

    final damp = math.exp(-params.friction * dt);
    ball.vx *= damp;
    ball.vy *= damp;

    // Allow nearly uncapped high-speed combos up to a numerical tunneling guard.
    final spd = ball.speed;
    if (spd > config.hardSpeedLimit && spd > 1e-9) {
      ball.vx *= config.hardSpeedLimit / spd;
      ball.vy *= config.hardSpeedLimit / spd;
    }

    ball.x += ball.vx * dt;
    ball.y += ball.vy * dt;

    final solids = _buildActiveSolids();
    final canTriggerBounce = params.isBouncy && ball.isBounceReady;
    final col = CollisionSystem.resolve(
      ball,
      solids,
      params,
      canTriggerBounce: canTriggerBounce,
      growStrengthTolerance: config.growWallStrengthTolerance,
    );
    if (CollisionSystem.detectCrush(ball, solids, params)) {
      _crushedThisTick = true;
      return triggeredBounce;
    }
    if (col.hitCount > 0) {
      totalCollisions += col.hitCount;
      lastCollisionTick = tick;
      lastCollisionX = col.lastHitX;
      lastCollisionY = col.lastHitY;
      lastCollisionNx = col.lastNormalX;
      lastCollisionNy = col.lastNormalY;
      lastCollisionKind = col.lastSolidKind;
      lastCollisionBounced = col.bounced;
    }

    if (col.bounced && canTriggerBounce) {
      // Celeste-inspired Wall-Redirect / Super tech: flicking away from the wall on
      // impact adds speed and steers part of the bounce vector into the chosen angle.
      final bnx = col.bounceNormalX ?? 0.0;
      final bny = col.bounceNormalY ?? 0.0;
      if (!inp.isZero &&
          inp.magnitude >= config.bounceTechInputThreshold &&
          (bnx != 0.0 || bny != 0.0)) {
        final mag = inp.magnitude;
        final ux = inp.dx / mag;
        final uy = inp.dy / mag;
        final awayDot = ux * bnx + uy * bny;
        if (awayDot >= config.bounceTechAwayDotThreshold) {
          final blend = config.bounceTechSteerBlend.clamp(0.0, 1.0);
          final rxRaw = bnx * (1.0 - blend) + ux * blend;
          final ryRaw = bny * (1.0 - blend) + uy * blend;
          final rLen = math.sqrt(rxRaw * rxRaw + ryRaw * ryRaw);
          if (rLen > 1e-6) {
            final newSpd = math.min(
              config.hardSpeedLimit,
              ball.speed + config.bounceTechBonusSpeed,
            );
            ball.vx = (rxRaw / rLen) * newSpd;
            ball.vy = (ryRaw / rLen) * newSpd;
          }
        }
      }

      ball.bounceBoostTicks = config.bounceBoostDurationTicks;
      final boostedParams = config.resolveForEffect(
        DiceEffect.bounce,
        isBounceBoosted: true,
      );
      ball.applyParams(boostedParams);
      triggeredBounce = true;
      onFeedback?.call('bounce');
    }

    for (final mwHit in col.movingWallHits) {
      touchedMovingWallIds.add(mwHit.wallId);
      final mwState = movingWallStates[mwHit.wallId];
      if (mwState == null) continue;

      if (params.canAttachMovingWall &&
          mwHit.attachable &&
          ball.attachCooldownTicks == 0 &&
          !mwState.isPausedAtEndpoint &&
          !mwState.isStoppedByPlate) {
        ball.attachedWallId = mwHit.wallId;
        ball.vx = 0.0;
        ball.vy = 0.0;
        break;
      }

      if (params.receivesMovingWallBoost &&
          ball.glideWallBoostCooldownTicks == 0) {
        final boostVx = mwHit.vx + mwHit.nx * config.glideWallBoostSpeed;
        final boostVy = mwHit.vy + mwHit.ny * config.glideWallBoostSpeed;
        ball.vx += boostVx;
        ball.vy += boostVy;
        final bSpd = ball.speed;
        if (bSpd > config.glideWallBoostCap && bSpd > 1e-9) {
          ball.vx *= config.glideWallBoostCap / bSpd;
          ball.vy *= config.glideWallBoostCap / bSpd;
        }
        ball.glideWallBoostCooldownTicks = 12;
      }
    }
    return triggeredBounce;
  }

  void _updateGrowWallResistance(Set<String> touchedMovingWallIds) {
    final isGrow = activeEffect == DiceEffect.grow;
    for (final entry in movingWallStates.entries) {
      final mw = entry.value;
      if (!isObjectActiveInCurrentPhase(mw.def.runAvailability) || !isGrow) {
        mw.growSpeedScale = 1.0;
        continue;
      }
      final maintainingContact = touchedMovingWallIds.contains(entry.key) ||
          mw.currentRect.overlapsCircle(ball.x, ball.y, ball.radius + 0.06);
      if (!maintainingContact) {
        mw.growSpeedScale = 1.0;
        continue;
      }
      final diff = ball.mass - mw.currentStrength;
      if (diff > config.growWallStrengthTolerance) {
        mw.growSpeedScale = 0.0; // Grow stronger -> stops wall
      } else if (diff.abs() <= config.growWallStrengthTolerance) {
        mw.growSpeedScale = 0.35; // Comparable -> slows wall
      } else {
        mw.growSpeedScale = 1.0; // Wall stronger -> pushes Grow
      }
    }
  }

  List<SolidRect> _buildActiveSolids({String? excludeWallId}) {
    final list = List<SolidRect>.from(_staticSolids);

    for (final d in level.doors) {
      if (!isObjectActiveInCurrentPhase(d.runAvailability)) continue;
      final state = doorStates[d.id]!;
      if (!state.isOpen) {
        list.add(
          SolidRect(
            id: d.id,
            kind: SolidKind.door,
            rect: d.rect,
            phaseCompatible: d.phaseCompatible,
            bouncy: false,
          ),
        );
      }
    }

    for (final mw in movingWallStates.values) {
      if (!isObjectActiveInCurrentPhase(mw.def.runAvailability)) continue;
      if (mw.def.id == excludeWallId) continue;
      list.add(
        SolidRect(
          id: mw.def.id,
          kind: SolidKind.movingWall,
          rect: mw.currentRect,
          vx: mw.vx,
          vy: mw.vy,
          strength: mw.currentStrength,
          attachable: mw.def.attachable,
          phaseCompatible: mw.def.phaseCompatible,
          bouncy: mw.def.bouncy,
        ),
      );
    }

    return list;
  }

  void _decrementTargetDisables(double dt) {
    if (_targetDisableRemainingSeconds.isNotEmpty) {
      final toRemove = <String>[];
      for (final entry in _targetDisableRemainingSeconds.entries) {
        final next = entry.value - dt;
        if (next <= 0.0) {
          toRemove.add(entry.key);
        } else {
          _targetDisableRemainingSeconds[entry.key] = next;
        }
      }
      for (final k in toRemove) {
        _targetDisableRemainingSeconds.remove(k);
      }
    }
    if (_timedArrowRotationRemainingSeconds.isNotEmpty) {
      final toRemove = <String>[];
      for (final entry in _timedArrowRotationRemainingSeconds.entries) {
        final next = entry.value - dt;
        if (next <= 0.0) {
          toRemove.add(entry.key);
        } else {
          _timedArrowRotationRemainingSeconds[entry.key] = next;
        }
      }
      for (final k in toRemove) {
        _timedArrowRotationRemainingSeconds.remove(k);
        _timedArrowRotations.remove(k);
      }
    }
    if (_triggerHighlightRemainingSeconds.isNotEmpty) {
      final toRemove = <String>[];
      for (final entry in _triggerHighlightRemainingSeconds.entries) {
        final next = entry.value - dt;
        if (next <= 0.0) {
          toRemove.add(entry.key);
        } else {
          _triggerHighlightRemainingSeconds[entry.key] = next;
        }
      }
      for (final k in toRemove) {
        _triggerHighlightRemainingSeconds.remove(k);
      }
    }
    for (final state in plateStates.values) {
      if (state.timedEffectRemainingSeconds > 0.0) {
        state.timedEffectRemainingSeconds =
            math.max(0.0, state.timedEffectRemainingSeconds - dt);
      }
    }
  }

  void _updatePlates({required bool recordEvents}) {
    final ghostSample =
        phase == RunPhase.run2Ghost ? ghostPlayer?.currentSample : null;
    final arrowIds = {for (final a in level.arrows) a.id};

    // Recompute whileHeld effects cleanly each tick so multi-plate overlap works.
    _heldDisabledTargets.clear();
    _heldArrowRotations.clear();
    for (final mw in movingWallStates.values) {
      mw.heldStop = false;
    }

    for (final plate in level.plates) {
      final state = plateStates[plate.id]!;
      if (!isObjectActiveInCurrentPhase(plate.runAvailability)) {
        state.pressedByPlayer = false;
        state.pressedByGhost = false;
        state.occupancySeconds = 0.0;
        state.isActivated = false;
        _prevPlayerPlatePress[plate.id] = false;
        _prevPlateActivated[plate.id] = false;
        continue;
      }
      final playerPressed =
          plate.rect.containsPoint(ball.x, ball.y) &&
          ball.mass >= plate.minWeight;

      var ghostPressed = false;
      if (ghostSample != null) {
        // Working rule (`01_Core_Gameplay.md`): Ghost has normal-ball mass (1.0).
        ghostPressed =
            plate.rect.containsPoint(ghostSample.x, ghostSample.y) &&
            ghostSample.mass >= plate.minWeight;
      }

      final wasPlayerPressed = _prevPlayerPlatePress[plate.id] ?? false;
      final wasActivated = _prevPlateActivated[plate.id] ?? false;
      final wasLatched = state.isLatched;
      state.pressedByPlayer = playerPressed;
      state.pressedByGhost = ghostPressed;

      if (state.isOccupied) {
        state.occupancySeconds += config.fixedDt;
      } else {
        state.occupancySeconds = 0.0;
      }
      state.isActivated = state.isOccupied &&
          state.occupancySeconds >= plate.activationDelaySeconds;

      if (plate.durationMode == PlateDurationMode.permanent &&
          state.isActivated) {
        state.isLatched = true;
      }

      if (plate.durationMode == PlateDurationMode.timed &&
          plate.effectDurationSeconds > 0.0) {
        if (state.isActivated) {
          if (plate.refreshWhileOccupied || !wasActivated) {
            state.timedEffectRemainingSeconds = math.max(
              state.timedEffectRemainingSeconds,
              plate.effectDurationSeconds,
            );
          }
        } else if (!state.isOccupied && plate.endOnRelease) {
          state.timedEffectRemainingSeconds = 0.0;
        }
      }

      if (playerPressed && !wasPlayerPressed) {
        _activateMultiTriggerHighlights(plate);
        onFeedback?.call('plate');
      }

      // Apply plate-linked target effects (close pit, rotate/disable arrow, disable tripwire/spike, stop moving wall).
      if (plate.linkedTargetIds.isNotEmpty) {
        final rotateArrows =
            plate.targetAction == PlateTargetAction.rotateArrow;

        switch (plate.durationMode) {
          case PlateDurationMode.whileHeld:
            if (state.isActivated) {
              for (final targetId in plate.linkedTargetIds) {
                if (rotateArrows && arrowIds.contains(targetId)) {
                  _heldArrowRotations[targetId] =
                      (_heldArrowRotations[targetId] ?? 0.0) +
                          plate.arrowRotationDelta;
                } else {
                  final mw = movingWallStates[targetId];
                  if (mw != null) {
                    mw.heldStop = true;
                  } else {
                    _heldDisabledTargets.add(targetId);
                  }
                }
              }
            }
          case PlateDurationMode.timed:
            if (state.isActivated && plate.effectDurationSeconds > 0.0) {
              final shouldApply = plate.refreshWhileOccupied || !wasActivated;
              if (shouldApply) {
                for (final targetId in plate.linkedTargetIds) {
                  if (rotateArrows && arrowIds.contains(targetId)) {
                    _timedArrowRotations[targetId] = plate.arrowRotationDelta;
                    _timedArrowRotationRemainingSeconds[targetId] = math.max(
                      _timedArrowRotationRemainingSeconds[targetId] ?? 0.0,
                      plate.effectDurationSeconds,
                    );
                  } else {
                    final mw = movingWallStates[targetId];
                    if (mw != null) {
                      mw.stopTimer =
                          math.max(mw.stopTimer, plate.effectDurationSeconds);
                    } else {
                      _targetDisableRemainingSeconds[targetId] = math.max(
                        _targetDisableRemainingSeconds[targetId] ?? 0.0,
                        plate.effectDurationSeconds,
                      );
                    }
                  }
                }
              }
            } else if (!state.isOccupied && plate.endOnRelease) {
              for (final targetId in plate.linkedTargetIds) {
                movingWallStates[targetId]?.stopTimer = 0.0;
                _targetDisableRemainingSeconds.remove(targetId);
                _timedArrowRotationRemainingSeconds.remove(targetId);
                _timedArrowRotations.remove(targetId);
              }
            }
          case PlateDurationMode.permanent:
            if (state.isLatched && !wasLatched) {
              for (final targetId in plate.linkedTargetIds) {
                if (rotateArrows && arrowIds.contains(targetId)) {
                  _permanentArrowRotations[targetId] =
                      (_permanentArrowRotations[targetId] ?? 0.0) +
                          plate.arrowRotationDelta;
                } else {
                  final mw = movingWallStates[targetId];
                  if (mw != null) {
                    mw.foreverStopped = true;
                  } else {
                    _permanentlyDisabledTargets.add(targetId);
                  }
                }
              }
            }
          case PlateDurationMode.semiPermanent:
            if (state.isActivated && !wasActivated) {
              for (final targetId in plate.linkedTargetIds) {
                if (rotateArrows && arrowIds.contains(targetId)) {
                  _permanentArrowRotations[targetId] =
                      (_permanentArrowRotations[targetId] ?? 0.0) +
                          plate.arrowRotationDelta;
                } else {
                  final mw = movingWallStates[targetId];
                  if (mw != null) {
                    mw.foreverStopped = !mw.foreverStopped;
                  } else if (!_permanentlyDisabledTargets.remove(targetId)) {
                    _permanentlyDisabledTargets.add(targetId);
                  }
                }
              }
            }
        }
      }

      if (recordEvents) {
        recorder.updatePlateOccupancy(
          tick: tick,
          plateId: plate.id,
          isPressed: playerPressed,
          wasPressed: wasPlayerPressed,
        );
        state.currentDwellSeconds = playerPressed
            ? state.currentDwellSeconds + config.fixedDt
            : 0.0;
        if (state.currentDwellSeconds > state.maxRecordedDwellSeconds) {
          state.maxRecordedDwellSeconds = state.currentDwellSeconds;
        }
      }
      _prevPlayerPlatePress[plate.id] = playerPressed;
      _prevPlateActivated[plate.id] = state.isActivated;
    }
  }

  /// Temporarily highlights sibling triggers (other plates and door tripwire sensors)
  /// when pressing [plate] and any connected door/target requires multiple triggers.
  void _activateMultiTriggerHighlights(PressurePlateDef plate) {
    const highlightDuration = 2.4;

    for (final door in level.doors) {
      if (!isObjectActiveInCurrentPhase(door.runAvailability)) continue;
      if (!door.linkedPlateIds.contains(plate.id)) continue;

      final linkedTripwires = level.tripwires.where(
        (tw) =>
            isObjectActiveInCurrentPhase(tw.runAvailability) &&
            tw.action == TripwireAction.openDoor &&
            tw.targetDoorId == door.id,
      );
      final totalTriggers = door.linkedPlateIds.length + linkedTripwires.length;
      if (totalTriggers < 2) continue;

      _triggerHighlightRemainingSeconds[door.id] = math.max(
        _triggerHighlightRemainingSeconds[door.id] ?? 0.0,
        highlightDuration,
      );
      for (final otherPid in door.linkedPlateIds) {
        if (otherPid == plate.id) continue;
        _triggerHighlightRemainingSeconds[otherPid] = math.max(
          _triggerHighlightRemainingSeconds[otherPid] ?? 0.0,
          highlightDuration,
        );
      }
      for (final tw in linkedTripwires) {
        _triggerHighlightRemainingSeconds[tw.id] = math.max(
          _triggerHighlightRemainingSeconds[tw.id] ?? 0.0,
          highlightDuration,
        );
      }
    }

    if (plate.linkedTargetIds.isNotEmpty) {
      final targetSet = plate.linkedTargetIds.toSet();
      for (final otherPlate in level.plates) {
        if (otherPlate.id == plate.id) continue;
        if (!isObjectActiveInCurrentPhase(otherPlate.runAvailability)) continue;
        if (otherPlate.linkedTargetIds.any(targetSet.contains)) {
          _triggerHighlightRemainingSeconds[otherPlate.id] = math.max(
            _triggerHighlightRemainingSeconds[otherPlate.id] ?? 0.0,
            highlightDuration,
          );
        }
      }
    }
  }

  void _updateDoors() {
    for (final d in level.doors) {
      final state = doorStates[d.id]!;
      if (!isObjectActiveInCurrentPhase(d.runAvailability)) {
        state.isOpen = true;
        continue;
      }
      var shouldBeOpen = false;
      if (phase == RunPhase.run1Recording && d.openInRun1) {
        shouldBeOpen = true;
      } else if (tick < state.openUntilTick) {
        shouldBeOpen = true;
      } else if (d.linkedPlateIds.isNotEmpty) {
        if (d.logicMode == PlateLogicMode.or) {
          shouldBeOpen = d.linkedPlateIds.any(
            (pid) => plateStates[pid]?.isPressed == true,
          );
        } else {
          shouldBeOpen = d.linkedPlateIds.every(
            (pid) => plateStates[pid]?.isPressed == true,
          );
        }
      }

      // Safety rule: do not close a door onto the player while they overlap it.
      if (!shouldBeOpen &&
          state.isOpen &&
          d.rect.overlapsCircle(ball.x, ball.y, ball.radius)) {
        shouldBeOpen = true;
      }
      state.isOpen = shouldBeOpen;
    }
  }

  bool _checkHazards() {
    if (_crushedThisTick) {
      _crushedThisTick = false;
      _handleHazardReset(
        HazardEvent(
          type: HazardEventType.wallCrush,
          message: 'Crushed by moving wall!',
          penaltySeconds:
              phase == RunPhase.run2Ghost ? config.crushPenaltySeconds : 0.0,
        ),
      );
      return true;
    }

    final params = config.resolveForEffect(
      activeEffect,
      isBounceBoosted: ball.isBounceBoosted,
    );

    // 1. Pits
    final pitImmune =
        (activeEffect == DiceEffect.sticky && ball.isAttached) ||
        (activeEffect == DiceEffect.bounce && ball.isBounceBoosted);
    if (!pitImmune) {
      for (final pit in level.pits) {
        if (!isObjectActiveInCurrentPhase(pit.runAvailability)) continue;
        if (isTargetDisabled(pit.id)) continue;
        if (activeEffect == DiceEffect.grow && pit.isGrowSafe) continue;
        if (!pit.rect.containsPoint(ball.x, ball.y)) continue;
        _handleHazardReset(
          HazardEvent(
            type: HazardEventType.pitFall,
            message: 'Fell into a pit!',
            penaltySeconds:
                phase == RunPhase.run2Ghost ? config.pitPenaltySeconds : 0.0,
          ),
        );
        return true;
      }
    }

    // 2. Spikes (stationary & moving-wall attached)
    for (final spike in level.spikes) {
      if (!isObjectActiveInCurrentPhase(spike.runAvailability)) continue;
      if (spike.isAttached) {
        final parent = movingWallStates[spike.parentWallId];
        if (parent != null &&
            !isObjectActiveInCurrentPhase(parent.def.runAvailability)) {
          continue;
        }
      }
      if (isTargetDisabled(spike.id)) continue;
      final r = resolveSpikeRect(spike);
      if (r.overlapsCircle(ball.x, ball.y, ball.radius)) {
        _handleHazardReset(
          HazardEvent(
            type: HazardEventType.spikeHit,
            message: 'Hit spike hazard!',
            penaltySeconds:
                phase == RunPhase.run2Ghost ? config.spikePenaltySeconds : 0.0,
          ),
        );
        return true;
      }
    }

    // 3. Tripwires (edge-triggered; Shrink is immune to all tripwires)
    final nowTripwires = <String>{};
    for (final tw in level.tripwires) {
      if (!isObjectActiveInCurrentPhase(tw.runAvailability)) continue;
      if (isTargetDisabled(tw.id)) continue;
      if (!tw.rect.overlapsCircle(ball.x, ball.y, ball.radius)) continue;
      if (params.immuneToTripwires) continue;
      nowTripwires.add(tw.id);
      if (_insideTripwires.contains(tw.id)) continue;

      if (tw.action == TripwireAction.reset) {
        _handleHazardReset(
          HazardEvent(
            type: HazardEventType.tripwireReset,
            message: 'Tripped laser sensor!',
            penaltySeconds:
                phase == RunPhase.run2Ghost ? config.tripwirePenaltySeconds : 0.0,
          ),
        );
        return true;
      } else if (tw.action == TripwireAction.openDoor) {
        final door = doorStates[tw.targetDoorId];
        if (door != null) {
          if (tw.openDuration > 0) {
            door.openUntilTick =
                tick + (tw.openDuration / config.fixedDt).round();
          } else {
            door.openUntilTick = 1 << 30;
          }
          _updateDoors();
          statusBanner = 'Sensor unlocked door ${tw.targetDoorId}!';
          statusBannerTimer = 1.8;
          onFeedback?.call('door');
        }
      }
    }
    _insideTripwires
      ..clear()
      ..addAll(nowTripwires);

    // 4. Ghost collision penalty in Run 2 (with spawn separation guard)
    if (phase == RunPhase.run2Ghost) {
      final gs = ghostPlayer?.currentSample;
      if (gs != null) {
        final dx = ball.x - gs.x;
        final dy = ball.y - gs.y;
        final dist = math.sqrt(dx * dx + dy * dy);
        final touchDist = ball.radius + gs.radius;
        if (dist > touchDist + 0.25) {
          _ghostSeparatedOnce = true;
        }
        final canCollide = _ghostSeparatedOnce || tick >= 90;
        final isTouching = canCollide && dist < touchDist;
        if (isTouching && !_wasTouchingGhost && _ghostTouchCooldownTicks <= 0) {
          ghostTouches++;
          penaltySeconds += config.ghostTouchPenaltySeconds;
          _ghostTouchCooldownTicks = 90; // 1.5s cooldown
          flashTimer = 0.25;
          statusBanner =
              'Touched Ghost! +${config.ghostTouchPenaltySeconds.toStringAsFixed(0)}s penalty';
          statusBannerTimer = 2.0;
          onFeedback?.call('ghost_touch');
        }
        _wasTouchingGhost = isTouching;
      }
    }

    return false;
  }

  void _handleHazardReset(HazardEvent event) {
    falls++;
    penaltySeconds += event.penaltySeconds;
    flashTimer = 0.35;
    statusBanner = event.penaltySeconds > 0
        ? '${event.message} (+${event.penaltySeconds.toStringAsFixed(0)}s)'
        : event.message;
    statusBannerTimer = 2.0;
    _restoreCheckpoint(_checkpointState);
    onFeedback?.call('hazard');
  }

  void _setActiveEffect(DiceEffect nextEffect) {
    if (_activeEffect == nextEffect) return;
    _activeEffect = nextEffect;
    if (nextEffect != DiceEffect.bounce) {
      ball.bounceBoostTicks = 0;
      ball.bounceCooldownTicks = 0;
    }
    if (nextEffect != DiceEffect.sticky) {
      ball.attachedWallId = null;
      ball.attachCooldownTicks = 0;
    }
    if (nextEffect != DiceEffect.glide) {
      ball.lastArrowId = null;
      ball.arrowChainCount = 0;
      ball.glideWallBoostCooldownTicks = 0;
    }
    final params = config.resolveForEffect(
      _activeEffect,
      isBounceBoosted: ball.isBounceBoosted,
    );
    ball.applyParams(params);
  }

  void _updateCheckpointsAndTriggers() {
    // Checkpoints
    final nowCp = <String>{};
    for (final cp in level.checkpoints) {
      if (!isObjectActiveInCurrentPhase(cp.runAvailability)) continue;
      if (!cp.rect.containsPoint(ball.x, ball.y)) continue;
      nowCp.add(cp.id);
      if (!_insideCheckpoints.contains(cp.id) && activeCheckpointId != cp.id) {
        activeCheckpointId = cp.id;
        _checkpointState = _captureCheckpoint(
          x: cp.rect.centerX,
          y: cp.rect.centerY,
          checkpointId: cp.id,
        );
        statusBanner = 'Checkpoint reached!';
        statusBannerTimer = 1.6;
        onFeedback?.call('checkpoint');
      }
    }
    _insideCheckpoints
      ..clear()
      ..addAll(nowCp);

    // Run 2 Placed & Authored Dice Tiles (only real ball activates; ghost is unaffected).
    if (phase == RunPhase.run2Ghost) {
      final nowDice = <String>{};
      for (final tile in _run1SavedPlacements) {
        if (!tile.overlapsCircle(ball.x, ball.y, ball.radius)) continue;
        nowDice.add(tile.id);
        if (_insidePlacedDiceIds.contains(tile.id)) continue;
        if (tile.triggerOnce && _consumedPlacedDiceIds.contains(tile.id)) {
          continue;
        }
        _consumedPlacedDiceIds.add(tile.id);
        _setActiveEffect(tile.effect);
        statusBanner = 'Dice shifted: ${tile.effect.displayName}!';
        statusBannerTimer = 2.0;
        onFeedback?.call('dice');
      }
      _insidePlacedDiceIds
        ..clear()
        ..addAll(nowDice);

      final nowAuthored = <String>{};
      for (final tile in level.diceTiles) {
        if (!isObjectActiveInCurrentPhase(tile.runAvailability)) continue;
        if (!tile.rect.overlapsCircle(ball.x, ball.y, ball.radius)) continue;
        nowAuthored.add(tile.id);
        if (_insideAuthoredDiceIds.contains(tile.id)) continue;
        if (tile.triggerOnce && _consumedAuthoredDiceIds.contains(tile.id)) {
          continue;
        }
        _consumedAuthoredDiceIds.add(tile.id);
        _setActiveEffect(tile.effect);
        statusBanner = 'Dice shifted: ${tile.effect.displayName}!';
        statusBannerTimer = 2.0;
        onFeedback?.call('dice');
      }
      _insideAuthoredDiceIds
        ..clear()
        ..addAll(nowAuthored);
    }
  }

  void _checkExit() {
    if (!level.exitRect.containsPoint(ball.x, ball.y)) return;

    if (phase == RunPhase.run1Recording) {
      run1Timeline = recorder.buildTimeline(placedDiceTiles: _placedDiceTiles);
      _run1SavedPlacements = List.unmodifiable(_placedDiceTiles);
      phase = RunPhase.run1Summary;
      status = PlayStatus.run1CompletePrompt;
      onFeedback?.call('exit');
    } else if (phase == RunPhase.run2Ghost) {
      phase = RunPhase.completed;
      status = PlayStatus.levelComplete;
      onFeedback?.call('victory');
    }
  }
}
