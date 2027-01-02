import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../config/app_config.dart';
import '../data/level_catalog.dart';
import '../game/game_controller.dart';
import '../game/game_loop.dart';
import '../game/game_renderer.dart';
import '../game/game_state.dart';
import '../game/sprite_atlas.dart';
import '../game/input/input_controller.dart';
import '../game/input/joystick_input.dart';
import '../game/input/tilt_input.dart';
import '../game/maze/level_definition.dart';
import '../game/mechanics/dice_effect.dart';
import '../models/player_settings.dart';
import '../models/run_result.dart';
import '../providers/app_state_provider.dart';
import '../services/audio_manager.dart';
import '../utils/app_logger.dart';
import '../widgets/pixel_dice_widget.dart';
import '../widgets/virtual_joystick.dart';
import 'calibration_screen.dart';

/// Main gameplay screen hosting the fixed-step [GameLoop], [GameRenderer], and compact HUD.
class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.launchArgs,
  });

  final GameLaunchArgs launchArgs;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  GameController? _controller;
  GameLoop? _loop;
  SpriteAtlas? _spriteAtlas;
  late final AudioManager _audio;
  late final TiltInput _tiltInput;
  late final JoystickInput _joystickInput;
  final FocusNode _keyboardFocus = FocusNode();
  final Set<LogicalKeyboardKey> _pressedKeys = {};
  final GameCamera _camera = GameCamera();
  final Map<int, Offset> _touchPointers = {};
  Offset? _pinchLastMid;
  double? _pinchLastDist;
  Size _viewportSize = Size.zero;

  bool _hintDismissed = false;
  bool _navigatedToResults = false;
  bool _showCollisionDebug = false;
  bool _showStatsDebug = false;
  bool _pauseRecentered = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final provider = context.read<AppStateProvider>();
    _audio = provider.audio;
    final settings = provider.settings;
    _tiltInput = TiltInput(
      sensitivity: settings.tiltSensitivity,
      deadZone: settings.tiltDeadZone,
    )..setNeutralOffset(widget.launchArgs.neutralX, widget.launchArgs.neutralY);
    _joystickInput = JoystickInput();

    if (settings.controlMode == ControlMode.tilt) {
      _tiltInput.start();
    }

    _initLevel();
  }

  Future<void> _initLevel() async {
    try {
      final level = widget.launchArgs.customLevel ??
          await LevelCatalog.loadLevel(widget.launchArgs.entry);
      if (!mounted) return;

      final appState = context.read<AppStateProvider>();

      // Load PNG sprites asynchronously (with custom sprite overrides) without delaying chamber startup.
      SpriteAtlas.loadAll(
        customPaths: appState.customSprites.effectiveOverrides,
      ).then((atlas) {
        if (!mounted) {
          atlas.dispose();
          return;
        }
        setState(() {
          _spriteAtlas?.dispose();
          _spriteAtlas = atlas;
        });
      });

      final settings = appState.settings;
      final InputController activeInput =
          settings.controlMode == ControlMode.tilt
              ? _tiltInput
              : _joystickInput;
      final controller = GameController(
        level: level,
        inputController: activeInput,
        onFeedback: _handleFeedback,
      );
      final savedRun1 = widget.launchArgs.initialRun1Timeline;
      if (savedRun1 != null) {
        controller.startRun2FromSavedTimeline(
          timeline: savedRun1,
          run1TimeSeconds: widget.launchArgs.initialRun1TimeSeconds,
          run1Falls: widget.launchArgs.initialRun1Falls,
          run1Rewinds: widget.launchArgs.initialRun1Rewinds,
        );
      }
      controller.addListener(_onControllerChanged);
      _syncGameAudio(controller);

      final loop = GameLoop(
        vsync: this,
        onUpdate: (dt) => controller.update(dt),
      );
      loop.start();

      setState(() {
        _controller = controller;
        _loop = loop;
      });
    } catch (err) {
      AppLogger.error('GameScreen', 'Failed to load chamber: $err');
      if (!mounted) return;
      setState(() {
        _loadError = 'Failed to load chamber: $err';
      });
    }
  }

  void _handleFeedback(String eventKind) {
    if (!mounted) return;
    final s = context.read<AppStateProvider>().settings;
    if (s.vibrationEnabled) {
      switch (eventKind) {
        case 'hazard':
        case 'ghost_touch':
          HapticFeedback.heavyImpact();
        case 'dice':
        case 'checkpoint':
        case 'victory':
          HapticFeedback.mediumImpact();
        case 'bounce':
        case 'door':
        case 'rewind':
          HapticFeedback.lightImpact();
      }
    }
    _audio.playSfx(eventKind);
  }

  void _syncGameAudio(GameController ctrl) {
    final track = switch (ctrl.phase) {
      RunPhase.completed => BgmTrack.none,
      RunPhase.run2Ghost => BgmTrack.run2,
      RunPhase.run1Recording || RunPhase.run1Summary => BgmTrack.run1,
    };
    final ducked = ctrl.status == PlayStatus.paused ||
        ctrl.status == PlayStatus.run1CompletePrompt;
    _audio.setBgmTrack(track);
    _audio.setGamePaused(ducked);
  }

  void _onControllerChanged() {
    final ctrl = _controller;
    if (ctrl == null || !mounted) return;
    _syncGameAudio(ctrl);

    if (ctrl.status == PlayStatus.paused ||
        ctrl.status == PlayStatus.run1CompletePrompt) {
      _loop?.pause();
    } else if (ctrl.status == PlayStatus.playing && (_loop?.isPaused ?? false)) {
      _loop?.resume();
    } else if (ctrl.status == PlayStatus.levelComplete && !_navigatedToResults) {
      _navigatedToResults = true;
      _loop?.stop();
      _completeLevel(ctrl);
    }
  }

  Future<void> _completeLevel(GameController ctrl) async {
    if (widget.launchArgs.isPlaytest) {
      if (!mounted) return;
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.results,
        arguments: RunResult(
          levelId: ctrl.level.id,
          levelOrder: ctrl.level.order,
          levelName: ctrl.level.name,
          run1TimeSeconds: ctrl.run1TimeSeconds,
          run2TimeSeconds: ctrl.run2TimeSeconds,
          penaltySeconds: ctrl.penaltySeconds,
          falls: ctrl.falls,
          rewinds: ctrl.rewinds,
          ghostTouches: ctrl.ghostTouches,
          isNewRecord: false,
          isPlaytest: true,
          customLevel: widget.launchArgs.customLevel ?? ctrl.level,
          run1Timeline: ctrl.run1Timeline,
          run1Falls: ctrl.run1EndFalls,
          run1Rewinds: ctrl.run1EndRewinds,
          neutralX: _tiltInput.neutralX,
          neutralY: _tiltInput.neutralY,
        ),
      );
      return;
    }

    final provider = context.read<AppStateProvider>();
    final result = await provider.recordLevelCompletion(
      levelId: ctrl.level.id,
      levelOrder: ctrl.level.order,
      levelName: ctrl.level.name,
      run1TimeSeconds: ctrl.run1TimeSeconds,
      run2TimeSeconds: ctrl.run2TimeSeconds,
      penaltySeconds: ctrl.penaltySeconds,
      falls: ctrl.falls,
      rewinds: ctrl.rewinds,
      ghostTouches: ctrl.ghostTouches,
    );
    if (!mounted) return;
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.results,
      arguments: result.withReplayContext(
        run1Timeline: ctrl.run1Timeline,
        run1Falls: ctrl.run1EndFalls,
        run1Rewinds: ctrl.run1EndRewinds,
        neutralX: _tiltInput.neutralX,
        neutralY: _tiltInput.neutralY,
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _controller?.pauseGame();
    }
  }

  void _syncKeyboardOverride() {
    final ctrl = _controller;
    if (ctrl == null) return;
    var dx = 0.0;
    var dy = 0.0;
    if (_pressedKeys.contains(LogicalKeyboardKey.keyA) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowLeft)) {
      dx -= 1.0;
    }
    if (_pressedKeys.contains(LogicalKeyboardKey.keyD) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowRight)) {
      dx += 1.0;
    }
    if (_pressedKeys.contains(LogicalKeyboardKey.keyW) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowUp)) {
      dy -= 1.0;
    }
    if (_pressedKeys.contains(LogicalKeyboardKey.keyS) ||
        _pressedKeys.contains(LogicalKeyboardKey.arrowDown)) {
      dy += 1.0;
    }
    ctrl.keyboardOverride = InputVector(dx, dy);
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    final key = event.logicalKey;
    if (event is KeyDownEvent) {
      if (key == LogicalKeyboardKey.keyN && widget.launchArgs.isPlaytest) {
        _controller?.stepSingleFrame();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyR) {
        _controller?.rewindToCheckpoint();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyP ||
          key == LogicalKeyboardKey.escape) {
        final c = _controller;
        if (c != null) {
          if (c.status == PlayStatus.paused) {
            c.resumeGame();
          } else if (c.status == PlayStatus.playing) {
            c.pauseGame();
          }
        }
        return KeyEventResult.handled;
      }
      _pressedKeys.add(key);
      _syncKeyboardOverride();
    } else if (event is KeyUpEvent) {
      _pressedKeys.remove(key);
      _syncKeyboardOverride();
    }
    return KeyEventResult.ignored;
  }

  Future<void> _switchControlMode(ControlMode nextMode) async {
    final provider = context.read<AppStateProvider>();
    await provider.updateSettings(
      provider.settings.copyWith(controlMode: nextMode),
    );
    if (nextMode == ControlMode.tilt) {
      _tiltInput.start();
      _controller?.setInputController(_tiltInput);
    } else {
      _joystickInput.reset();
      _controller?.setInputController(_joystickInput);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _audio.setGamePaused(false);
    _loop?.dispose();
    _spriteAtlas?.dispose();
    _controller?.removeListener(_onControllerChanged);
    _controller?.dispose();
    _tiltInput.dispose();
    _joystickInput.dispose();
    _camera.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _onStagePointerDown(PointerDownEvent event) {
    _touchPointers[event.pointer] = event.localPosition;
    if (_touchPointers.length >= 2) {
      final pts = _touchPointers.values.take(2).toList();
      _pinchLastMid = (pts[0] + pts[1]) / 2.0;
      _pinchLastDist = math.max(12.0, (pts[1] - pts[0]).distance);
    }
  }

  void _onStagePointerMove(PointerMoveEvent event, LevelDefinition level) {
    if (!_touchPointers.containsKey(event.pointer)) return;
    _touchPointers[event.pointer] = event.localPosition;
    if (_touchPointers.length >= 2 &&
        _pinchLastMid != null &&
        _pinchLastDist != null &&
        _viewportSize.width > 0 &&
        _viewportSize.height > 0) {
      final pts = _touchPointers.values.take(2).toList();
      final mid = (pts[0] + pts[1]) / 2.0;
      final dist = math.max(12.0, (pts[1] - pts[0]).distance);
      final scaleFactor = dist / _pinchLastDist!;
      final panDelta = mid - _pinchLastMid!;
      _camera.applyPinchAndPan(
        viewportSize: _viewportSize,
        level: level,
        scaleFactor: scaleFactor,
        panDeltaScreen: panDelta,
      );
      _pinchLastMid = mid;
      _pinchLastDist = dist;
    }
  }

  void _onStagePointerUpOrCancel(int pointerId) {
    _touchPointers.remove(pointerId);
    if (_touchPointers.length < 2) {
      _pinchLastMid = null;
      _pinchLastDist = null;
    } else {
      final pts = _touchPointers.values.take(2).toList();
      _pinchLastMid = (pts[0] + pts[1]) / 2.0;
      _pinchLastDist = math.max(12.0, (pts[1] - pts[0]).distance);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppStateProvider>().settings;
    _tiltInput.sensitivity = settings.tiltSensitivity;
    _tiltInput.deadZone = settings.tiltDeadZone;

    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: PixelPanel(
              borderColor: AppTheme.redAccent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_loadError!, style: const TextStyle(color: AppTheme.redAccent)),
                  const SizedBox(height: 14),
                  PixelButton(
                    label: 'BACK',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final ctrl = _controller;
    if (ctrl == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (ctrl.status == PlayStatus.playing) {
          ctrl.pauseGame();
        } else if (ctrl.status == PlayStatus.paused) {
          ctrl.resumeGame();
        }
      },
      child: Focus(
        focusNode: _keyboardFocus,
        autofocus: true,
        onKeyEvent: _onKeyEvent,
        child: Scaffold(
          body: SafeArea(
            child: AnimatedBuilder(
              animation: Listenable.merge([ctrl, _tiltInput, _camera]),
              builder: (context, _) {
                final isRun2 = ctrl.phase == RunPhase.run2Ghost;
                final totalShownTime =
                    (isRun2 ? ctrl.run2TimeSeconds : ctrl.run1TimeSeconds) +
                        ctrl.penaltySeconds;

                return Stack(
                  children: [
                    Column(
                      children: [
                        _buildTopHud(ctrl, isRun2, totalShownTime),
                        if (widget.launchArgs.isPlaytest)
                          _buildPlaytestBar(ctrl, isRun2),
                        if (!_hintDismissed)
                          _buildInteractiveGuideBanner(ctrl, isRun2, settings),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: LayoutBuilder(
                                    builder: (context, constraints) {
                                      _viewportSize = constraints.biggest;
                                      return GestureDetector(
                                        onDoubleTap: _camera.isZoomed
                                            ? _camera.reset
                                            : null,
                                        child: Listener(
                                          onPointerDown: _onStagePointerDown,
                                          onPointerMove: (ev) =>
                                              _onStagePointerMove(
                                                ev,
                                                ctrl.level,
                                              ),
                                          onPointerUp: (ev) =>
                                              _onStagePointerUpOrCancel(
                                                ev.pointer,
                                              ),
                                          onPointerCancel: (ev) =>
                                              _onStagePointerUpOrCancel(
                                                ev.pointer,
                                              ),
                                          onPointerSignal: (signal) {
                                            if (signal is PointerScrollEvent &&
                                                _viewportSize.width > 0) {
                                              final factor =
                                                  signal.scrollDelta.dy < 0
                                                      ? 1.14
                                                      : (1.0 / 1.14);
                                              _camera.applyPinchAndPan(
                                                viewportSize: _viewportSize,
                                                level: ctrl.level,
                                                scaleFactor: factor,
                                                panDeltaScreen: Offset.zero,
                                              );
                                            }
                                          },
                                          child: CustomPaint(
                                            painter: GameRenderer(
                                              controller: ctrl,
                                              camera: _camera,
                                              sprites: _spriteAtlas,
                                              showCollisionDebug:
                                                  _showCollisionDebug,
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                                if (_camera.isZoomed)
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (_camera.hasManualPan) ...[
                                          InkWell(
                                            onTap: _camera.centerOnBall,
                                            child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 7,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: AppTheme.bgDark
                                                    .withValues(alpha: 0.9),
                                                border: Border.all(
                                                  color: AppTheme.greenAccent,
                                                  width: 1.3,
                                                ),
                                              ),
                                              child: const Text(
                                                'FOLLOW',
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.greenAccent,
                                                ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        InkWell(
                                          onTap: _camera.reset,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppTheme.bgDark
                                                  .withValues(alpha: 0.9),
                                              border: Border.all(
                                                color: AppTheme.cyanAccent,
                                                width: 1.3,
                                              ),
                                            ),
                                            child: Text(
                                              '${_camera.zoom.toStringAsFixed(1)}x • RESET',
                                              style: const TextStyle(
                                                fontFamily: 'monospace',
                                                fontSize: 10,
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.cyanAccent,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (widget.launchArgs.isPlaytest && _showStatsDebug)
                                  Positioned(
                                    left: 8,
                                    bottom: 8,
                                    child: IgnorePointer(
                                      child: _buildDebugOverlay(ctrl, isRun2),
                                    ),
                                  ),
                                if (ctrl.statusBanner != null)
                                  Positioned(
                                    top: 8,
                                    left: 16,
                                    right: 16,
                                    child: Center(
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppTheme.bgDark.withValues(alpha: 0.9),
                                          border: Border.all(
                                            color: AppTheme.amberAccent,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: Text(
                                          ctrl.statusBanner!,
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.amberAccent,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        _buildBottomControls(ctrl, settings),
                      ],
                    ),
                    if (ctrl.status == PlayStatus.paused)
                      _buildPauseOverlay(ctrl, settings),
                    if (ctrl.status == PlayStatus.run1CompletePrompt)
                      _buildRun1CompleteOverlay(ctrl),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTopHud(GameController ctrl, bool isRun2, double shownSeconds) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: const BoxDecoration(
        color: AppTheme.panelDark,
        border: Border(
          bottom: BorderSide(color: AppTheme.panelBorder, width: 2),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  color: (isRun2 ? AppTheme.amberAccent : AppTheme.cyanAccent)
                      .withValues(alpha: 0.18),
                  border: Border.all(
                    color: isRun2 ? AppTheme.amberAccent : AppTheme.cyanAccent,
                    width: 1.5,
                  ),
                ),
                child: Text(
                  isRun2 ? 'RUN 2 • GHOST' : 'RUN 1 • REC',
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: isRun2 ? AppTheme.amberAccent : AppTheme.cyanAccent,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        RunResult.formatDuration(shownSeconds),
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                    ),
                    if (ctrl.penaltySeconds > 0) ...[
                      const SizedBox(width: 6),
                      Text(
                        '+${ctrl.penaltySeconds.toStringAsFixed(0)}s',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 11,
                          color: AppTheme.redAccent,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Dice & Controls Guide',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(32, 32),
                ),
                onPressed: () => _openFieldGuideDialog(ctrl, isRun2),
                icon: const Icon(
                  Icons.help_outline,
                  size: 19,
                  color: AppTheme.cyanAccent,
                ),
              ),
              IconButton(
                tooltip: isRun2 ? 'Rewind (+3s)' : 'Rewind (Free)',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(32, 32),
                ),
                onPressed: ctrl.rewindToCheckpoint,
                icon: const Icon(Icons.replay, size: 19, color: AppTheme.amberAccent),
              ),
              IconButton(
                tooltip: 'Pause',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                style: IconButton.styleFrom(
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  minimumSize: const Size(32, 32),
                ),
                onPressed: () {
                  setState(() => _pauseRecentered = false);
                  ctrl.pauseGame();
                },
                icon: const Icon(Icons.pause, size: 19, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              DiceHudWidget(
                isRun2: isRun2,
                activeEffect: ctrl.activeEffect,
                remainingPool: ctrl.remainingDicePool,
                totalPool: ctrl.level.dicePlacementPoolSize,
                placedCount: ctrl.activePlacedDiceTiles.length,
                bounceBoostTicks: ctrl.ball.bounceBoostTicks,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isRun2
                      ? ctrl.activeEffect.shortDescription
                      : 'Place dice tiles for Run 2 • Falls: ${ctrl.falls}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: isRun2 ? ctrl.activeEffect.color : AppTheme.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPlaytestBar(GameController ctrl, bool isRun2) {
    Widget chip(
      String label,
      Color color,
      VoidCallback onTap, {
      bool active = false,
    }) {
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: active ? color.withValues(alpha: 0.25) : AppTheme.bgDark,
              border: Border.all(color: color, width: 1.2),
            ),
            child: Text(
              label,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      color: const Color(0xFF141B29),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            chip('◀ EDITOR', AppTheme.textPrimary, () {
              Navigator.of(context).pop();
            }),
            chip(
              'COL VIZ',
              AppTheme.redAccent,
              () => setState(() => _showCollisionDebug = !_showCollisionDebug),
              active: _showCollisionDebug,
            ),
            chip(
              'STATS',
              AppTheme.cyanAccent,
              () => setState(() => _showStatsDebug = !_showStatsDebug),
              active: _showStatsDebug,
            ),
            chip('STEP (N)', AppTheme.amberAccent, ctrl.stepSingleFrame),
            if (!isRun2)
              chip('GO RUN 2', AppTheme.greenAccent, ctrl.startRun2)
            else
              chip('RESTART R1', AppTheme.purpleAccent, ctrl.startRun1),
          ],
        ),
      ),
    );
  }

  Widget _buildDebugOverlay(GameController ctrl, bool isRun2) {
    final b = ctrl.ball;
    final p = ctrl.config.resolveForEffect(
      ctrl.activeEffect,
      isBounceBoosted: b.isBounceBoosted,
    );
    final gs = ctrl.ghostPlayer?.currentSample;
    final lines = [
      'tick ${ctrl.tick}  t=${ctrl.simulationTimeSeconds.toStringAsFixed(2)}s',
      'pos (${b.x.toStringAsFixed(2)}, ${b.y.toStringAsFixed(2)})  spd ${b.speed.toStringAsFixed(2)}',
      'eff ${ctrl.activeEffect.name}  mass ${b.mass.toStringAsFixed(2)}  r ${b.radius.toStringAsFixed(3)}',
      'fric ${p.friction.toStringAsFixed(1)}  max ${p.maxSpeed.toStringAsFixed(1)}  hits ${ctrl.totalCollisions}',
      if (b.bounceBoostTicks > 0) 'BOUNCE BOOST: ${b.bounceBoostTicks}f',
      if (b.isAttached) 'ATTACHED: ${b.attachedWallId}',
      if (isRun2 && gs != null)
        'ghost (${gs.x.toStringAsFixed(2)}, ${gs.y.toStringAsFixed(2)})',
    ];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        border: Border.all(color: AppTheme.cyanAccent, width: 1),
      ),
      child: Text(
        lines.join('\n'),
        style: const TextStyle(
          fontFamily: 'monospace',
          fontSize: 9.5,
          height: 1.3,
          color: Color(0xFFCFE3CF),
        ),
      ),
    );
  }

  String? _interactiveGuideText(GameController ctrl, bool isRun2) {
    if (ctrl.level.id == 'level_1b_dice_toybox') {
      if (!isRun2) {
        if (ctrl.activePlacedDiceTiles.isEmpty) {
          return 'GUIDE 1/2: Roll anywhere open (green box), then tap a Dice Face button (1-6) below-right to drop a tile there!';
        }
        return 'GUIDE 2/2: ${ctrl.activePlacedDiceTiles.length}/${ctrl.level.dicePlacementPoolSize} placed! Tap UNDO to pick up, add more faces, or roll to EXIT.';
      }
      return ctrl.activeEffect == DiceEffect.none
          ? 'RUN 2 TOYBOX: Roll over your placed dice tiles to morph! Tap ? for all 6 dice powers.'
          : 'ACTIVE: ${ctrl.activeEffect.displayName.toUpperCase()} — test it on the matching obstacle!';
    }

    if (ctrl.level.id == 'level_2a_sticky_hands') {
      if (!isRun2) {
        final hasSticky = ctrl.activePlacedDiceTiles
            .any((t) => t.effect == DiceEffect.sticky);
        if (!hasSticky) {
          final inPocket =
              ctrl.ball.x.floor() == 2 && ctrl.ball.y.floor() == 4;
          return inPocket
              ? 'STEP 2/3: Now tap 1:STK on the dice bar below-right to drop Sticky right here!'
              : 'STEP 1/3: Roll down into the flashing pocket (DROP 1:STK), then tap 1:STK below-right.';
        }
        return 'STEP 3/3: Sticky placed! Roll back up & take the right hallway to EXIT for Run 2.';
      }
      if (ctrl.activeEffect != DiceEffect.sticky) {
        return 'RUN 2 (1/2): Roll onto your Sticky (#1) tile — Sticky ignores backward arrow winds!';
      }
      if (!ctrl.ball.isAttached) {
        return 'RUN 2 (2/2): Touch moving wall MW_FERRY while moving to stick! Tilt away to hop off.';
      }
      return 'ATTACHED! Ride MW_FERRY across the wind corridor, then tilt away toward EXIT!';
    }

    return null;
  }

  Future<void> _openFieldGuideDialog(GameController ctrl, bool isRun2) async {
    final wasPlaying = ctrl.status == PlayStatus.playing;
    if (wasPlaying) {
      ctrl.pauseGame();
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        title: const Text(
          'FIELD GUIDE • DICE & CONTROLS',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: AppTheme.cyanAccent,
          ),
        ),
        content: SizedBox(
          width: 360,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark,
                    border: Border.all(color: AppTheme.greenAccent),
                  ),
                  child: const Text(
                    'HOW TO PLACE DICE IN RUN 1:\n'
                    '1. Roll onto the grid tile where you want a power-up.\n'
                    '2. Tap a dice face (1..6) in the bottom-right panel.\n'
                    '3. Tap UNDO if you want to pick the last tile back up.\n'
                    '4. In Run 2, rolling over a placed tile shifts your form!',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      height: 1.35,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'SENTIENT DICE FACES',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 11,
                    color: AppTheme.amberAccent,
                  ),
                ),
                const SizedBox(height: 6),
                for (final eff in DiceEffect.allFaces)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        PixelDiceFace(effect: eff, size: 26),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '#${eff.pipCount} ${eff.displayName.toUpperCase()}',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 11,
                                  color: eff.color,
                                ),
                              ),
                              Text(
                                eff.shortDescription,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  color: AppTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          PixelButton(
            label: 'GOT IT',
            compact: true,
            filled: true,
            accentColor: AppTheme.greenAccent,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
    if (mounted && wasPlaying && ctrl.status == PlayStatus.paused) {
      ctrl.resumeGame();
    }
  }

  Widget _buildInteractiveGuideBanner(
    GameController ctrl,
    bool isRun2,
    PlayerSettings settings,
  ) {
    final interactiveText = _interactiveGuideText(ctrl, isRun2);
    final idx = isRun2 && ctrl.level.tutorialHints.length > 1 ? 1 : 0;
    final fallbackText = ctrl.level.tutorialHints.isNotEmpty
        ? ctrl.level.tutorialHints[idx]
        : null;
    final shownText = interactiveText ?? fallbackText;
    if (shownText == null) return const SizedBox.shrink();

    final isInteractive = interactiveText != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: isInteractive ? const Color(0xFF1A293C) : const Color(0xFF192234),
      child: Row(
        children: [
          Icon(
            isInteractive ? Icons.touch_app : Icons.info_outline,
            size: 16,
            color: isInteractive ? AppTheme.amberAccent : AppTheme.cyanAccent,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              shownText,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          InkWell(
            onTap: () => _openFieldGuideDialog(ctrl, isRun2),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                border: Border.all(color: AppTheme.cyanAccent),
              ),
              child: const Text(
                'GUIDE',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.cyanAccent,
                ),
              ),
            ),
          ),
          InkWell(
            onTap: () => setState(() => _hintDismissed = true),
            child: const Padding(
              padding: EdgeInsets.all(4),
              child: Icon(Icons.close, size: 16, color: AppTheme.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomControls(GameController ctrl, PlayerSettings settings) {
    final isJoystick = settings.controlMode == ControlMode.joystick;
    final isRun2 = ctrl.phase == RunPhase.run2Ghost;

    Widget buildMovementPad({double joySize = 96}) {
      if (isJoystick) {
        return VirtualJoystickWidget(controller: _joystickInput, size: joySize);
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppTheme.bgDark,
              border: Border.all(color: AppTheme.cyanAccent, width: 2),
            ),
            child: Center(
              child: Transform.translate(
                offset: Offset(
                  _tiltInput.currentInput.dx * 16,
                  _tiltInput.currentInput.dy * 16,
                ),
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.cyanAccent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: _tiltInput.calibrateNeutral,
            child: const Text(
              'RE-CENTER',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: AppTheme.cyanAccent,
              ),
            ),
          ),
        ],
      );
    }

    if (!isRun2) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: const BoxDecoration(
          color: AppTheme.panelDark,
          border: Border(
            top: BorderSide(color: AppTheme.panelBorder, width: 2),
          ),
        ),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                buildMovementPad(joySize: 92),
                if (!isJoystick && !_tiltInput.sensorAvailable) ...[
                  const SizedBox(height: 4),
                  PixelButton(
                    label: 'USE JOYSTICK',
                    compact: true,
                    filled: true,
                    accentColor: AppTheme.redAccent,
                    onPressed: () => _switchControlMode(ControlMode.joystick),
                  ),
                ],
              ],
            ),
            const SizedBox(width: 10),
            Expanded(
              child: DicePlacementBar(
                remainingPool: ctrl.remainingDicePool,
                totalPool: ctrl.level.dicePlacementPoolSize,
                allowedFaces: ctrl.level.allowedDiceFaces,
                canUndo: ctrl.canUndoDicePlacement,
                highlightedFace: (ctrl.level.id == 'level_2a_sticky_hands' &&
                        !ctrl.activePlacedDiceTiles
                            .any((t) => t.effect == DiceEffect.sticky))
                    ? DiceEffect.sticky
                    : null,
                highlightPoolBar: ctrl.level.id == 'level_1b_dice_toybox' &&
                    ctrl.activePlacedDiceTiles.isEmpty,
                onShowGuide: () => _openFieldGuideDialog(ctrl, isRun2),
                onPlace: ctrl.placeDiceTile,
                onUndo: ctrl.undoLastDicePlacement,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: const BoxDecoration(
        color: AppTheme.panelDark,
        border: Border(
          top: BorderSide(color: AppTheme.panelBorder, width: 2),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  ctrl.level.name,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                PixelButton(
                  label: 'REWIND +3s',
                  compact: true,
                  icon: Icons.fast_rewind,
                  accentColor: AppTheme.amberAccent,
                  onPressed: ctrl.rewindToCheckpoint,
                ),
                if (!isJoystick && !_tiltInput.sensorAvailable) ...[
                  const SizedBox(height: 6),
                  PixelButton(
                    label: 'NO SENSOR • USE JOYSTICK',
                    compact: true,
                    filled: true,
                    accentColor: AppTheme.redAccent,
                    onPressed: () => _switchControlMode(ControlMode.joystick),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          buildMovementPad(joySize: 108),
        ],
      ),
    );
  }

  Widget _buildPauseOverlay(GameController ctrl, PlayerSettings settings) {
    final provider = context.read<AppStateProvider>();
    final isTilt = settings.controlMode == ControlMode.tilt;
    final vec = _tiltInput.currentInput;

    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360, maxHeight: 620),
            child: PixelPanel(
              borderColor: AppTheme.cyanAccent,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'PAUSED',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 20,
                        color: AppTheme.cyanAccent,
                      ),
                    ),
                    const SizedBox(height: 14),
                    PixelButton(
                      label: 'RESUME',
                      icon: Icons.play_arrow,
                      accentColor: AppTheme.greenAccent,
                      filled: true,
                      onPressed: ctrl.resumeGame,
                    ),
                    const SizedBox(height: 8),
                    PixelButton(
                      label: 'RESTART LEVEL (RUN 1)',
                      icon: Icons.restart_alt,
                      accentColor: AppTheme.amberAccent,
                      onPressed: ctrl.startRun1,
                    ),
                    if (ctrl.phase == RunPhase.run2Ghost) ...[
                      const SizedBox(height: 8),
                      PixelButton(
                        label: 'RESET RUN 2 ONLY',
                        icon: Icons.fast_rewind,
                        accentColor: AppTheme.cyanAccent,
                        onPressed: ctrl.startRun2,
                      ),
                    ],
                    const SizedBox(height: 8),
                    PixelButton(
                      label: isTilt ? 'SWITCH TO JOYSTICK' : 'SWITCH TO TILT',
                      icon: Icons.swap_horiz,
                      accentColor: AppTheme.cyanAccent,
                      onPressed: () => _switchControlMode(
                        isTilt ? ControlMode.joystick : ControlMode.tilt,
                      ),
                    ),
                    if (isTilt) ...[
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.bgDark,
                          border: Border.all(color: AppTheme.panelBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 34,
                                  height: 34,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: AppTheme.panelDark,
                                    border: Border.all(
                                      color: _tiltInput.sensorAvailable
                                          ? AppTheme.cyanAccent
                                          : AppTheme.redAccent,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Center(
                                    child: Transform.translate(
                                      offset: Offset(vec.dx * 9, vec.dy * 9),
                                      child: Container(
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: _pauseRecentered
                                              ? AppTheme.greenAccent
                                              : AppTheme.amberAccent,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'GYRO / TILT CONFIG',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 11,
                                          color: AppTheme.cyanAccent,
                                        ),
                                      ),
                                      Text(
                                        _pauseRecentered
                                            ? 'Neutral angle saved!'
                                            : (_tiltInput.sensorAvailable
                                                ? 'Adjust hold angle or sensitivity'
                                                : 'Motion sensor not detected'),
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 9.5,
                                          color: _pauseRecentered
                                              ? AppTheme.greenAccent
                                              : AppTheme.textMuted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            PixelButton(
                              label: _pauseRecentered
                                  ? 'NEUTRAL CALIBRATED'
                                  : 'RE-CENTER GYRO NEUTRAL',
                              compact: true,
                              icon: Icons.my_location,
                              accentColor: _pauseRecentered
                                  ? AppTheme.greenAccent
                                  : AppTheme.cyanAccent,
                              onPressed: () {
                                _tiltInput.calibrateNeutral();
                                setState(() => _pauseRecentered = true);
                              },
                            ),
                            const SizedBox(height: 8),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'SENSITIVITY',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${settings.tiltSensitivity.toStringAsFixed(1)}x',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.amberAccent,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: settings.tiltSensitivity,
                              min: AppConfig.minTiltSensitivity,
                              max: AppConfig.maxTiltSensitivity,
                              divisions: 21,
                              activeColor: AppTheme.cyanAccent,
                              onChanged: (v) {
                                provider.updateSettings(
                                  settings.copyWith(tiltSensitivity: v),
                                );
                              },
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'DEAD ZONE',
                                  style: TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                                Text(
                                  settings.tiltDeadZone.toStringAsFixed(2),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.amberAccent,
                                  ),
                                ),
                              ],
                            ),
                            Slider(
                              value: settings.tiltDeadZone,
                              min: AppConfig.minTiltDeadZone,
                              max: AppConfig.maxTiltDeadZone,
                              divisions: 23,
                              activeColor: AppTheme.amberAccent,
                              onChanged: (v) {
                                provider.updateSettings(
                                  settings.copyWith(tiltDeadZone: v),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.bgDark,
                        border: Border.all(color: AppTheme.panelBorder),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'AUDIO',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 11,
                              color: AppTheme.amberAccent,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Expanded(
                                child: PixelButton(
                                  label: settings.bgmEnabled
                                      ? 'BGM: ON'
                                      : 'BGM: OFF',
                                  compact: true,
                                  filled: settings.bgmEnabled,
                                  accentColor: settings.bgmEnabled
                                      ? AppTheme.greenAccent
                                      : AppTheme.panelBorder,
                                  onPressed: () {
                                    provider.updateSettings(
                                      settings.copyWith(
                                        bgmEnabled: !settings.bgmEnabled,
                                      ),
                                    );
                                  },
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: PixelButton(
                                  label: settings.soundEnabled
                                      ? 'SFX: ON'
                                      : 'SFX: OFF',
                                  compact: true,
                                  filled: settings.soundEnabled,
                                  accentColor: settings.soundEnabled
                                      ? AppTheme.greenAccent
                                      : AppTheme.panelBorder,
                                  onPressed: () {
                                    provider.updateSettings(
                                      settings.copyWith(
                                        soundEnabled: !settings.soundEnabled,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'BGM VOL',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                '${(settings.bgmVolume * 100).round()}%',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.amberAccent,
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: settings.bgmVolume,
                            min: 0.0,
                            max: 1.0,
                            divisions: 20,
                            activeColor: AppTheme.cyanAccent,
                            onChanged: (v) {
                              provider.updateSettings(
                                settings.copyWith(bgmVolume: v),
                              );
                            },
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'SFX VOL',
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                              Text(
                                '${(settings.sfxVolume * 100).round()}%',
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.amberAccent,
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: settings.sfxVolume,
                            min: 0.0,
                            max: 1.0,
                            divisions: 20,
                            activeColor: AppTheme.greenAccent,
                            onChanged: (v) {
                              provider.updateSettings(
                                settings.copyWith(sfxVolume: v),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    PixelButton(
                      label: 'MAIN MENU',
                      icon: Icons.home,
                      accentColor: AppTheme.redAccent,
                      onPressed: () {
                        Navigator.of(context).popUntil((r) => r.isFirst);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildRun1CompleteOverlay(GameController ctrl) {
    final insufficient = ctrl.insufficientDwellPlates;
    final hasWarning = insufficient.isNotEmpty;

    return Container(
      color: Colors.black.withValues(alpha: 0.76),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: PixelPanel(
              borderColor:
                  hasWarning ? AppTheme.amberAccent : AppTheme.greenAccent,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'RUN 1 COMPLETE',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      fontSize: 18,
                      color: AppTheme.cyanAccent,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Recorded Time: ${RunResult.formatDuration(ctrl.run1TimeSeconds)}\n'
                    'Placed Dice Tiles: ${ctrl.activePlacedDiceTiles.length}/${ctrl.level.dicePlacementPoolSize}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (hasWarning)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.amberAccent.withValues(alpha: 0.14),
                        border: Border.all(color: AppTheme.amberAccent),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'WARNING: SHORT PLATE DWELL',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                              color: AppTheme.amberAccent,
                            ),
                          ),
                          const SizedBox(height: 4),
                          for (final p in insufficient)
                            Text(
                              '• Plate ${p.def.id}: held '
                              '${(ctrl.run1Timeline?.plateMaxDwellSeconds[p.def.id] ?? 0).toStringAsFixed(1)}s '
                              '/ ${p.def.requiredDwellSeconds.toStringAsFixed(1)}s recommended. '
                              'Your Ghost may leave the plate too early!',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: AppTheme.textPrimary,
                              ),
                            ),
                        ],
                      ),
                    )
                  else
                    const Text(
                      'Your timeline is saved! In Run 2, your Ghost replays this path while the Sentient Die awakens.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  const SizedBox(height: 16),
                  PixelButton(
                    label: hasWarning
                        ? 'RETRY RUN 1 (RECOMMENDED)'
                        : 'START RUN 2 (GHOST)',
                    icon: hasWarning ? Icons.replay : Icons.play_arrow,
                    accentColor:
                        hasWarning ? AppTheme.amberAccent : AppTheme.greenAccent,
                    filled: true,
                    onPressed: hasWarning ? ctrl.startRun1 : ctrl.startRun2,
                  ),
                  const SizedBox(height: 10),
                  PixelButton(
                    label: hasWarning ? 'CONTINUE TO RUN 2 ANYWAY' : 'RETRY RUN 1',
                    icon: hasWarning ? Icons.play_arrow : Icons.replay,
                    accentColor: AppTheme.cyanAccent,
                    onPressed: hasWarning ? ctrl.startRun2 : ctrl.startRun1,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
