import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'game_state.dart';
import 'input/input_controller.dart';
import 'maze/level_definition.dart';
import 'mechanics/checkpoint.dart';
import 'mechanics/dice_effect.dart';
import 'mechanics/door.dart';
import 'mechanics/hazard.dart';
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
        diceSequence = DiceSequence(level.diceSequence),
        recorder = RouteRecorder(fixedDt: config.fixedDt) {
    _initRuntimeStructures();
    startRun1();
  }

  final LevelDefinition level;
  final MovementConfig config;
  InputController? _inputController;
  final FeedbackCallback? onFeedback;

  final Ball ball;
  final DiceSequence diceSequence;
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

  double flashTimer = 0.0;
  String? statusBanner;
  double statusBannerTimer = 0.0;
  String? activeCheckpointId;

  late CheckpointState _checkpointState;

  late List<SolidRect> _staticSolids;
  final Map<String, PressurePlateState> plateStates = {};
  final Map<String, DoorState> doorStates = {};

  final Set<String> _consumedTriggers = {};
  final Set<String> _insideTriggers = {};
  final Set<String> _insideTripwires = {};
  final Set<String> _insideCheckpoints = {};
  final Map<String, bool> _prevPlayerPlatePress = {};

  int _lastTimedAdvanceTick = 0;
  int _ghostTouchCooldownTicks = 0;
  bool _ghostSeparatedOnce = false;
  bool _wasTouchingGhost = false;
  DiceEffect? _fixedTriggerEffect;

  /// Optional external override input (e.g. keyboard WASD for desktop testing).
  InputVector keyboardOverride = InputVector.zero;

  void setInputController(InputController? controller) {
    _inputController = controller;
  }

  double get simulationTimeSeconds => tick * config.fixedDt;
  DiceEffect get activeEffect {
    if (phase != RunPhase.run2Ghost) return DiceEffect.none;
    return _fixedTriggerEffect ?? diceSequence.current;
  }

  DiceEffect? get nextEffect =>
      phase == RunPhase.run2Ghost ? diceSequence.nextEffect : null;

  List<PressurePlateState> get insufficientDwellPlates {
    final timeline = run1Timeline;
    if (timeline == null) return const [];
    return plateStates.values.where((p) {
      if (p.def.requiredDwellSeconds <= 0) return false;
      final recorded = timeline.plateMaxDwellSeconds[p.def.id] ?? 0.0;
      return recorded < p.def.requiredDwellSeconds;
    }).toList();
  }

  void _initRuntimeStructures() {
    const pad = 12.0;
    final w = level.width.toDouble();
    final h = level.height.toDouble();
    _staticSolids = [
      for (final wall in level.walls)
        SolidRect(
          id: wall.id,
          kind: wall.isBarrier ? SolidKind.barrier : SolidKind.wall,
          rect: wall.rect,
          phaseCompatible: wall.phaseCompatible,
          bouncy: wall.bouncy,
        ),
      // Map perimeter bounds.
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

    plateStates.clear();
    for (final p in level.plates) {
      plateStates[p.id] = PressurePlateState(p);
    }

    doorStates.clear();
    for (final d in level.doors) {
      doorStates[d.id] = DoorState(d);
    }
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
    flashTimer = 0.0;
    statusBanner = 'RUN 1: Record your path & hold plates!';
    statusBannerTimer = 2.8;
    activeCheckpointId = null;
    ghostPlayer = null;
    run1Timeline = null;

    recorder.clear();
    diceSequence.reset();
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
    final timeline = run1Timeline ?? recorder.buildTimeline();
    run1Timeline = timeline;
    ghostPlayer = GhostPlayer(timeline);

    phase = RunPhase.run2Ghost;
    status = PlayStatus.playing;
    tick = 0;
    _accumulator = 0.0;
    run2TimeSeconds = 0.0;
    _lastTimedAdvanceTick = 0;
    _ghostTouchCooldownTicks = 0;
    _ghostSeparatedOnce = false;
    _wasTouchingGhost = false;
    activeCheckpointId = null;

    diceSequence.reset();
    _resetTransientState();

    final params = config.resolveForEffect(activeEffect);
    ball.reset(level.spawnRect.centerX, level.spawnRect.centerY, params);

    _checkpointState = _captureCheckpoint(
      x: ball.x,
      y: ball.y,
      checkpointId: null,
    );
    _updatePlates(recordEvents: false);
    _updateDoors();

    statusBanner = activeEffect != DiceEffect.none
        ? 'RUN 2: Ghost active! Dice: ${activeEffect.displayName}'
        : 'RUN 2: Cooperate with your Ghost!';
    statusBannerTimer = 2.8;
    notifyListeners();
  }

  void _resetTransientState() {
    _consumedTriggers.clear();
    _insideTriggers.clear();
    _insideTripwires.clear();
    _insideCheckpoints.clear();
    _prevPlayerPlatePress.clear();
    _fixedTriggerEffect = null;
    for (final p in plateStates.values) {
      p.reset();
    }
    for (final d in doorStates.values) {
      d.reset();
    }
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
      diceSequenceIndex: diceSequence.index,
      consumedTriggerIds: Set<String>.from(_consumedTriggers),
      doorOpenUntilTicks: timers,
      ghostTick: ghostPlayer?.currentTick ?? 0,
      lastTimedAdvanceTick: _lastTimedAdvanceTick,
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
    diceSequence.index = cp.diceSequenceIndex;
    _fixedTriggerEffect =
        cp.activeEffect != diceSequence.current ? cp.activeEffect : null;
    _lastTimedAdvanceTick = cp.lastTimedAdvanceTick;
    _consumedTriggers
      ..clear()
      ..addAll(cp.consumedTriggerIds);

    for (final d in doorStates.values) {
      d.openUntilTick = cp.doorOpenUntilTicks[d.def.id] ?? 0;
    }

    ghostPlayer?.setTick(cp.ghostTick);
    _wasTouchingGhost = false;
    _ghostTouchCooldownTicks = 30;

    final params = config.resolveForEffect(activeEffect);
    ball.reset(cp.x, cp.y, params);
    ball.vx = cp.vx;
    ball.vy = cp.vy;

    _insideCheckpoints
      ..clear()
      ..addAll(
        level.checkpoints
            .where((c) => c.rect.containsPoint(ball.x, ball.y))
            .map((c) => c.id),
      );
    _insideTriggers
      ..clear()
      ..addAll(
        level.diceTriggers
            .where((t) => t.rect.containsPoint(ball.x, ball.y))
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

    final subCount = math.max(1, config.substeps);
    final subDt = config.fixedDt / subCount;
    final baseTime = tick * config.fixedDt;

    for (var i = 0; i < subCount; i++) {
      _physicsSubstep(subDt, baseTime + (i + 1) * subDt);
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
      _checkTimedDiceAdvance();
    }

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

  void _physicsSubstep(double dt, double simTime) {
    final params = config.resolveForEffect(activeEffect);
    ball.applyParams(params);

    final inp = _readEffectiveInput();
    var ax = inp.dx * params.accel;
    var ay = inp.dy * params.accel;

    if (!inp.isZero) {
      final mag = inp.magnitude;
      if (mag > 0.05) {
        ball.facingX = inp.dx / mag;
        ball.facingY = inp.dy / mag;
      }
    }

    // Apply directional arrow tile forces (force / mass).
    for (final arrow in level.arrows) {
      if (arrow.rect.containsPoint(ball.x, ball.y)) {
        final f = arrow.force / ball.mass;
        ax += arrow.dirX * f;
        ay += arrow.dirY * f;
      }
    }

    ball.vx += ax * dt;
    ball.vy += ay * dt;

    final damp = math.exp(-params.friction * dt);
    ball.vx *= damp;
    ball.vy *= damp;

    final effectiveMaxSpeed =
        params.maxSpeed * (ball.boostTimer > 0 ? ball.boostMult : 1.0);
    final spd = ball.speed;
    if (spd > effectiveMaxSpeed && spd > 1e-9) {
      ball.vx *= effectiveMaxSpeed / spd;
      ball.vy *= effectiveMaxSpeed / spd;
    }

    ball.x += ball.vx * dt;
    ball.y += ball.vy * dt;

    final solids = _buildActiveSolids(simTime);
    final col = CollisionSystem.resolve(ball, solids, params);
    if (col.bounced) {
      onFeedback?.call('bounce');
    }

    if (ball.boostTimer > 0) {
      ball.boostTimer = math.max(0.0, ball.boostTimer - dt);
    }
  }

  List<SolidRect> _buildActiveSolids(double simTime) {
    final list = List<SolidRect>.from(_staticSolids);

    for (final d in level.doors) {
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

    for (final mw in level.movingWalls) {
      final r = mw.rectAtTime(simTime);
      final v = mw.velocityAtTime(simTime);
      list.add(
        SolidRect(
          id: mw.id,
          kind: SolidKind.movingWall,
          rect: r,
          vx: v.vx,
          vy: v.vy,
          phaseCompatible: mw.phaseCompatible,
          bouncy: mw.bouncy,
        ),
      );
    }

    return list;
  }

  void _updatePlates({required bool recordEvents}) {
    final ghostSample =
        phase == RunPhase.run2Ghost ? ghostPlayer?.currentSample : null;

    for (final plate in level.plates) {
      final state = plateStates[plate.id]!;
      final playerPressed =
          plate.rect.containsPoint(ball.x, ball.y) &&
          ball.mass >= plate.minWeight;

      var ghostPressed = false;
      if (ghostSample != null) {
        // Ghost carries standard mass from Run 1 (1.0).
        ghostPressed =
            plate.rect.containsPoint(ghostSample.x, ghostSample.y) &&
            ghostSample.mass >= plate.minWeight;
      }

      final wasPlayerPressed = _prevPlayerPlatePress[plate.id] ?? false;
      state.pressedByPlayer = playerPressed;
      state.pressedByGhost = ghostPressed;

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
    }
  }

  void _updateDoors() {
    for (final d in level.doors) {
      final state = doorStates[d.id]!;
      var shouldBeOpen = false;
      if (phase == RunPhase.run1Recording && d.openInRun1) {
        shouldBeOpen = true;
      } else if (tick < state.openUntilTick) {
        shouldBeOpen = true;
      } else if (d.linkedPlateIds.isNotEmpty) {
        shouldBeOpen = d.linkedPlateIds.every(
          (pid) => plateStates[pid]?.isPressed == true,
        );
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
    // 1. Pits
    for (final pit in level.pits) {
      if (!pit.rect.containsPoint(ball.x, ball.y)) continue;
      if (pit.crossSpeed > 0 && ball.speed >= pit.crossSpeed) continue;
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

    // 2. Tripwires (edge-triggered)
    final nowTripwires = <String>{};
    for (final tw in level.tripwires) {
      if (!tw.rect.overlapsCircle(ball.x, ball.y, ball.radius)) continue;
      if (tw.lowSensor && activeEffect == DiceEffect.shrink) continue;
      nowTripwires.add(tw.id);
      if (_insideTripwires.contains(tw.id)) continue;

      if (tw.action == TripwireAction.reset) {
        _handleHazardReset(
          HazardEvent(
            type: HazardEventType.tripwireReset,
            message: 'Tripped laser sensor!',
            penaltySeconds:
                phase == RunPhase.run2Ghost ? config.pitPenaltySeconds : 0.0,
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

    // 3. Ghost collision penalty in Run 2 (with spawn separation guard)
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

  void _checkTimedDiceAdvance() {
    final interval = level.diceSequence.timedIntervalSeconds;
    if (interval <= 0 || level.diceSequence.effects.isEmpty) return;
    final intervalTicks = math.max(1, (interval / config.fixedDt).round());
    if (tick - _lastTimedAdvanceTick >= intervalTicks) {
      _lastTimedAdvanceTick = tick;
      _fixedTriggerEffect = null;
      final next = diceSequence.advance();
      if (next != null) {
        statusBanner = 'Dice shifted: ${next.displayName}!';
        statusBannerTimer = 1.8;
        onFeedback?.call('dice');
      }
    }
  }

  void _updateCheckpointsAndTriggers() {
    // Checkpoints
    final nowCp = <String>{};
    for (final cp in level.checkpoints) {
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

    // Dice Triggers (Run 2 only)
    final nowTrig = <String>{};
    for (final tr in level.diceTriggers) {
      if (!tr.rect.overlapsCircle(ball.x, ball.y, ball.radius)) continue;
      nowTrig.add(tr.id);
      if (_insideTriggers.contains(tr.id)) continue;
      if (tr.once && _consumedTriggers.contains(tr.id)) continue;
      if (phase != RunPhase.run2Ghost) continue;

      _consumedTriggers.add(tr.id);
      if (tr.mode == DiceTriggerMode.fixed) {
        _fixedTriggerEffect = tr.fixedEffect;
        statusBanner = 'Dice rolled: ${tr.fixedEffect.displayName}!';
      } else {
        _fixedTriggerEffect = null;
        final eff = diceSequence.advance();
        if (eff != null) {
          statusBanner = 'Dice rolled: ${eff.displayName}!';
        }
      }
      statusBannerTimer = 2.0;
      onFeedback?.call('dice');
    }
    _insideTriggers
      ..clear()
      ..addAll(nowTrig);
  }

  void _checkExit() {
    if (!level.exitRect.containsPoint(ball.x, ball.y)) return;

    if (phase == RunPhase.run1Recording) {
      run1Timeline = recorder.buildTimeline();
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
