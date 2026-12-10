import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/theme.dart';
import 'game_controller.dart';
import 'game_state.dart';
import 'maze/level_definition.dart';
import 'mechanics/dice_effect.dart';
import 'sprite_atlas.dart';

/// Crisp retro pixel-style 2D canvas renderer for Loop Dice Maze.
/// Renders PNG sprites via [sprites] with `FilterQuality.none`, and falls back
/// seamlessly to primitive Canvas shapes if any sprite is missing.
class GameRenderer extends CustomPainter {
  GameRenderer({
    required this.controller,
    this.sprites,
  }) : super(repaint: controller);

  final GameController controller;
  final SpriteAtlas? sprites;

  @override
  void paint(Canvas canvas, Size size) {
    final level = controller.level;
    final bgPaint = Paint()
      ..color = AppTheme.bgDark
      ..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (size.width <= 0 || size.height <= 0) return;

    // Uniform scale preserving square tile proportions, centered in viewport.
    final padding = 8.0;
    final availW = math.max(1.0, size.width - padding * 2);
    final availH = math.max(1.0, size.height - padding * 2);
    final tilePx = math.min(availW / level.width, availH / level.height);
    final boardW = level.width * tilePx;
    final boardH = level.height * tilePx;
    final ox = (size.width - boardW) / 2.0;
    final oy = (size.height - boardH) / 2.0;

    Rect toScreen(MazeRect r) => Rect.fromLTWH(
          ox + r.x * tilePx,
          oy + r.y * tilePx,
          r.w * tilePx,
          r.h * tilePx,
        );

    Offset toScreenPt(double gx, double gy) =>
        Offset(ox + gx * tilePx, oy + gy * tilePx);

    final simTime = controller.simulationTimeSeconds;
    final p = Paint()..isAntiAlias = false;
    final spritePaint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;

    final floorAImg = sprites?[SpriteAssetPaths.tileFloorA];
    final floorBImg = sprites?[SpriteAssetPaths.tileFloorB];

    // 1. Checkerboard lab floor
    for (var y = 0; y < level.height; y++) {
      for (var x = 0; x < level.width; x++) {
        final cellRect = Rect.fromLTWH(
          ox + x * tilePx,
          oy + y * tilePx,
          tilePx + 0.4,
          tilePx + 0.4,
        );
        final floorImg = (x + y).isEven ? floorAImg : floorBImg;
        if (floorImg != null) {
          _drawSprite(canvas, floorImg, cellRect, spritePaint);
        } else {
          p.color = (x + y).isEven ? AppTheme.floorA : AppTheme.floorB;
          canvas.drawRect(cellRect, p);

          // Subtle pixel rivet dot in floor tiles
          if (tilePx >= 14) {
            p.color = const Color(0xFF252D40);
            final dotSize = math.max(1.5, tilePx * 0.08);
            canvas.drawRect(
              Rect.fromLTWH(
                ox + (x + 0.12) * tilePx,
                oy + (y + 0.12) * tilePx,
                dotSize,
                dotSize,
              ),
              p,
            );
          }
        }
      }
    }

    // 2. Spawn pad
    final spawnR = toScreen(level.spawnRect);
    final spawnImg = sprites?[SpriteAssetPaths.tileSpawn];
    if (spawnImg != null) {
      _drawSprite(canvas, spawnImg, spawnR, spritePaint);
    } else {
      p.color = const Color(0xFF1F3B34);
      canvas.drawRect(spawnR.deflate(tilePx * 0.08), p);
      _drawPixelBorder(
        canvas,
        spawnR.deflate(tilePx * 0.08),
        AppTheme.greenAccent,
        1.5,
      );
    }

    // 3. Exit portal
    final exitR = toScreen(level.exitRect);
    final pulse = 0.55 + 0.45 * math.sin(simTime * 5.0);
    final exitImg = sprites?[SpriteAssetPaths.tileExit];
    if (exitImg != null) {
      _drawSprite(canvas, exitImg, exitR, spritePaint);
      p.color = AppTheme.greenAccent.withValues(alpha: 0.08 + 0.12 * pulse);
      canvas.drawRect(exitR.deflate(tilePx * 0.08), p);
    } else {
      p.color = AppTheme.greenAccent.withValues(alpha: 0.18 + 0.14 * pulse);
      canvas.drawRect(exitR, p);
      _drawPixelBorder(
        canvas,
        exitR.deflate(tilePx * 0.08),
        AppTheme.greenAccent,
        2.0,
      );
    }
    _drawCenteredText(
      canvas,
      'EXIT',
      exitR.center,
      AppTheme.greenAccent,
      math.max(8.0, tilePx * 0.25),
    );

    // 4. Directional arrow tiles
    final arrowImg = sprites?[SpriteAssetPaths.tileArrowRight];
    for (final arrow in level.arrows) {
      final r = toScreen(arrow.rect);
      if (arrowImg != null) {
        p.color = const Color(0xFF1A2F4A);
        canvas.drawRect(r.deflate(1), p);
        _drawPixelBorder(canvas, r.deflate(1), const Color(0xFF38BDF8), 1.2);
        final iconSide = math.min(r.width, r.height);
        canvas.save();
        canvas.translate(r.center.dx, r.center.dy);
        canvas.rotate(arrow.angleDegrees * math.pi / 180.0);
        _drawSprite(
          canvas,
          arrowImg,
          Rect.fromCenter(center: Offset.zero, width: iconSide, height: iconSide),
          spritePaint,
        );
        canvas.restore();
      } else {
        p.color = const Color(0xFF1A2F4A);
        canvas.drawRect(r.deflate(1), p);
        _drawPixelBorder(canvas, r.deflate(1), const Color(0xFF38BDF8), 1.2);
        _drawArrowChevron(
          canvas,
          r.center,
          tilePx * 0.3,
          arrow.angleDegrees,
          simTime,
        );
      }
    }

    // 5. Pits
    final pitImg = sprites?[SpriteAssetPaths.tilePit];
    for (final pit in level.pits) {
      final r = toScreen(pit.rect);
      if (pitImg != null) {
        _drawTiledSprite(canvas, pitImg, pit.rect, toScreen, spritePaint);
      } else {
        p.color = const Color(0xFF06070B);
        canvas.drawRect(r, p);
        _drawPixelBorder(canvas, r.deflate(1), const Color(0xFF3F2329), 2.0);
        p.color = const Color(0xFF1A1015);
        canvas.drawRect(r.deflate(tilePx * 0.22), p);
      }
    }

    // 6. Checkpoints
    final cpIdleImg = sprites?[SpriteAssetPaths.tileCheckpointIdle];
    final cpActiveImg = sprites?[SpriteAssetPaths.tileCheckpointActive];
    for (final cp in level.checkpoints) {
      final r = toScreen(cp.rect);
      final isActive = controller.activeCheckpointId == cp.id;
      final cpImg = isActive ? cpActiveImg : cpIdleImg;
      final color = isActive ? AppTheme.greenAccent : AppTheme.cyanAccent;
      if (cpImg != null) {
        _drawSprite(canvas, cpImg, r, spritePaint);
      } else {
        p.color = color.withValues(alpha: isActive ? 0.28 : 0.14);
        canvas.drawRect(r.deflate(tilePx * 0.1), p);
        _drawPixelBorder(canvas, r.deflate(tilePx * 0.1), color, 1.8);
      }
      _drawCenteredText(
        canvas,
        'CP',
        r.center,
        color,
        math.max(8.0, tilePx * 0.26),
      );
    }

    // 7. Dice Triggers
    final diceTrImg = sprites?[SpriteAssetPaths.tileDiceTrigger];
    for (final tr in level.diceTriggers) {
      final r = toScreen(tr.rect);
      final isRun2 = controller.phase == RunPhase.run2Ghost;
      final accent = tr.mode == DiceTriggerMode.fixed
          ? tr.fixedEffect.color
          : AppTheme.amberAccent;
      if (diceTrImg != null) {
        _drawSprite(
          canvas,
          diceTrImg,
          r,
          spritePaint,
          opacity: isRun2 ? 1.0 : 0.45,
        );
        if (tr.mode == DiceTriggerMode.fixed) {
          _drawPixelBorder(
            canvas,
            r.deflate(tilePx * 0.08),
            accent.withValues(alpha: isRun2 ? 0.95 : 0.4),
            1.6,
          );
        }
      } else {
        p.color = accent.withValues(alpha: isRun2 ? 0.22 : 0.09);
        canvas.drawRect(r.deflate(tilePx * 0.1), p);
        _drawPixelBorder(
          canvas,
          r.deflate(tilePx * 0.1),
          accent.withValues(alpha: isRun2 ? 0.95 : 0.4),
          1.8,
        );
        _drawDiceGlyph(
          canvas,
          r.center,
          tilePx * 0.26,
          accent.withValues(alpha: isRun2 ? 1.0 : 0.45),
        );
      }
    }

    // 8. Pressure plates
    final plateIdleImg = sprites?[SpriteAssetPaths.tilePlateIdle];
    final platePressedImg = sprites?[SpriteAssetPaths.tilePlatePressed];
    final plateHeavyImg = sprites?[SpriteAssetPaths.tilePlateHeavy];
    for (final plate in level.plates) {
      final state = controller.plateStates[plate.id];
      final pressed = state?.isPressed ?? false;
      final isHeavy = plate.minWeight > 1.0;
      final r = toScreen(plate.rect);
      final activeColor = isHeavy ? AppTheme.redAccent : AppTheme.amberAccent;
      final plateImg = pressed
          ? platePressedImg
          : (isHeavy ? (plateHeavyImg ?? plateIdleImg) : plateIdleImg);

      if (plateImg != null) {
        _drawSprite(canvas, plateImg, r, spritePaint);
        if (isHeavy && pressed) {
          _drawPixelBorder(canvas, r.deflate(tilePx * 0.06), activeColor, 2.0);
        }
      } else {
        p.color = pressed
            ? activeColor.withValues(alpha: 0.45)
            : activeColor.withValues(alpha: 0.15);
        canvas.drawRect(r.deflate(tilePx * 0.08), p);
        _drawPixelBorder(
          canvas,
          r.deflate(tilePx * 0.08),
          activeColor,
          pressed ? 2.5 : 1.5,
        );
      }

      final label = plate.label ?? (isHeavy ? 'HVY' : plate.id);
      _drawCenteredText(
        canvas,
        label,
        r.center,
        pressed ? Colors.white : activeColor,
        math.max(7.5, tilePx * 0.22),
      );

      // Dwell indicator bar during Run 1 if requiredDwellSeconds > 0
      if (controller.phase == RunPhase.run1Recording &&
          plate.requiredDwellSeconds > 0 &&
          state != null) {
        final ratio =
            (state.maxRecordedDwellSeconds / plate.requiredDwellSeconds)
                .clamp(0.0, 1.0);
        final barBg = Rect.fromLTWH(
          r.left + tilePx * 0.12,
          r.bottom - tilePx * 0.18,
          r.width - tilePx * 0.24,
          math.max(3.0, tilePx * 0.1),
        );
        p.color = const Color(0xFF0E1117);
        canvas.drawRect(barBg, p);
        p.color = ratio >= 1.0 ? AppTheme.greenAccent : AppTheme.amberAccent;
        canvas.drawRect(
          Rect.fromLTWH(barBg.left, barBg.top, barBg.width * ratio, barBg.height),
          p,
        );
      }
    }

    // 9. Doors
    final doorClosedImg = sprites?[SpriteAssetPaths.tileDoorClosed];
    final doorOpenImg = sprites?[SpriteAssetPaths.tileDoorOpen];
    for (final door in level.doors) {
      final state = controller.doorStates[door.id];
      final isOpen = state?.isOpen ?? false;
      final r = toScreen(door.rect);
      if (isOpen) {
        if (doorOpenImg != null) {
          _drawSprite(canvas, doorOpenImg, r, spritePaint);
        } else {
          p.color = AppTheme.greenAccent.withValues(alpha: 0.12);
          canvas.drawRect(r, p);
          _drawPixelBorder(
            canvas,
            r.deflate(1),
            AppTheme.greenAccent.withValues(alpha: 0.55),
            1.2,
          );
        }
      } else {
        if (doorClosedImg != null) {
          _drawSprite(canvas, doorClosedImg, r, spritePaint);
          if (door.phaseCompatible) {
            p.color = AppTheme.purpleAccent.withValues(alpha: 0.35);
            canvas.drawRect(r, p);
            _drawPixelBorder(canvas, r.deflate(1), AppTheme.purpleAccent, 2.0);
          }
        } else {
          p.color = door.phaseCompatible
              ? const Color(0xFF6B21A8)
              : const Color(0xFF92400E);
          canvas.drawRect(r, p);
          _drawPixelBorder(
            canvas,
            r.deflate(1),
            door.phaseCompatible ? AppTheme.purpleAccent : AppTheme.orangeAccent,
            2.0,
          );
        }
        _drawCenteredText(
          canvas,
          door.id,
          r.center,
          AppTheme.textPrimary,
          math.max(7.5, tilePx * 0.24),
        );
      }
    }

    // 10. Tripwires
    final twImg = sprites?[SpriteAssetPaths.tileTripwire];
    final twLowImg = sprites?[SpriteAssetPaths.tileTripwireLow];
    for (final tw in level.tripwires) {
      final r = toScreen(tw.rect);
      final bypassed =
          tw.lowSensor && controller.activeEffect == DiceEffect.shrink;
      final wireImg = tw.lowSensor ? (twLowImg ?? twImg) : twImg;
      if (wireImg != null) {
        _drawSprite(
          canvas,
          wireImg,
          r,
          spritePaint,
          opacity: bypassed ? 0.25 : 0.92,
        );
      } else {
        final wireColor = tw.action == TripwireAction.openDoor
            ? AppTheme.cyanAccent
            : AppTheme.redAccent;
        p.color = wireColor.withValues(alpha: bypassed ? 0.25 : 0.85);
        if (tw.lowSensor) {
          final midY = r.center.dy;
          final dashW = math.max(3.0, tilePx * 0.18);
          for (var x = r.left; x < r.right; x += dashW * 1.6) {
            canvas.drawRect(
              Rect.fromLTWH(x, midY - 1.5, math.min(dashW, r.right - x), 3.0),
              p,
            );
          }
        } else {
          canvas.drawRect(r, p);
        }
      }
    }

    // 11. Recorded Run 1 breadcrumb trail (subtle path in Run 1 & Run 2)
    final samples = controller.phase == RunPhase.run1Recording
        ? controller.recorder.samples
        : controller.run1Timeline?.samples;
    if (samples != null && samples.length > 1) {
      p.color = controller.phase == RunPhase.run1Recording
          ? AppTheme.cyanAccent.withValues(alpha: 0.22)
          : AppTheme.cyanAccent.withValues(alpha: 0.14);
      final dotR = math.max(1.5, tilePx * 0.05);
      for (var i = 0; i < samples.length; i += 8) {
        final pt = toScreenPt(samples[i].x, samples[i].y);
        canvas.drawRect(
          Rect.fromCenter(center: pt, width: dotR * 2, height: dotR * 2),
          p,
        );
      }
    }

    // 12. Moving walls
    final movingWallImg = sprites?[SpriteAssetPaths.tileMovingWall];
    for (final mw in level.movingWalls) {
      final startC = toScreen(mw.rect).center;
      final endC = toScreenPt(mw.toX + mw.rect.w / 2, mw.toY + mw.rect.h / 2);
      final trackPaint = Paint()
        ..color = AppTheme.orangeAccent.withValues(alpha: 0.35)
        ..strokeWidth = 2.0
        ..isAntiAlias = false;
      canvas.drawLine(startC, endC, trackPaint);

      final curRect = toScreen(mw.rectAtTime(simTime));
      if (movingWallImg != null) {
        _drawSprite(canvas, movingWallImg, curRect, spritePaint);
      } else {
        p.color = const Color(0xFFB45309);
        canvas.drawRect(curRect, p);
        _drawPixelBorder(canvas, curRect, AppTheme.orangeAccent, 2.0);
      }
    }

    // 13. Static walls & Phase barriers
    final phaseActive = controller.activeEffect == DiceEffect.phase;
    final wallImg = sprites?[SpriteAssetPaths.tileWall];
    final barrierImg = sprites?[SpriteAssetPaths.tileBarrierPhase];
    for (final wall in level.walls) {
      final r = toScreen(wall.rect);
      if (wall.isBarrier) {
        if (barrierImg != null) {
          _drawTiledSprite(
            canvas,
            barrierImg,
            wall.rect,
            toScreen,
            spritePaint,
            opacity: phaseActive ? 0.3 : 0.9,
          );
        } else {
          p.color = phaseActive
              ? AppTheme.purpleAccent.withValues(alpha: 0.18)
              : AppTheme.purpleAccent.withValues(alpha: 0.55);
          canvas.drawRect(r, p);
          _drawPixelBorder(
            canvas,
            r,
            AppTheme.purpleAccent.withValues(alpha: phaseActive ? 0.5 : 1.0),
            2.0,
          );
        }
      } else if (wallImg != null) {
        _drawTiledSprite(canvas, wallImg, wall.rect, toScreen, spritePaint);
      } else {
        // Pixel-bevel lab wall
        p.color = AppTheme.wallBody;
        canvas.drawRect(r, p);
        p.color = AppTheme.wallTop;
        canvas.drawRect(
          Rect.fromLTWH(r.left, r.top, r.width, math.max(2.0, r.height * 0.18)),
          p,
        );
        p.color = AppTheme.wallShadow;
        canvas.drawRect(
          Rect.fromLTWH(
            r.left,
            r.bottom - math.max(2.0, r.height * 0.16),
            r.width,
            math.max(2.0, r.height * 0.16),
          ),
          p,
        );
      }
    }

    // 14. Ghost (Run 2)
    final ghostImg = sprites?[SpriteAssetPaths.actorGhost];
    if (controller.phase == RunPhase.run2Ghost) {
      final gs = controller.ghostPlayer?.currentSample;
      if (gs != null) {
        final gp = toScreenPt(gs.x, gs.y);
        final gr = gs.radius * tilePx;
        if (ghostImg != null) {
          _drawSprite(
            canvas,
            ghostImg,
            Rect.fromCircle(center: gp, radius: gr),
            spritePaint,
            opacity: 0.78,
          );
        } else {
          _drawCreature(
            canvas: canvas,
            center: gp,
            radius: gr,
            bodyColor: AppTheme.cyanAccent.withValues(alpha: 0.35),
            borderColor: AppTheme.cyanAccent.withValues(alpha: 0.85),
            facingX: 0,
            facingY: 1,
            isGhost: true,
            effect: DiceEffect.none,
            simTime: simTime,
          );
        }
      }
    }

    // 15. Player Ball creature
    final bp = toScreenPt(controller.ball.x, controller.ball.y);
    final br = controller.ball.radius * tilePx;
    final eff = controller.activeEffect;
    final ballImg = sprites?.ballFor(eff);
    if (ballImg != null) {
      if (eff != DiceEffect.none) {
        final auraPaint = Paint()
          ..color = eff.color.withValues(alpha: 0.25 + 0.08 * math.sin(simTime * 6))
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.0, br * 0.24)
          ..isAntiAlias = false;
        canvas.drawCircle(bp, br * 1.22, auraPaint);
      }
      _drawSprite(
        canvas,
        ballImg,
        Rect.fromCircle(center: bp, radius: br),
        spritePaint,
        opacity: eff == DiceEffect.phase ? 0.85 : 1.0,
      );
    } else {
      _drawCreature(
        canvas: canvas,
        center: bp,
        radius: br,
        bodyColor: eff.color,
        borderColor:
            Colors.white.withValues(alpha: eff == DiceEffect.phase ? 0.6 : 0.92),
        facingX: controller.ball.facingX,
        facingY: controller.ball.facingY,
        isGhost: false,
        effect: eff,
        simTime: simTime,
      );
    }

