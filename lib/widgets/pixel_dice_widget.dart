import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/mechanics/dice_effect.dart';
import '../game/sprite_atlas.dart';

/// Retro pixel-art sentient six-sided die widget for the HUD and placement bar.
///
/// Renders PNG sprites with [FilterQuality.none] and uses [_DicePipPainter]
/// for Shrink (2) & Glide (3) so pip count matches `Ball_Mechanics.md` (1..6).
class PixelDiceFace extends StatelessWidget {
  const PixelDiceFace({
    super.key,
    required this.effect,
    this.size = 38,
  });

  final DiceEffect effect;
  final double size;

  bool get _useCustomPipCount =>
      effect == DiceEffect.shrink || effect == DiceEffect.glide;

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
      child: _useCustomPipCount
          ? CustomPaint(
              painter: _DicePipPainter(
                pips: effect.pipCount,
                color: effect.color,
              ),
            )
          : Image.asset(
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

/// HUD strip showing the active ball profile in Run 2 or placement pool in Run 1.
class DiceHudWidget extends StatelessWidget {
  const DiceHudWidget({
    super.key,
    required this.isRun2,
    required this.activeEffect,
    required this.remainingPool,
    required this.totalPool,
    required this.placedCount,
    this.bounceBoostTicks = 0,
  });

  final bool isRun2;
  final DiceEffect activeEffect;
  final int remainingPool;
  final int totalPool;
  final int placedCount;
  final int bounceBoostTicks;

  @override
  Widget build(BuildContext context) {
    final subtitle = isRun2
        ? (bounceBoostTicks > 0
            ? 'BOOST ${bounceBoostTicks}f'
            : 'PLACED TILES: $placedCount')
        : 'POOL: $remainingPool / $totalPool';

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
                isRun2 ? activeEffect.displayName.toUpperCase() : 'DICE READY',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: isRun2 ? activeEffect.color : AppTheme.textMuted,
                ),
              ),
              Text(
                subtitle,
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

/// Bottom-right Run 1 HUD panel with six dice-face placement buttons and Undo.
class DicePlacementBar extends StatelessWidget {
  const DicePlacementBar({
    super.key,
    required this.remainingPool,
    required this.totalPool,
    required this.allowedFaces,
    required this.canUndo,
    required this.onPlace,
    required this.onUndo,
    this.highlightedFace,
    this.highlightPoolBar = false,
    this.onShowGuide,
  });

  final int remainingPool;
  final int totalPool;
  final List<DiceEffect> allowedFaces;
  final bool canUndo;
  final ValueChanged<DiceEffect> onPlace;
  final VoidCallback onUndo;
  final DiceEffect? highlightedFace;
  final bool highlightPoolBar;
  final VoidCallback? onShowGuide;

  @override
  Widget build(BuildContext context) {
    final topRow = DiceEffect.allFaces.sublist(0, 3);
    final bottomRow = DiceEffect.allFaces.sublist(3, 6);

    Widget buildFaceButton(DiceEffect eff) {
      final allowed = allowedFaces.contains(eff);
      final enabled = allowed && remainingPool > 0;
      final isHighlighted =
          enabled && (highlightedFace == eff || highlightPoolBar);
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: InkWell(
            onTap: enabled ? () => onPlace(eff) : null,
            child: Opacity(
              opacity: enabled ? 1.0 : 0.35,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                decoration: BoxDecoration(
                  color: isHighlighted
                      ? eff.color.withValues(alpha: 0.22)
                      : AppTheme.bgDark,
                  border: Border.all(
                    color: isHighlighted
                        ? AppTheme.amberAccent
                        : (allowed ? eff.color : AppTheme.panelBorder),
                    width: isHighlighted ? 2.2 : 1.5,
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    PixelDiceFace(effect: eff, size: 20),
                    const SizedBox(height: 2),
                    Text(
                      highlightedFace == eff && enabled
                          ? 'TAP ${eff.shortCode}'
                          : eff.shortCode,
                      maxLines: 1,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        color: highlightedFace == eff && enabled
                            ? AppTheme.amberAccent
                            : eff.color,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'DICE POOL: $remainingPool/$totalPool',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: remainingPool > 0
                      ? AppTheme.amberAccent
                      : AppTheme.textMuted,
                ),
              ),
            ),
            if (onShowGuide != null) ...[
              InkWell(
                onTap: onShowGuide,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark,
                    border: Border.all(color: AppTheme.amberAccent, width: 1.2),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.help_outline,
                          size: 12, color: AppTheme.amberAccent),
                      SizedBox(width: 2),
                      Text(
                        '?',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.amberAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 4),
            ],
            InkWell(
              onTap: canUndo ? onUndo : null,
              child: Opacity(
                opacity: canUndo ? 1.0 : 0.4,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppTheme.bgDark,
                    border: Border.all(color: AppTheme.cyanAccent, width: 1.2),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.undo, size: 12, color: AppTheme.cyanAccent),
                      SizedBox(width: 3),
                      Text(
                        'UNDO',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 9,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.cyanAccent,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(children: [for (final f in topRow) buildFaceButton(f)]),
        Row(children: [for (final f in bottomRow) buildFaceButton(f)]),
      ],
    );
  }
}
