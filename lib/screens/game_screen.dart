import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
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
import '../models/player_settings.dart';
import '../models/run_result.dart';
import '../providers/app_state_provider.dart';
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
  late final TiltInput _tiltInput;
  late final JoystickInput _joystickInput;
  final FocusNode _keyboardFocus = FocusNode();
  final Set<LogicalKeyboardKey> _pressedKeys = {};

  bool _hintDismissed = false;
  bool _navigatedToResults = false;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);

    final settings = context.read<AppStateProvider>().settings;
    _tiltInput = TiltInput(sensitivity: settings.tiltSensitivity)
      ..setNeutralOffset(widget.launchArgs.neutralX, widget.launchArgs.neutralY);
    _joystickInput = JoystickInput();

    if (settings.controlMode == ControlMode.tilt) {
      _tiltInput.start();
    }

    _initLevel();
  }

  Future<void> _initLevel() async {
    try {
      final level = await LevelCatalog.loadLevel(widget.launchArgs.entry);
      if (!mounted) return;

      // Load PNG sprites asynchronously without delaying chamber startup.
      SpriteAtlas.loadAll().then((atlas) {
        if (!mounted) {
          atlas.dispose();
          return;
        }
        setState(() {
          _spriteAtlas?.dispose();
          _spriteAtlas = atlas;
        });
      });

      final settings = context.read<AppStateProvider>().settings;
      final InputController activeInput =
          settings.controlMode == ControlMode.tilt
              ? _tiltInput
              : _joystickInput;
      final controller = GameController(
        level: level,
        inputController: activeInput,
        onFeedback: _handleFeedback,
      );
      controller.addListener(_onControllerChanged);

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
    if (s.soundEnabled && eventKind == 'exit') {
      SystemSound.play(SystemSoundType.click);
    }
  }

  void _onControllerChanged() {
    final ctrl = _controller;
    if (ctrl == null || !mounted) return;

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
      arguments: result,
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
    _loop?.dispose();
    _spriteAtlas?.dispose();
    _controller?.removeListener(_onControllerChanged);
    _controller?.dispose();
    _tiltInput.dispose();
    _joystickInput.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppStateProvider>().settings;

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
              animation: Listenable.merge([ctrl, _tiltInput]),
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
                        if (!_hintDismissed && ctrl.level.tutorialHints.isNotEmpty)
                          _buildHintBanner(ctrl.level, isRun2),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Stack(
                              children: [
                                Positioned.fill(
                                  child: CustomPaint(
                                    painter: GameRenderer(
                                      controller: ctrl,
                                      sprites: _spriteAtlas,
                                    ),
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
                tooltip: isRun2 ? 'Rewind (+3s)' : 'Rewind (Free)',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: ctrl.rewindToCheckpoint,
                icon: const Icon(Icons.replay, size: 20, color: AppTheme.amberAccent),
              ),
              IconButton(
                tooltip: 'Pause',
                padding: const EdgeInsets.all(4),
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                onPressed: ctrl.pauseGame,
                icon: const Icon(Icons.pause, size: 20, color: AppTheme.textPrimary),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              DiceHudWidget(
                isRun2: isRun2,
                activeEffect: ctrl.activeEffect,
                nextEffect: ctrl.nextEffect,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isRun2
                      ? ctrl.activeEffect.shortDescription
                      : 'Record path & plates • Falls: ${ctrl.falls}',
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

  Widget _buildHintBanner(LevelDefinition level, bool isRun2) {
    final idx = isRun2 && level.tutorialHints.length > 1 ? 1 : 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: const Color(0xFF192234),
      child: Row(
        children: [
          const Icon(Icons.info_outline, size: 16, color: AppTheme.cyanAccent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              level.tutorialHints[idx],
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: AppTheme.textPrimary,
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
                  label: isRun2 ? 'REWIND +3s' : 'REWIND FREE',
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
          if (isJoystick)
            VirtualJoystickWidget(controller: _joystickInput, size: 108)
          else
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.bgDark,
                    border: Border.all(color: AppTheme.cyanAccent, width: 2),
                  ),
                  child: Center(
                    child: Transform.translate(
                      offset: Offset(
                        _tiltInput.currentInput.dx * 18,
                        _tiltInput.currentInput.dy * 18,
                      ),
                      child: Container(
                        width: 15,
                        height: 15,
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
            ),
        ],
      ),
    );
  }

  Widget _buildPauseOverlay(GameController ctrl, PlayerSettings settings) {
    final isTilt = settings.controlMode == ControlMode.tilt;
    return Container(
      color: Colors.black.withValues(alpha: 0.72),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 340),
            child: PixelPanel(
              borderColor: AppTheme.cyanAccent,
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
                  const SizedBox(height: 18),
                  PixelButton(
                    label: 'RESUME',
                    icon: Icons.play_arrow,
                    accentColor: AppTheme.greenAccent,
                    filled: true,
                    onPressed: ctrl.resumeGame,
                  ),
                  const SizedBox(height: 10),
                  PixelButton(
                    label: 'RESTART LEVEL (RUN 1)',
                    icon: Icons.restart_alt,
                    accentColor: AppTheme.amberAccent,
                    onPressed: ctrl.startRun1,
                  ),
                  const SizedBox(height: 10),
                  PixelButton(
                    label: isTilt ? 'SWITCH TO JOYSTICK' : 'SWITCH TO TILT',
                    icon: Icons.swap_horiz,
                    accentColor: AppTheme.cyanAccent,
                    onPressed: () => _switchControlMode(
                      isTilt ? ControlMode.joystick : ControlMode.tilt,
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
                    'Recorded Time: ${RunResult.formatDuration(ctrl.run1TimeSeconds)}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 14,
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
