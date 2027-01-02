import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/theme.dart';
import 'game_controller.dart';
import 'game_state.dart';
import 'maze/level_definition.dart';
import 'mechanics/dice_effect.dart';
import 'physics/collision_system.dart';
import 'sprite_atlas.dart';

/// Pinch-to-zoom and camera-follow viewport controller for [GameRenderer].
class GameCamera extends ChangeNotifier {
  static const double minZoom = 1.0;
  static const double maxZoom = 3.5;

  double _zoom = 1.0;
  double _panX = 0.0;
  double _panY = 0.0;

  double get zoom => _zoom;
  double get panX => _panX;
  double get panY => _panY;
  bool get isZoomed => _zoom > 1.01;
  bool get hasManualPan => _panX.abs() > 0.05 || _panY.abs() > 0.05;

  ({double tilePx, double ox, double oy}) resolveTransform({
    required Size viewportSize,
    required LevelDefinition level,
    required double focusX,
    required double focusY,
  }) {
    const padding = 8.0;
    final availW = math.max(1.0, viewportSize.width - padding * 2);
    final availH = math.max(1.0, viewportSize.height - padding * 2);
    final baseTilePx = math.min(availW / level.width, availH / level.height);
    final tilePx = baseTilePx * _zoom;
    final boardW = level.width * tilePx;
    final boardH = level.height * tilePx;

    if (!isZoomed) {
      return (
        tilePx: tilePx,
        ox: (viewportSize.width - boardW) / 2.0,
        oy: (viewportSize.height - boardH) / 2.0,
      );
    }

    final targetX = (focusX + _panX).clamp(0.0, level.width.toDouble());
    final targetY = (focusY + _panY).clamp(0.0, level.height.toDouble());

    final ox = boardW <= viewportSize.width
        ? (viewportSize.width - boardW) / 2.0
        : (viewportSize.width / 2.0 - targetX * tilePx).clamp(
            viewportSize.width - boardW - padding,
            padding,
          );
    final oy = boardH <= viewportSize.height
        ? (viewportSize.height - boardH) / 2.0
        : (viewportSize.height / 2.0 - targetY * tilePx).clamp(
            viewportSize.height - boardH - padding,
            padding,
          );
    return (tilePx: tilePx, ox: ox, oy: oy);
  }

  void applyPinchAndPan({
    required Size viewportSize,
    required LevelDefinition level,
    required double scaleFactor,
    required Offset panDeltaScreen,
  }) {
    const padding = 8.0;
    final availW = math.max(1.0, viewportSize.width - padding * 2);
    final availH = math.max(1.0, viewportSize.height - padding * 2);
    final baseTilePx = math.min(availW / level.width, availH / level.height);

    final nextZoom = (_zoom * scaleFactor).clamp(minZoom, maxZoom);
    final tilePx = math.max(1.0, baseTilePx * nextZoom);
    _zoom = nextZoom;

    if (!isZoomed) {
      _panX = 0.0;
      _panY = 0.0;
    } else {
      final maxPanX = level.width.toDouble();
      final maxPanY = level.height.toDouble();
      _panX = (_panX - panDeltaScreen.dx / tilePx).clamp(-maxPanX, maxPanX);
      _panY = (_panY - panDeltaScreen.dy / tilePx).clamp(-maxPanY, maxPanY);
    }
    notifyListeners();
  }

  void centerOnBall() {
    if (_panX == 0.0 && _panY == 0.0) return;
    _panX = 0.0;
    _panY = 0.0;
    notifyListeners();
  }

  void reset() {
    if (_zoom == 1.0 && _panX == 0.0 && _panY == 0.0) return;
    _zoom = 1.0;
    _panX = 0.0;
    _panY = 0.0;
    notifyListeners();
  }
}

