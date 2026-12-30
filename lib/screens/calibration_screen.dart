import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../data/level_catalog.dart';
import '../game/input/tilt_input.dart';
import '../game/maze/level_definition.dart';
import '../game/replay/replay_sample.dart';
import '../models/player_settings.dart';
import '../providers/app_state_provider.dart';

class GameLaunchArgs {
  const GameLaunchArgs({
    required this.entry,
    this.neutralX = 0.0,
    this.neutralY = 0.0,
    this.customLevel,
    this.isPlaytest = false,
    this.initialRun1Timeline,
    this.initialRun1TimeSeconds = 0.0,
    this.initialRun1Falls = 0,
    this.initialRun1Rewinds = 0,
  });

  final LevelEntry entry;
  final double neutralX;
  final double neutralY;
  final LevelDefinition? customLevel;
  final bool isPlaytest;
  final RecordedTimeline? initialRun1Timeline;
  final double initialRun1TimeSeconds;
  final int initialRun1Falls;
  final int initialRun1Rewinds;
}

/// Control calibration screen before entering a chamber (MP-PM-03 lifecycle & MP-PM-04 Provider).
class CalibrationScreen extends StatefulWidget {
  const CalibrationScreen({
    super.key,
    required this.entry,
  });

  final LevelEntry entry;

  @override
  State<CalibrationScreen> createState() => _CalibrationScreenState();
}

class _CalibrationScreenState extends State<CalibrationScreen> {
  late final TiltInput _tiltInput;
  bool _calibrated = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<AppStateProvider>().settings;
    _tiltInput = TiltInput(
      sensitivity: settings.tiltSensitivity,
      deadZone: settings.tiltDeadZone,
    );
    if (settings.controlMode == ControlMode.tilt) {
      _tiltInput.start();
    }
  }

  @override
  void dispose() {
    _tiltInput.dispose();
    super.dispose();
  }

  void _startGame() {
    Navigator.of(context).pushReplacementNamed(
      AppRoutes.game,
      arguments: GameLaunchArgs(
        entry: widget.entry,
        neutralX: _tiltInput.neutralX,
        neutralY: _tiltInput.neutralY,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppStateProvider>();
    final mode = provider.settings.controlMode;
    final isTilt = mode == ControlMode.tilt;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'CONTROL SETUP',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
      ),
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _tiltInput,
          builder: (context, _) {
            final vec = _tiltInput.currentInput;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PixelPanel(
                    borderColor: AppTheme.amberAccent,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.entry.name,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.amberAccent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.entry.subtitle,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isTilt) ...[
                    PixelPanel(
                      borderColor: _tiltInput.sensorAvailable
                          ? AppTheme.cyanAccent
                          : AppTheme.redAccent,
                      child: Column(
                        children: [
                          const Text(
                            'TILT CALIBRATION',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppTheme.cyanAccent,
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Hold your device at a comfortable neutral angle, then tap SET NEUTRAL before entering the chamber.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: 110,
                            height: 110,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppTheme.bgDark,
                              border: Border.all(
                                color: AppTheme.cyanAccent,
                                width: 2,
                              ),
                            ),
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: AppTheme.panelBorder,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                                Transform.translate(
                                  offset: Offset(vec.dx * 36, vec.dy * 36),
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: _calibrated
                                          ? AppTheme.greenAccent
                                          : AppTheme.amberAccent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                          if (!_tiltInput.sensorAvailable) ...[
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.redAccent.withValues(alpha: 0.14),
                                border: Border.all(color: AppTheme.redAccent),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    _tiltInput.errorMessage ??
                                        'Motion sensor unavailable on this device.',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      color: AppTheme.redAccent,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  PixelButton(
                                    label: 'SWITCH TO VIRTUAL JOYSTICK',
                                    compact: true,
                                    filled: true,
                                    accentColor: AppTheme.amberAccent,
                                    onPressed: () {
                                      provider.updateSettings(
                                        provider.settings.copyWith(
                                          controlMode: ControlMode.joystick,
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                            ),
                          ] else ...[
                            PixelButton(
                              label: _calibrated
                                  ? 'NEUTRAL SET (TAP TO RE-CALIBRATE)'
                                  : 'SET NEUTRAL POSITION',
                              compact: true,
                              icon: Icons.my_location,
                              accentColor: _calibrated
                                  ? AppTheme.greenAccent
                                  : AppTheme.cyanAccent,
                              onPressed: () {
                                _tiltInput.calibrateNeutral();
                                setState(() => _calibrated = true);
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ] else ...[
                    PixelPanel(
                      borderColor: AppTheme.greenAccent,
                      child: const Column(
                        children: [
                          Icon(
                            Icons.gamepad,
                            size: 40,
                            color: AppTheme.greenAccent,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'VIRTUAL JOYSTICK ACTIVE',
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                              color: AppTheme.greenAccent,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Drag the on-screen stick to steer the ball-creature. Release to brake with active friction.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 12,
                              color: AppTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  PixelButton(
                    label: 'ENTER CHAMBER (RUN 1)',
                    icon: Icons.play_arrow,
                    accentColor: AppTheme.greenAccent,
                    filled: true,
                    onPressed: _startGame,
                  ),
                  const SizedBox(height: 10),
                  PixelButton(
                    label: isTilt
                        ? 'USE JOYSTICK INSTEAD'
                        : 'USE TILT SENSOR INSTEAD',
                    compact: true,
                    accentColor: AppTheme.cyanAccent,
                    onPressed: () async {
                      final nextMode = isTilt
                          ? ControlMode.joystick
                          : ControlMode.tilt;
                      await provider.updateSettings(
                        provider.settings.copyWith(controlMode: nextMode),
                      );
                      if (nextMode == ControlMode.tilt) {
                        _tiltInput.start();
                      }
                    },
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
