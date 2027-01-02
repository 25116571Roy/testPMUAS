import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../config/app_config.dart';
import '../models/player_settings.dart';
import '../providers/app_state_provider.dart';

/// Settings screen using [Provider] (`watch` / `read`) (MP-PM-04 Latihan 4).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AppStateProvider>();
    final s = provider.settings;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SETTINGS',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            letterSpacing: 1.4,
          ),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            PixelPanel(
              borderColor: AppTheme.purpleAccent,
              child: Row(
                children: [
                  const Icon(Icons.science_outlined, color: AppTheme.purpleAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.subjectName,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          'Tag: ${s.subjectTag}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PixelButton(
                    label: 'EDIT',
                    compact: true,
                    accentColor: AppTheme.purpleAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.subjectProfile);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PixelPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'CONTROL MODE',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                      color: AppTheme.cyanAccent,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: 'TILT SENSOR',
                          compact: true,
                          filled: s.controlMode == ControlMode.tilt,
                          accentColor: s.controlMode == ControlMode.tilt
                              ? AppTheme.greenAccent
                              : AppTheme.panelBorder,
                          onPressed: () {
                            provider.updateSettings(
                              s.copyWith(controlMode: ControlMode.tilt),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PixelButton(
                          label: 'JOYSTICK',
                          compact: true,
                          filled: s.controlMode == ControlMode.joystick,
                          accentColor: s.controlMode == ControlMode.joystick
                              ? AppTheme.greenAccent
                              : AppTheme.panelBorder,
                          onPressed: () {
                            provider.updateSettings(
                              s.copyWith(controlMode: ControlMode.joystick),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TILT SENSITIVITY',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        '${s.tiltSensitivity.toStringAsFixed(1)}x',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: AppTheme.amberAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: s.tiltSensitivity,
                    min: AppConfig.minTiltSensitivity,
                    max: AppConfig.maxTiltSensitivity,
                    divisions: 21,
                    activeColor: AppTheme.cyanAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(tiltSensitivity: v),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TILT DEAD ZONE',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                      Text(
                        s.tiltDeadZone.toStringAsFixed(2),
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: AppTheme.amberAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: s.tiltDeadZone,
                    min: AppConfig.minTiltDeadZone,
                    max: AppConfig.maxTiltDeadZone,
                    divisions: 23,
                    activeColor: AppTheme.amberAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(tiltDeadZone: v),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PixelPanel(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'VIBRATION FEEDBACK',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: const Text(
                      'Haptic pulse on bounces, hazards & switches',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    value: s.vibrationEnabled,
                    activeThumbColor: AppTheme.greenAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(vibrationEnabled: v),
                      );
                    },
                  ),
                  const Divider(color: AppTheme.panelBorder),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'BACKGROUND MUSIC (BGM)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: const Text(
                      'Looping chamber & menu tracks (.ogg)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    value: s.bgmEnabled,
                    activeThumbColor: AppTheme.greenAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(bgmEnabled: v),
                      );
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'BGM VOLUME',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${(s.bgmVolume * 100).round()}%',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: AppTheme.amberAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: s.bgmVolume,
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    activeColor: AppTheme.cyanAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(bgmVolume: v),
                      );
                    },
                  ),
                  const Divider(color: AppTheme.panelBorder),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'SOUND EFFECTS (SFX)',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: const Text(
                      'Victory, dice & chamber feedback audio',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        color: AppTheme.textMuted,
                      ),
                    ),
                    value: s.soundEnabled,
                    activeThumbColor: AppTheme.greenAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(soundEnabled: v),
                      );
                    },
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'SFX VOLUME',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      ),
                      Text(
                        '${(s.sfxVolume * 100).round()}%',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          color: AppTheme.amberAccent,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: s.sfxVolume,
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    activeColor: AppTheme.greenAccent,
                    onChanged: (v) {
                      provider.updateSettings(
                        s.copyWith(sfxVolume: v),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            PixelPanel(
              borderColor: AppTheme.pinkAccent,
              child: Row(
                children: [
                  const Icon(Icons.photo_camera_outlined, color: AppTheme.pinkAccent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'CUSTOM SPRITES',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        Text(
                          provider.customSprites.hasAnyCustom
                              ? '${provider.customSprites.customCount} custom (${provider.customSprites.enabled ? "Active" : "Paused"})'
                              : 'Using original pixel sprites',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PixelButton(
                    label: 'OPEN',
                    compact: true,
                    accentColor: AppTheme.pinkAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.customSprites);
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            PixelButton(
              label: 'RESET SAVED PROGRESS',
              icon: Icons.delete_outline,
              accentColor: AppTheme.redAccent,
              onPressed: () => _confirmReset(context, provider),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmReset(
    BuildContext context,
    AppStateProvider provider,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: AppTheme.redAccent, width: 2),
        ),
        title: const Text(
          'RESET PROGRESS?',
          style: TextStyle(fontFamily: 'monospace', color: AppTheme.redAccent),
        ),
        content: const Text(
          'This clears all unlocked chambers and best times.',
          style: TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
        actions: [
          PixelButton(
            label: 'CANCEL',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(false),
          ),
          PixelButton(
            label: 'RESET',
            compact: true,
            accentColor: AppTheme.redAccent,
            filled: true,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await provider.resetProgress();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Progress reset to Chamber 01.')),
        );
      }
    }
  }
}
