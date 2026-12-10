import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/mechanics/dice_effect.dart';
import '../game/sprite_atlas.dart';

/// Retro pixel-art sentient six-sided die widget for the HUD and title screen.
/// Renders the matching PNG sprite with [FilterQuality.none] and falls back
/// to [_DicePipPainter] if the asset cannot be decoded.
class PixelDiceFace extends StatelessWidget {
  const PixelDiceFace({
    super.key,
    required this.effect,
    this.size = 38,
  });

  final DiceEffect effect;
  final double size;

  @override
  Widget build(BuildContext context) {
    final assetPath = SpriteAssetPaths.diceFacePath(effect);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color(0xFF141923),
        border: Border.all(color: effect.color, width: 1.5),
      ),
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.none,
        semanticLabel: effect == DiceEffect.none
            ? 'Dice asleep'
            : '${effect.displayName} die',
        errorBuilder: (_, _, _) => CustomPaint(
          painter: _DicePipPainter(
            pips: effect.pipCount,
            color: effect.color,
          ),
        ),
      ),
    );
  }
}

class _DicePipPainter extends CustomPainter {
  const _DicePipPainter({required this.pips, required this.color});

  final int pips;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..isAntiAlias = false;

    if (pips == 0) {
      // Sleeping/dormant eyes for Run 1 or Normal state
      final w = size.width * 0.2;
      final h = size.height * 0.08;
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(size.width * 0.34, size.height * 0.48),
          width: w,
          height: h,
        ),
        p,
      );
      canvas.drawRect(
        Rect.fromCenter(
          center: Offset(size.width * 0.66, size.height * 0.48),
          width: w,
          height: h,
        ),
        p,
      );
      return;
    }

    final pipSize = size.width * 0.16;
    final left = size.width * 0.25;
    final mid = size.width * 0.5;
    final right = size.width * 0.75;
    final top = size.height * 0.25;
    final bottom = size.height * 0.75;

    final coords = switch (pips) {
      1 => [Offset(mid, mid)],
      2 => [Offset(left, top), Offset(right, bottom)],
      3 => [Offset(left, top), Offset(mid, mid), Offset(right, bottom)],
      4 => [
          Offset(left, top),
          Offset(right, top),
          Offset(left, bottom),
          Offset(right, bottom),
        ],
      5 => [
          Offset(left, top),
          Offset(right, top),
          Offset(mid, mid),
          Offset(left, bottom),
          Offset(right, bottom),
        ],
      _ => [
          Offset(left, top),
          Offset(right, top),
          Offset(left, mid),
          Offset(right, mid),
          Offset(left, bottom),
          Offset(right, bottom),
        ],
    };

    for (final c in coords) {
      canvas.drawRect(
        Rect.fromCenter(center: c, width: pipSize, height: pipSize),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DicePipPainter oldDelegate) =>
      oldDelegate.pips != pips || oldDelegate.color != color;
}

/// HUD strip showing the active Dice effect and the next queued effect.
class DiceHudWidget extends StatelessWidget {
  const DiceHudWidget({
    super.key,
    required this.isRun2,
    required this.activeEffect,
    required this.nextEffect,
  });

  final bool isRun2;
  final DiceEffect activeEffect;
  final DiceEffect? nextEffect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.panelDark,
        border: Border.all(
          color: isRun2 ? activeEffect.color : AppTheme.panelBorder,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PixelDiceFace(
            effect: isRun2 ? activeEffect : DiceEffect.none,
            size: 28,
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                isRun2 ? activeEffect.displayName.toUpperCase() : 'DICE ASLEEP',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isRun2 ? activeEffect.color : AppTheme.textMuted,
                ),
              ),
              Text(
                isRun2
                    ? (nextEffect != null
                        ? 'NEXT: ${nextEffect!.displayName.toUpperCase()}'
                        : 'END OF SEQ')
                    : 'WAKES IN RUN 2',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 9,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