/// Crisp retro pixel-style 2D canvas renderer for Loop Dice Maze.
/// Renders PNG sprites via [sprites] with `FilterQuality.none`, and falls back
/// seamlessly to primitive Canvas shapes if any sprite is missing.
class GameRenderer extends CustomPainter {
  GameRenderer({
    required this.controller,
    this.camera,
    this.sprites,
    this.showCollisionDebug = false,
  }) : super(
          repaint: camera == null
              ? controller
              : Listenable.merge([controller, camera]),
        );

  final GameController controller;
  final GameCamera? camera;
  final SpriteAtlas? sprites;
  final bool showCollisionDebug;

  @override
  void paint(Canvas canvas, Size size) {
    final level = controller.level;
    final bgPaint = Paint()
      ..color = AppTheme.bgDark
      ..isAntiAlias = false;
    canvas.drawRect(Offset.zero & size, bgPaint);

    if (size.width <= 0 || size.height <= 0) return;

    // Uniform scale preserving square tile proportions, supporting pinch zoom & camera follow.
    final transform = camera?.resolveTransform(
          viewportSize: size,
          level: level,
          focusX: controller.ball.x,
          focusY: controller.ball.y,
        ) ??
        () {
          const padding = 8.0;
          final availW = math.max(1.0, size.width - padding * 2);
          final availH = math.max(1.0, size.height - padding * 2);
          final tilePx = math.min(availW / level.width, availH / level.height);
          final boardW = level.width * tilePx;
          final boardH = level.height * tilePx;
          return (
            tilePx: tilePx,
            ox: (size.width - boardW) / 2.0,
            oy: (size.height - boardH) / 2.0,
          );
        }();
    final tilePx = transform.tilePx;
    final boardW = level.width * tilePx;
    final boardH = level.height * tilePx;
    final ox = transform.ox;
    final oy = transform.oy;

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

    // 4. Directional arrow tiles (supports plate-driven rotation & disable)
    final arrowImg = sprites?[SpriteAssetPaths.tileArrowRight];
    for (final arrow in level.arrows) {
      if (!controller.isObjectActiveInCurrentPhase(arrow.runAvailability)) {
        continue;
      }
      final disabled = controller.isTargetDisabled(arrow.id);
      final angleDeg = controller.effectiveArrowAngle(arrow);
      final r = toScreen(arrow.rect);
      if (arrowImg != null) {
        p.color = const Color(0xFF1A2F4A).withValues(alpha: disabled ? 0.3 : 1.0);
        canvas.drawRect(r.deflate(1), p);
        _drawPixelBorder(
          canvas,
          r.deflate(1),
          const Color(0xFF38BDF8).withValues(alpha: disabled ? 0.25 : 1.0),
          1.2,
        );
        final iconSide = math.min(r.width, r.height);
        canvas.save();
        canvas.translate(r.center.dx, r.center.dy);
        canvas.rotate(angleDeg * math.pi / 180.0);
        _drawSprite(
          canvas,
          arrowImg,
          Rect.fromCenter(center: Offset.zero, width: iconSide, height: iconSide),
          spritePaint,
          opacity: disabled ? 0.22 : 1.0,
        );
        canvas.restore();
      } else {
        p.color = const Color(0xFF1A2F4A).withValues(alpha: disabled ? 0.3 : 1.0);
        canvas.drawRect(r.deflate(1), p);
        _drawPixelBorder(
          canvas,
          r.deflate(1),
          const Color(0xFF38BDF8).withValues(alpha: disabled ? 0.25 : 1.0),
          1.2,
        );
        if (!disabled) {
          _drawArrowChevron(
            canvas,
            r.center,
            tilePx * 0.3,
            angleDeg,
            simTime,
          );
        }
      }
    }

    // 5. Pits
    final pitImg = sprites?[SpriteAssetPaths.tilePit];
    for (final pit in level.pits) {
      if (!controller.isObjectActiveInCurrentPhase(pit.runAvailability)) {
        continue;
      }
      final disabled = controller.isTargetDisabled(pit.id);
      final r = toScreen(pit.rect);
      if (disabled) {
        p.color = AppTheme.greenAccent.withValues(alpha: 0.12);
        canvas.drawRect(r, p);
        _drawPixelBorder(
          canvas,
          r.deflate(1),
          AppTheme.greenAccent.withValues(alpha: 0.45),
          1.5,
        );
        continue;
      }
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
      if (!controller.isObjectActiveInCurrentPhase(cp.runAvailability)) {
        continue;
      }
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

    // 7. Player-placed & Authored Dice Tiles
    final diceTrImg = sprites?[SpriteAssetPaths.tileDiceTrigger];
    final isRun2 = controller.phase == RunPhase.run2Ghost;
    for (final tile in level.diceTiles) {
      if (!controller.isObjectActiveInCurrentPhase(tile.runAvailability)) {
        continue;
      }
      final consumed =
          isRun2 && tile.triggerOnce && controller.isAuthoredDiceConsumed(tile.id);
      final r = toScreen(tile.rect);
      final accent = tile.effect.color;
      final alpha = !isRun2 ? 0.68 : (consumed ? 0.25 : 0.95);
      if (diceTrImg != null) {
        _drawSprite(canvas, diceTrImg, r, spritePaint, opacity: alpha);
      } else {
        p.color = accent.withValues(alpha: isRun2 ? (consumed ? 0.08 : 0.26) : 0.16);
        canvas.drawRect(r.deflate(tilePx * 0.08), p);
      }
      _drawPixelBorder(
        canvas,
        r.deflate(tilePx * 0.07),
        accent.withValues(alpha: alpha),
        2.0,
      );
      _drawCenteredText(
        canvas,
        '${tile.effect.pipCount}',
        r.center,
        accent.withValues(alpha: alpha),
        math.max(9.0, tilePx * 0.34),
      );
    }
    for (final tile in controller.activePlacedDiceTiles) {
      final tileRect = MazeRect(
        tile.tileX.toDouble(),
        tile.tileY.toDouble(),
        1.0,
        1.0,
      );
      final r = toScreen(tileRect);
      final accent = tile.effect.color;
      if (diceTrImg != null) {
        _drawSprite(
          canvas,
          diceTrImg,
          r,
          spritePaint,
          opacity: isRun2 ? 0.95 : 0.72,
        );
      } else {
        p.color = accent.withValues(alpha: isRun2 ? 0.24 : 0.16);
        canvas.drawRect(r.deflate(tilePx * 0.1), p);
      }
      _drawPixelBorder(
        canvas,
        r.deflate(tilePx * 0.08),
        accent,
        2.0,
      );
      _drawCenteredText(
        canvas,
        '${tile.face}',
        r.center,
        accent,
        math.max(9.0, tilePx * 0.34),
      );
    }

    // 8. Pressure plates
    final plateIdleImg = sprites?[SpriteAssetPaths.tilePlateIdle];
    final platePressedImg = sprites?[SpriteAssetPaths.tilePlatePressed];
    final plateHeavyImg = sprites?[SpriteAssetPaths.tilePlateHeavy];
    for (final plate in level.plates) {
      if (!controller.isObjectActiveInCurrentPhase(plate.runAvailability)) {
        continue;
      }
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

      // Temporary highlight when a linked multi-trigger plate is pressed
      final hl = controller.objectHighlightIntensity(plate.id);
      if (hl > 0.0) {
        final pulseGlow = 0.55 + 0.45 * math.sin(simTime * 10.0);
        final hlAlpha = (hl * pulseGlow).clamp(0.0, 1.0);
        final hr = r.inflate(tilePx * 0.08);
        p.color = const Color(0xFFFFEB3B).withValues(alpha: 0.18 * hlAlpha);
        canvas.drawRect(hr, p);
        _drawPixelBorder(
          canvas,
          hr,
          Color.lerp(AppTheme.cyanAccent, const Color(0xFFFFEB3B), pulseGlow)!
              .withValues(alpha: hlAlpha),
          2.6,
        );
      }

      // Timed effect countdown bar (shows remaining active duration)
      if (plate.durationMode == PlateDurationMode.timed &&
          plate.effectDurationSeconds > 0 &&
          state != null &&
          state.timedEffectRemainingSeconds > 0.0) {
        final ratio =
            (state.timedEffectRemainingSeconds / plate.effectDurationSeconds)
                .clamp(0.0, 1.0);
        final barBg = Rect.fromLTWH(
          r.left + tilePx * 0.10,
          r.top + tilePx * 0.08,
          r.width - tilePx * 0.20,
          math.max(3.0, tilePx * 0.10),
        );
        p.color = const Color(0xFF0E1117);
        canvas.drawRect(barBg, p);
        p.color = ratio > 0.35 ? AppTheme.cyanAccent : AppTheme.amberAccent;
        canvas.drawRect(
          Rect.fromLTWH(barBg.left, barBg.top, barBg.width * ratio, barBg.height),
          p,
        );
      }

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
      if (!controller.isObjectActiveInCurrentPhase(door.runAvailability)) {
        continue;
      }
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
      }
      final doorHl = controller.objectHighlightIntensity(door.id);
      if (doorHl > 0.0) {
        final pulseGlow = 0.55 + 0.45 * math.sin(simTime * 10.0);
        _drawPixelBorder(
          canvas,
          r.inflate(2.0),
          const Color(0xFFFFEB3B).withValues(alpha: doorHl * pulseGlow),
          2.2,
        );
      }
    }

    // 10. Tripwires (Shrink is immune to all tripwires)
    final twImg = sprites?[SpriteAssetPaths.tileTripwire];
    final twLowImg = sprites?[SpriteAssetPaths.tileTripwireLow];
    for (final tw in level.tripwires) {
      if (!controller.isObjectActiveInCurrentPhase(tw.runAvailability)) {
        continue;
      }
      final disabled = controller.isTargetDisabled(tw.id);
      final r = toScreen(tw.rect);
      final bypassed = disabled || controller.activeEffect == DiceEffect.shrink;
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
      final twHl = controller.objectHighlightIntensity(tw.id);
      if (twHl > 0.0) {
        final pulseGlow = 0.55 + 0.45 * math.sin(simTime * 10.0);
        final hr = r.inflate(math.max(3.5, tilePx * 0.12));
        p.color = AppTheme.cyanAccent.withValues(alpha: 0.22 * twHl * pulseGlow);
        canvas.drawRect(hr, p);
        _drawPixelBorder(
          canvas,
          hr,
          Color.lerp(AppTheme.cyanAccent, const Color(0xFFFFEB3B), pulseGlow)!
              .withValues(alpha: twHl),
          2.4,
        );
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

    // 12. Moving walls (stateful multi-waypoint) & Spikes (stationary or parent-attached)
    final movingWallImg = sprites?[SpriteAssetPaths.tileMovingWall];
    for (final mw in level.movingWalls) {
      if (!controller.isObjectActiveInCurrentPhase(mw.runAvailability)) {
        continue;
      }
      final mwState = controller.movingWallStates[mw.id];
      final nodes = mw.routeNodes;
      final trackPaint = Paint()
        ..color = AppTheme.orangeAccent.withValues(alpha: 0.35)
        ..strokeWidth = 2.0
        ..isAntiAlias = false;
      for (var i = 0; i < nodes.length - 1; i++) {
        final a = toScreenPt(
          nodes[i].x + mw.rect.w / 2,
          nodes[i].y + mw.rect.h / 2,
        );
        final b = toScreenPt(
          nodes[i + 1].x + mw.rect.w / 2,
          nodes[i + 1].y + mw.rect.h / 2,
        );
        canvas.drawLine(a, b, trackPaint);
      }
      if (mw.loopMode == MovingWallLoopMode.loop && nodes.length > 2) {
        final a = toScreenPt(
          nodes.last.x + mw.rect.w / 2,
          nodes.last.y + mw.rect.h / 2,
        );
        final b = toScreenPt(
          nodes.first.x + mw.rect.w / 2,
          nodes.first.y + mw.rect.h / 2,
        );
        canvas.drawLine(a, b, trackPaint);
      }

      final curRect = toScreen(mwState?.currentRect ?? mw.rect);
      if (movingWallImg != null) {
        _drawSprite(canvas, movingWallImg, curRect, spritePaint);
      } else {
        p.color = const Color(0xFFB45309);
        canvas.drawRect(curRect, p);
        _drawPixelBorder(canvas, curRect, AppTheme.orangeAccent, 2.0);
      }
      if (mw.bouncy) {
        _drawPixelBorder(
          canvas,
          curRect.deflate(1),
          const Color(0xFFFF8A50),
          1.8,
        );
      }
      if (mwState != null && mwState.growSpeedScale <= 0.01) {
        _drawPixelBorder(
          canvas,
          curRect.inflate(1.5),
          AppTheme.redAccent,
          2.2,
        );
        _drawCenteredText(
          canvas,
          'STOP',
          curRect.center,
          Colors.white,
          math.max(7.0, tilePx * 0.2),
        );
      } else if (mwState != null && mwState.growSpeedScale < 0.99) {
        _drawPixelBorder(
          canvas,
          curRect.inflate(1.5),
          AppTheme.amberAccent,
          2.0,
        );
        _drawCenteredText(
          canvas,
          'SLOW',
          curRect.center,
          AppTheme.amberAccent,
          math.max(7.0, tilePx * 0.2),
        );
      } else if (controller.activeEffect == DiceEffect.grow && mwState != null) {
        _drawCenteredText(
          canvas,
          mwState.currentStrength.toStringAsFixed(1),
          curRect.center,
          Colors.white,
          math.max(7.0, tilePx * 0.2),
        );
      }
    }

    for (final spike in level.spikes) {
      if (!controller.isObjectActiveInCurrentPhase(spike.runAvailability)) {
        continue;
      }
      if (spike.isAttached) {
        final parent = controller.movingWallStates[spike.parentWallId];
        if (parent != null &&
            !controller.isObjectActiveInCurrentPhase(parent.def.runAvailability)) {
          continue;
        }
      }
      final disabled = controller.isTargetDisabled(spike.id);
      final r = toScreen(controller.resolveSpikeRect(spike));
      p.color = AppTheme.redAccent.withValues(alpha: disabled ? 0.25 : 0.9);
      canvas.drawRect(r.deflate(1), p);
      _drawPixelBorder(
        canvas,
        r,
        Colors.white.withValues(alpha: disabled ? 0.25 : 0.8),
        1.2,
      );
    }

    // 13. Static walls & Phase barriers
    final phaseActive = controller.activeEffect == DiceEffect.phase;
    final wallImg = sprites?[SpriteAssetPaths.tileWall];
    final barrierImg = sprites?[SpriteAssetPaths.tileBarrierPhase];
    for (final wall in level.walls) {
      if (!controller.isObjectActiveInCurrentPhase(wall.runAvailability)) {
        continue;
      }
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
        if (wall.bouncy) {
          _drawPixelBorder(
            canvas,
            r.deflate(1),
            const Color(0xFFFF8A50),
            2.0,
          );
        }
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
        if (wall.bouncy) {
          _drawPixelBorder(
            canvas,
            r.deflate(1),
            const Color(0xFFFF8A50),
            2.0,
          );
        }
      }
    }

    // 14. Ghost (Run 2)
    final ghostImg = sprites?[SpriteAssetPaths.actorGhost];
    final ghostCustom = sprites?.isCustom(SpriteAssetPaths.actorGhost) ?? false;
    if (controller.phase == RunPhase.run2Ghost) {
      final gs = controller.ghostPlayer?.currentSample;
      if (gs != null) {
        final gp = toScreenPt(gs.x, gs.y);
        final gr = gs.radius * tilePx;
        if (ghostImg != null) {
          final ghostRect = Rect.fromCircle(center: gp, radius: gr);
          if (ghostCustom) {
            _drawCircularCustomSprite(
              canvas,
              ghostImg,
              ghostRect,
              spritePaint,
              ringColor: AppTheme.cyanAccent.withValues(alpha: 0.9),
              ringWidth: math.max(1.8, gr * 0.16),
              opacity: 0.80,
            );
          } else {
            _drawSprite(
              canvas,
              ghostImg,
              ghostRect,
              spritePaint,
              opacity: 0.78,
            );
          }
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
    final ballCustom = sprites?.isBallCustom(eff) ?? false;
    if (controller.ball.isBounceBoosted || controller.ball.isAttached) {
      final ringPaint = Paint()
        ..color = (controller.ball.isBounceBoosted
                ? Colors.white
                : AppTheme.greenAccent)
            .withValues(alpha: 0.75)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(2.0, br * 0.28)
        ..isAntiAlias = false;
      canvas.drawCircle(bp, br * 1.32, ringPaint);
    } else if (eff == DiceEffect.sticky && controller.ball.stickyCoyoteTicks > 0) {
      final coyotePaint = Paint()
        ..color = AppTheme.greenAccent.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, br * 0.16)
        ..isAntiAlias = false;
      canvas.drawCircle(bp, br * 1.24, coyotePaint);
    } else if (eff == DiceEffect.bounce &&
        controller.ball.bounceCooldownTicks > 0) {
      final cdPaint = Paint()
        ..color = AppTheme.amberAccent.withValues(alpha: 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.5, br * 0.16)
        ..isAntiAlias = false;
      canvas.drawCircle(bp, br * 1.24, cdPaint);
    }
    if (ballImg != null) {
      if (eff != DiceEffect.none) {
        final auraPaint = Paint()
          ..color = eff.color.withValues(alpha: 0.25 + 0.08 * math.sin(simTime * 6))
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.0, br * 0.24)
          ..isAntiAlias = false;
        canvas.drawCircle(bp, br * 1.22, auraPaint);
      }
      final ballRect = Rect.fromCircle(center: bp, radius: br);
      if (ballCustom) {
        _drawCircularCustomSprite(
          canvas,
          ballImg,
          ballRect,
          spritePaint,
          ringColor: eff.color,
          ringWidth: math.max(2.0, br * 0.18),
          opacity: eff == DiceEffect.phase ? 0.85 : 1.0,
        );
      } else {
        _drawSprite(
          canvas,
          ballImg,
          ballRect,
          spritePaint,
          opacity: eff == DiceEffect.phase ? 0.85 : 1.0,
        );
      }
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

    // 16b. Playtest Collision Visualization overlay (from index.html sandbox)
    if (showCollisionDebug) {
      final params = controller.config.resolveForEffect(
        controller.activeEffect,
        isBounceBoosted: controller.ball.isBounceBoosted,
      );
      for (final s in controller.debugActiveSolids) {
        if (s.kind == SolidKind.bounds) continue;
        final ignored = params.isPhase && s.phaseCompatible;
        final sr = toScreen(s.rect);
        _drawPixelBorder(
          canvas,
          sr,
          ignored
              ? AppTheme.purpleAccent.withValues(alpha: 0.85)
              : AppTheme.redAccent.withValues(alpha: 0.85),
          1.3,
        );
      }
      final dbgBall = Paint()
        ..color = AppTheme.redAccent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawCircle(bp, br, dbgBall);
      canvas.drawLine(bp + const Offset(-6, 0), bp + const Offset(6, 0), dbgBall);
      canvas.drawLine(bp + const Offset(0, -6), bp + const Offset(0, 6), dbgBall);

      final hx = controller.lastCollisionX;
      final hy = controller.lastCollisionY;
      final hnx = controller.lastCollisionNx;
      final hny = controller.lastCollisionNy;
      if (hx != null &&
          hy != null &&
          hnx != null &&
          hny != null &&
          controller.tick - controller.lastCollisionTick < 30) {
        final hp = toScreenPt(hx, hy);
        final normEnd = toScreenPt(hx + hnx * 0.65, hy + hny * 0.65);
        final hitPaint = Paint()
          ..color = AppTheme.amberAccent
          ..strokeWidth = 2.0;
        canvas.drawLine(hp, normEnd, hitPaint);
        canvas.drawCircle(hp, 3.0, hitPaint..style = PaintingStyle.fill);
      }
    }

    // 16.5 Interactive guide target reticles (Order 2 Dice Toybox & Sticky 2A intro)
    if (level.id == 'level_1b_dice_toybox' &&
        controller.phase == RunPhase.run1Recording &&
        controller.activePlacedDiceTiles.isEmpty) {
      final tx = controller.ball.x.floor();
      final ty = controller.ball.y.floor();
      if (controller.canPlaceDiceAt(tx, ty)) {
        final cellR = toScreen(MazeRect(tx.toDouble(), ty.toDouble(), 1.0, 1.0));
        final alpha = 0.5 + 0.4 * math.sin(simTime * 6.0);
        _drawPixelBorder(
          canvas,
          cellR.deflate(tilePx * 0.06),
          AppTheme.greenAccent.withValues(alpha: alpha),
          2.2,
        );
      }
    } else if (level.id == 'level_2a_sticky_hands') {
      if (controller.phase == RunPhase.run1Recording) {
        final hasSticky = controller.activePlacedDiceTiles
            .any((t) => t.effect == DiceEffect.sticky);
        if (!hasSticky) {
          final targetR = toScreen(const MazeRect(2.0, 4.0, 1.0, 1.0));
          final alpha = 0.5 + 0.45 * math.sin(simTime * 5.0);
          p.color = AppTheme.amberAccent.withValues(alpha: 0.14 * alpha);
          canvas.drawRect(targetR.deflate(2), p);
          _drawPixelBorder(
            canvas,
            targetR.deflate(2),
            AppTheme.amberAccent.withValues(alpha: alpha),
            2.2,
          );
          _drawCenteredText(
            canvas,
            'DROP\n1:STK',
            targetR.center,
            AppTheme.amberAccent,
            math.max(6.5, tilePx * 0.19),
          );
        }
      } else if (controller.phase == RunPhase.run2Ghost &&
          controller.activeEffect == DiceEffect.sticky &&
          !controller.ball.isAttached) {
        final ferry = controller.movingWallStates['MW_FERRY'];
        if (ferry != null) {
          final fr = toScreen(ferry.currentRect);
          final alpha = 0.55 + 0.4 * math.sin(simTime * 6.0);
          _drawPixelBorder(
            canvas,
            fr.inflate(3),
            AppTheme.greenAccent.withValues(alpha: alpha),
            2.0,
          );
        }
      }
    }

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

  void _drawCircularCustomSprite(
    Canvas canvas,
    ui.Image image,
    Rect dst,
    Paint paint, {
    required Color ringColor,
    required double ringWidth,
    double opacity = 1.0,
  }) {
    canvas.save();
    canvas.clipPath(Path()..addOval(dst));
    _drawSprite(canvas, image, dst, paint, opacity: opacity);
    canvas.restore();
    final ringPaint = Paint()
      ..color = ringColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = ringWidth
      ..isAntiAlias = true;
    canvas.drawCircle(dst.center, dst.width * 0.5, ringPaint);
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
      oldDelegate.controller != controller ||
      oldDelegate.sprites != sprites ||
      oldDelegate.showCollisionDebug != showCollisionDebug;
}
