import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app/routes.dart';
import '../app/theme.dart';
import '../game/mechanics/dice_effect.dart';
import '../game/sprite_atlas.dart';
import '../providers/app_state_provider.dart';
import '../widgets/pixel_dice_widget.dart';

/// Main menu screen reading global subject info via [Provider] (MP-PM-02 & MP-PM-04).
class MainMenuScreen extends StatelessWidget {
  const MainMenuScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<AppStateProvider>().settings;

    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: Image.asset(
              SpriteAssetPaths.uiMenuBg,
              fit: BoxFit.cover,
              filterQuality: FilterQuality.none,
              errorBuilder: (_, _, _) => const ColoredBox(color: AppTheme.bgDark),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.bgDark.withValues(alpha: 0.42),
              ),
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      PixelPanel(
                        borderColor: AppTheme.cyanAccent,
                        child: Column(
                          children: [
                            const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                PixelDiceFace(effect: DiceEffect.shrink, size: 34),
                                SizedBox(width: 10),
                                PixelDiceFace(effect: DiceEffect.bounce, size: 42),
                                SizedBox(width: 10),
                                PixelDiceFace(effect: DiceEffect.phase, size: 34),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Image.asset(
                              SpriteAssetPaths.uiGameLogo,
                              height: 64,
                              fit: BoxFit.contain,
                              filterQuality: FilterQuality.none,
                              semanticLabel: 'LOOP DICE MAZE',
                              errorBuilder: (_, _, _) => const Text(
                                'LOOP DICE MAZE',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'monospace',
                                  fontSize: 26,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 2.0,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                        const Text(
                          'FORGOTTEN LAB • TWO-RUN PUZZLE',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: AppTheme.cyanAccent,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: AppTheme.bgDark,
                            border: Border.all(color: AppTheme.amberAccent),
                          ),
                          child: Text(
                            'SUBJECT: ${settings.subjectName} [${settings.subjectTag}]',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.amberAccent,
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Record your Run 1 path. Cooperate with your Run 2 ghost while a mischievous sentient die alters your physics.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            height: 1.45,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  PixelButton(
                    label: 'PLAY CHAMBERS',
                    icon: Icons.play_arrow,
                    accentColor: AppTheme.greenAccent,
                    filled: true,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.levelSelect);
                    },
                  ),
                  const SizedBox(height: 12),
                  PixelButton(
                    label: 'LEVEL MAKER',
                    icon: Icons.grid_view,
                    accentColor: AppTheme.orangeAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.levelMaker);
                    },
                  ),
                  const SizedBox(height: 12),
                  PixelButton(
                    label: 'CUSTOM SPRITES',
                    icon: Icons.photo_camera_outlined,
                    accentColor: AppTheme.pinkAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.customSprites);
                    },
                  ),
                  const SizedBox(height: 12),
                  PixelButton(
                    label: 'LAB SUBJECT PROFILE',
                    icon: Icons.science_outlined,
                    accentColor: AppTheme.purpleAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.subjectProfile);
                    },
                  ),
                  const SizedBox(height: 12),
                  PixelButton(
                    label: 'SETTINGS',
                    icon: Icons.tune,
                    accentColor: AppTheme.cyanAccent,
                    onPressed: () {
                      Navigator.of(context).pushNamed(AppRoutes.settings);
                    },
                  ),
                  const SizedBox(height: 12),
                  PixelButton(
                    label: 'HOW TO PLAY',
                    icon: Icons.help_outline,
                    accentColor: AppTheme.amberAccent,
                    onPressed: () => _showHowToPlay(context),
                  ),
                  if (!kIsWeb) ...[
                    const SizedBox(height: 12),
                    PixelButton(
                      label: 'QUIT',
                      icon: Icons.power_settings_new,
                      accentColor: AppTheme.redAccent,
                      onPressed: () => SystemNavigator.pop(),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
        ],
      ),
    );
  }

  void _showHowToPlay(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(4),
          side: const BorderSide(color: AppTheme.amberAccent, width: 2),
        ),
        title: const Text(
          'HOW TO ESCAPE THE LAB',
          style: TextStyle(
            fontFamily: 'monospace',
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: AppTheme.amberAccent,
          ),
        ),
        content: const SingleChildScrollView(
          child: Text(
            '1. RUN 1 (RECORD + PLACE): Navigate the chamber, hold pressure plates, and tap the 6 dice buttons to place ability tiles from your shared pool.\n\n'
            '2. RUN 2 (GHOST + DICE): A cyan ghost replays your Run 1 route and holds plates to open doors! Your placed dice tiles transform you:\n'
            '   • Sticky (1): Rides moving walls, ignores arrows\n'
            '   • Shrink (2): Fits narrow gaps, ignores tripwires\n'
            '   • Glide (3): Low friction, wall boost & arrow chains\n'
            '   • Grow (4): Heavy, resists walls & crosses 1xN pits\n'
            '   • Bounce (5): Bouncy wall rebound + 24f immunity\n'
            '   • Phase (6): Passes through phase-tagged barriers\n\n'
            '3. REWIND: Free in Run 1, +3s penalty in Run 2. Touching your Ghost adds +3s!',
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.45,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        actions: [
          PixelButton(
            label: 'GOT IT',
            compact: true,
            onPressed: () => Navigator.of(ctx).pop(),
          ),
        ],
      ),
    );
  }
}