    // 16. Outer board pixel frame
    _drawPixelBorder(
      canvas,
      Rect.fromLTWH(ox, oy, boardW, boardH),
      AppTheme.panelBorder,
      2.0,
    );

    // 17. Flash feedback overlay
    if (controller.flashTimer > 0) {
      p.color = AppTheme.redAccent.withValues(
        alpha: (controller.flashTimer * 0.8).clamp(0.0, 0.3),
      );
      canvas.drawRect(Offset.zero & size, p);
    }
  }

  void _drawSprite(
    Canvas canvas,
    ui.Image image,
    Rect dst,
    Paint paint, {
    double opacity = 1.0,
  }) {
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    paint.color = Color.fromRGBO(255, 255, 255, opacity.clamp(0.0, 1.0));
    canvas.drawImageRect(image, src, dst, paint);
  }

  void _drawTiledSprite(
    Canvas canvas,
    ui.Image image,
    MazeRect gridRect,
    Rect Function(MazeRect) toScreen,
    Paint paint, {
    double opacity = 1.0,
  }) {
    final dst = toScreen(gridRect);
    if (gridRect.w <= 1.05 && gridRect.h <= 1.05) {
      _drawSprite(canvas, image, dst, paint, opacity: opacity);
      return;
    }

    canvas.save();
    canvas.clipRect(dst);
    final cols = gridRect.w.ceil();
    final rows = gridRect.h.ceil();
    for (var dy = 0; dy < rows; dy++) {
      for (var dx = 0; dx < cols; dx++) {
        final cell = toScreen(
          MazeRect(
            gridRect.x + dx,
            gridRect.y + dy,
            1.0,
            1.0,
          ),
        );
        // Tiny overlap prevents hairline seams at non-integer device scales.
        _drawSprite(
          canvas,
          image,
          Rect.fromLTWH(cell.left, cell.top, cell.width + 0.4, cell.height + 0.4),
          paint,
          opacity: opacity,
        );
      }
    }
    canvas.restore();
  }

  void _drawCreature({
    required Canvas canvas,
    required Offset center,
    required double radius,
    required Color bodyColor,
    required Color borderColor,
    required double facingX,
    required double facingY,
    required bool isGhost,
    required DiceEffect effect,
    required double simTime,
  }) {
    final bodyPaint = Paint()
      ..color = bodyColor
      ..isAntiAlias = true;
    final rimPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1.5, radius * 0.16)
      ..isAntiAlias = true;

    // Effect aura
    if (!isGhost && effect != DiceEffect.none) {
      final auraPaint = Paint()
        ..color = effect.color.withValues(alpha: 0.22 + 0.08 * math.sin(simTime * 6))
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.0, radius * 0.28);
      canvas.drawCircle(center, radius * 1.28, auraPaint);
    }

    canvas.drawCircle(center, radius, bodyPaint);
    canvas.drawCircle(center, radius, rimPaint);

    // Cute pixel eyes oriented along movement direction
    final eyeSpread = radius * 0.34;
    final lookOffset = Offset(facingX * radius * 0.22, facingY * radius * 0.22);
    final eyeR = math.max(1.4, radius * 0.18);
    final eyePaint = Paint()
      ..color = isGhost ? Colors.white.withValues(alpha: 0.8) : const Color(0xFF0B0E14);

    canvas.drawCircle(
      center + lookOffset + Offset(-eyeSpread, -radius * 0.08),
      eyeR,
      eyePaint,
    );
    canvas.drawCircle(
      center + lookOffset + Offset(eyeSpread, -radius * 0.08),
      eyeR,
      eyePaint,
    );
  }

  void _drawPixelBorder(Canvas canvas, Rect rect, Color color, double width) {
    final border = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = false;
    canvas.drawRect(rect, border);
  }

  void _drawArrowChevron(
    Canvas canvas,
    Offset center,
    double size,
    double angleDeg,
    double simTime,
  ) {
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angleDeg * math.pi / 180.0);
    final shift = ((simTime * 2.0) % 1.0 - 0.5) * size * 0.4;
    final arrowPaint = Paint()
      ..color = const Color(0xFF38BDF8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(2.0, size * 0.28)
      ..strokeCap = StrokeCap.square;
    final path = Path()
      ..moveTo(-size * 0.4 + shift, -size * 0.5)
      ..lineTo(size * 0.25 + shift, 0)
      ..lineTo(-size * 0.4 + shift, size * 0.5);
    canvas.drawPath(path, arrowPaint);
    canvas.restore();
  }

  void _drawDiceGlyph(Canvas canvas, Offset center, double halfSize, Color color) {
    final r = Rect.fromCenter(
      center: center,
      width: halfSize * 2,
      height: halfSize * 2,
    );
    _drawPixelBorder(canvas, r, color, 1.6);
    final pipPaint = Paint()..color = color;
    final pr = math.max(1.2, halfSize * 0.2);
    canvas.drawCircle(center + Offset(-halfSize * 0.42, -halfSize * 0.42), pr, pipPaint);
    canvas.drawCircle(center, pr, pipPaint);
    canvas.drawCircle(center + Offset(halfSize * 0.42, halfSize * 0.42), pr, pipPaint);
  }

  void _drawCenteredText(
    Canvas canvas,
    String text,
    Offset center,
    Color color,
    double fontSize,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: fontSize,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant GameRenderer oldDelegate) =>
      oldDelegate.controller != controller || oldDelegate.sprites != sprites;
}
