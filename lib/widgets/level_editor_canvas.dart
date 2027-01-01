import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/maze/level_definition.dart';
import '../game/maze/level_editor_ops.dart';
import '../game/mechanics/dice_effect.dart';
import '../game/sprite_atlas.dart';

/// Editing tools available in the Level Maker palette (matches `index.html`).
enum EditorTool {
  select('Select / Move', Icons.near_me, Color(0xFF94A3B8)),
  erase('Erase', Icons.delete_sweep, Color(0xFFEF5350)),
  spawn('Spawn S', Icons.flag_circle, Color(0xFF3DDC84)),
  exit('Exit E', Icons.door_sliding_outlined, Color(0xFF26C6DA)),
  wall('Wall #', Icons.square, Color(0xFF8A93A6)),
  wallBox('Wall Box', Icons.check_box_outline_blank, Color(0xFFA0AEC0)),
  barrier('Barrier', Icons.blur_on, Color(0xFFB47CFF)),
  pit('Pit', Icons.dangerous_outlined, Color(0xFFA33333)),
  plate('Plate', Icons.crop_square, Color(0xFFD4B200)),
  door('Door', Icons.meeting_room, Color(0xFFA8693A)),
  movingWall('Moving Wall', Icons.swap_horiz, Color(0xFFE08A3C)),
  spike('Spike', Icons.change_history, Color(0xFFFF5252)),
  tripwire('Tripwire', Icons.linear_scale, Color(0xFFFF4D4D)),
  arrow('Arrow Tile', Icons.arrow_forward, Color(0xFF4AA3FF)),
  checkpoint('Checkpoint', Icons.bookmark_border, Color(0xFF26C6DA)),
  dice1('Dice 1:STK', Icons.looks_one, Color(0xFF9CCC65)),
  dice2('Dice 2:SHK', Icons.looks_two, Color(0xFFFFD54F)),
  dice3('Dice 3:GLD', Icons.looks_3, Color(0xFF80DEEA)),
  dice4('Dice 4:GRW', Icons.looks_4, Color(0xFFEF5350)),
  dice5('Dice 5:BNC', Icons.looks_5, Color(0xFFFF8A50)),
  dice6('Dice 6:PHS', Icons.looks_6, Color(0xFFBA68C8));

  const EditorTool(this.label, this.icon, this.swatchColor);
  final String label;
  final IconData icon;
  final Color swatchColor;

  DiceEffect? get diceEffect => switch (this) {
        EditorTool.dice1 => DiceEffect.sticky,
        EditorTool.dice2 => DiceEffect.shrink,
        EditorTool.dice3 => DiceEffect.glide,
        EditorTool.dice4 => DiceEffect.grow,
        EditorTool.dice5 => DiceEffect.bounce,
        EditorTool.dice6 => DiceEffect.phase,
        _ => null,
      };

  bool get isGridTool =>
      this == floor || this == wall || this == spawn || this == exit;

  static EditorTool get floor => select;
}

/// Interactive pan/zoom viewport transform mapping grid coordinates to canvas pixels.
class EditorViewport {
  EditorViewport({
    this.scale = 36.0,
    this.offsetX = 16.0,
    this.offsetY = 16.0,
  });

  double scale;
  double offsetX;
  double offsetY;

  void fitToSize(Size size, LevelDefinition level) {
    const pad = 16.0;
    final availW = math.max(1.0, size.width - pad * 2);
    final availH = math.max(1.0, size.height - pad * 2);
    scale = math.max(8.0, math.min(availW / level.width, availH / level.height));
    offsetX = (size.width - level.width * scale) / 2.0;
    offsetY = (size.height - level.height * scale) / 2.0;
  }

  Offset screenToWorld(Offset localPos) => Offset(
        (localPos.dx - offsetX) / scale,
        (localPos.dy - offsetY) / scale,
      );

  Offset worldToScreen(double gx, double gy) =>
      Offset(offsetX + gx * scale, offsetY + gy * scale);

  Rect rectToScreen(MazeRect r) => Rect.fromLTWH(
        offsetX + r.x * scale,
        offsetY + r.y * scale,
        r.w * scale,
        r.h * scale,
      );

  void zoomAround(Offset localPos, double factor) {
    final before = screenToWorld(localPos);
    scale = (scale * factor).clamp(8.0, 160.0);
    offsetX = localPos.dx - before.dx * scale;
    offsetY = localPos.dy - before.dy * scale;
  }

  EditorViewport copy() =>
      EditorViewport(scale: scale, offsetX: offsetX, offsetY: offsetY);
}

/// Interactive `index.html`-style canvas painter for the Level Maker.
class LevelEditorPainter extends CustomPainter {
  LevelEditorPainter({
    required this.level,
    required this.viewport,
    this.sprites,
    this.selected,
    this.selectedWaypointIndex,
    this.snapStep = 1.0,
    this.hoverGrid,
    this.previewRect,
    this.previewColor,
    this.pickEndMode = false,
    this.permanentHighlights = false,
  });

  final LevelDefinition level;
  final EditorViewport viewport;
  final SpriteAtlas? sprites;
  final SelectedObjectRef? selected;
  final int? selectedWaypointIndex;
  final double snapStep;
  final Offset? hoverGrid;
  final MazeRect? previewRect;
  final Color? previewColor;
  final bool pickEndMode;
  final bool permanentHighlights;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..isAntiAlias = false;
    p.color = const Color(0xFF0C0E13);
    canvas.drawRect(Offset.zero & size, p);
    if (size.width <= 0 || size.height <= 0) return;

    final s = viewport.scale;
    final boardRect = Rect.fromLTWH(
      viewport.offsetX,
      viewport.offsetY,
      level.width * s,
      level.height * s,
    );

    // 1. Board base + optional custom floor tiles + grid lines
    p.color = const Color(0xFF1B1F29);
    canvas.drawRect(boardRect, p);

    final spritePaint = Paint()
      ..filterQuality = FilterQuality.none
      ..isAntiAlias = false;

    void drawCustomCellSprite(ui.Image img, Rect dst, {double opacity = 1.0}) {
      spritePaint.color = Color.fromRGBO(255, 255, 255, opacity);
      canvas.drawImageRect(
        img,
        Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
        dst,
        spritePaint,
      );
      spritePaint.color = const Color(0xFFFFFFFF);
    }

    final customFloorA = (sprites?.isCustom(SpriteAssetPaths.tileFloorA) ?? false)
        ? sprites![SpriteAssetPaths.tileFloorA]
        : null;
    final customFloorB = (sprites?.isCustom(SpriteAssetPaths.tileFloorB) ?? false)
        ? sprites![SpriteAssetPaths.tileFloorB]
        : null;
    if (customFloorA != null || customFloorB != null) {
      for (var gy = 0; gy < level.height; gy++) {
        for (var gx = 0; gx < level.width; gx++) {
          final isEven = (gx + gy).isEven;
          final img = isEven ? customFloorA : customFloorB;
          if (img != null) {
            drawCustomCellSprite(
              img,
              viewport.rectToScreen(
                MazeRect(gx.toDouble(), gy.toDouble(), 1.0, 1.0),
              ),
              opacity: 0.72,
            );
          }
        }
      }
    }

    if (s >= 8) {
      final gridPaint = Paint()
        ..color = const Color(0xFF2A303D)
        ..strokeWidth = 1.0;
      for (var i = 0; i <= level.width; i++) {
        final x = viewport.offsetX + i * s;
        canvas.drawLine(
          Offset(x, boardRect.top),
          Offset(x, boardRect.bottom),
          gridPaint,
        );
      }
      for (var j = 0; j <= level.height; j++) {
        final y = viewport.offsetY + j * s;
        canvas.drawLine(
          Offset(boardRect.left, y),
          Offset(boardRect.right, y),
          gridPaint,
        );
      }

      if (snapStep < 1.0 && s >= 28) {
        final subPaint = Paint()
          ..color = const Color(0xFF222733)
          ..strokeWidth = 0.8;
        for (double i = snapStep; i < level.width; i += snapStep) {
          final x = viewport.offsetX + i * s;
          canvas.drawLine(
            Offset(x, boardRect.top),
            Offset(x, boardRect.bottom),
            subPaint,
          );
        }
        for (double j = snapStep; j < level.height; j += snapStep) {
          final y = viewport.offsetY + j * s;
          canvas.drawLine(
            Offset(boardRect.left, y),
            Offset(boardRect.right, y),
            subPaint,
          );
        }
      }
    }

    // 2. Plates
    for (final plate in level.plates) {
      final r = viewport.rectToScreen(plate.rect);
      final isHeavy = plate.minWeight > 1.0;
      final color = isHeavy ? AppTheme.redAccent : const Color(0xFFD4B200);
      final platePath = isHeavy
          ? SpriteAssetPaths.tilePlateHeavy
          : SpriteAssetPaths.tilePlateIdle;
      if (sprites?.isCustom(platePath) ?? false) {
        drawCustomCellSprite(sprites![platePath]!, r.deflate(2));
      } else {
        p.color = color.withValues(alpha: 0.28);
        canvas.drawRect(r.deflate(2), p);
      }
      _drawBorder(canvas, r.deflate(2), color, 1.8);
      if (s >= 18) {
        _drawCenteredText(
          canvas,
          '${plate.id} (w${plate.minWeight})',
          r.center,
          Colors.white,
          math.max(7.5, s * 0.22),
        );
      }
    }

    // 3. Arrows
    final customArrow = (sprites?.isCustom(SpriteAssetPaths.tileArrowRight) ?? false)
        ? sprites![SpriteAssetPaths.tileArrowRight]
        : null;
    for (final a in level.arrows) {
      final r = viewport.rectToScreen(a.rect);
      p.color = const Color(0xFF4AA3FF).withValues(alpha: 0.14);
      canvas.drawRect(r.deflate(1), p);
      _drawBorder(canvas, r.deflate(1), const Color(0xFF4AA3FF), 1.3);
      canvas.save();
      canvas.translate(r.center.dx, r.center.dy);
      canvas.rotate(a.angleDegrees * math.pi / 180.0);
      if (customArrow != null) {
        final side = math.min(r.width, r.height);
        drawCustomCellSprite(
          customArrow,
          Rect.fromCenter(center: Offset.zero, width: side, height: side),
        );
      } else {
        final k = math.min(r.width, r.height) * 0.28;
        final arrowP = Paint()
          ..color = const Color(0xFF4AA3FF)
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, k * 0.3);
        final path = Path()
          ..moveTo(-k * 0.5, -k * 0.6)
          ..lineTo(k * 0.5, 0)
          ..lineTo(-k * 0.5, k * 0.6);
        canvas.drawPath(path, arrowP);
      }
      canvas.restore();
    }

    // 4. Checkpoints & Authored Dice Tiles
    for (final cp in level.checkpoints) {
      final r = viewport.rectToScreen(cp.rect);
      p.color = const Color(0xFF26C6DA).withValues(alpha: 0.16);
      canvas.drawRect(r.deflate(2), p);
      _drawDashedRect(canvas, r.deflate(2), const Color(0xFF26C6DA), 1.8);
      if (s >= 18) {
        _drawCenteredText(
          canvas,
          'CP',
          r.center,
          const Color(0xFF99FFFF),
          math.max(8.0, s * 0.25),
        );
      }
    }

    for (final dt in level.diceTiles) {
      final r = viewport.rectToScreen(dt.rect);
      final c = dt.effect.color;
      p.color = c.withValues(alpha: 0.24);
      canvas.drawRect(r.deflate(2), p);
      _drawBorder(canvas, r.deflate(2), c, 1.8);
      if (s >= 16) {
        _drawCenteredText(
          canvas,
          '${dt.effect.pipCount}:${dt.effect.shortCode}',
          r.center,
          c,
          math.max(7.5, s * 0.22),
        );
      }
    }

    // 5. Pits
    final customPit = (sprites?.isCustom(SpriteAssetPaths.tilePit) ?? false)
        ? sprites![SpriteAssetPaths.tilePit]
        : null;
    for (final pit in level.pits) {
      final r = viewport.rectToScreen(pit.rect);
      if (customPit != null) {
        drawCustomCellSprite(customPit, r);
      } else {
        p.color = const Color(0xFF000000);
        canvas.drawRect(r, p);
      }
      _drawBorder(
        canvas,
        r.deflate(1),
        pit.isGrowSafe ? const Color(0xFF8C3B4A) : const Color(0xFFAA3333),
        2.0,
      );
      if (s >= 18) {
        _drawCenteredText(
          canvas,
          'PIT',
          r.center,
          const Color(0xFFEF9A9A),
          math.max(7.5, s * 0.22),
        );
      }
    }

    // 6. Spawn & Exit
    final spawnR = viewport.rectToScreen(level.spawnRect);
    if (sprites?.isCustom(SpriteAssetPaths.tileSpawn) ?? false) {
      drawCustomCellSprite(sprites![SpriteAssetPaths.tileSpawn]!, spawnR.deflate(2));
    } else {
      p.color = const Color(0xFF3DDC84).withValues(alpha: 0.2);
      canvas.drawRect(spawnR.deflate(2), p);
    }
    _drawBorder(canvas, spawnR.deflate(2), const Color(0xFF3DDC84), 2.0);
    _drawCenteredText(
      canvas,
      'S',
      spawnR.center,
      const Color(0xFF3DDC84),
      math.max(9.0, s * 0.34),
    );

    final exitR = viewport.rectToScreen(level.exitRect);
    if (sprites?.isCustom(SpriteAssetPaths.tileExit) ?? false) {
      drawCustomCellSprite(sprites![SpriteAssetPaths.tileExit]!, exitR.deflate(2));
    } else {
      p.color = const Color(0xFF26C6DA).withValues(alpha: 0.2);
      canvas.drawRect(exitR.deflate(2), p);
    }
    _drawBorder(canvas, exitR.deflate(2), const Color(0xFF26C6DA), 2.0);
    _drawCenteredText(
      canvas,
      'E',
      exitR.center,
      const Color(0xFF26C6DA),
      math.max(9.0, s * 0.34),
    );

    // 7. Tripwires
    for (final tw in level.tripwires) {
      final r = viewport.rectToScreen(tw.rect);
      final c = tw.action == TripwireAction.openDoor
          ? AppTheme.cyanAccent
          : const Color(0xFFFF4D4D);
      p.color = c.withValues(alpha: 0.22);
      canvas.drawRect(r, p);
      if (r.width >= r.height) {
        _drawDashedLine(
          canvas,
          Offset(r.left, r.center.dy),
          Offset(r.right, r.center.dy),
          c,
          2.0,
        );
      } else {
        _drawDashedLine(
          canvas,
          Offset(r.center.dx, r.top),
          Offset(r.center.dx, r.bottom),
          c,
          2.0,
        );
      }
    }

    // 8. Doors
    final customDoorClosed =
        (sprites?.isCustom(SpriteAssetPaths.tileDoorClosed) ?? false)
            ? sprites![SpriteAssetPaths.tileDoorClosed]
            : null;
    for (final d in level.doors) {
      final r = viewport.rectToScreen(d.rect);
      if (customDoorClosed != null) {
        drawCustomCellSprite(customDoorClosed, r);
      } else {
        p.color = d.phaseCompatible
            ? const Color(0xFF6B21A8)
            : const Color(0xFFA8693A);
        canvas.drawRect(r, p);
      }
      _drawBorder(
        canvas,
        r.deflate(1),
        d.phaseCompatible ? AppTheme.purpleAccent : const Color(0xFF5D3A1F),
        1.6,
      );
      if (s >= 18) {
        _drawCenteredText(
          canvas,
          d.id,
          r.center,
          Colors.white,
          math.max(7.5, s * 0.24),
        );
      }
    }

    // 9. Moving walls + multi-waypoint dashed route & numbered ghost boxes
    for (final mw in level.movingWalls) {
      final r = viewport.rectToScreen(mw.rect);
      final nodes = mw.routeNodes;
      for (var i = 0; i < nodes.length - 1; i++) {
        final a = viewport.worldToScreen(
          nodes[i].x + mw.rect.w / 2,
          nodes[i].y + mw.rect.h / 2,
        );
        final b = viewport.worldToScreen(
          nodes[i + 1].x + mw.rect.w / 2,
          nodes[i + 1].y + mw.rect.h / 2,
        );
        _drawDashedLine(
          canvas,
          a,
          b,
          const Color(0xFFE08A3C).withValues(alpha: 0.72),
          1.5,
        );
      }
      if (mw.loopMode == MovingWallLoopMode.loop && nodes.length > 2) {
        final a = viewport.worldToScreen(
          nodes.last.x + mw.rect.w / 2,
          nodes.last.y + mw.rect.h / 2,
        );
        final b = viewport.worldToScreen(
          nodes.first.x + mw.rect.w / 2,
          nodes.first.y + mw.rect.h / 2,
        );
        _drawDashedLine(
          canvas,
          a,
          b,
          const Color(0xFF26C6DA).withValues(alpha: 0.65),
          1.5,
        );
      }
      final isSelectedMw = selected?.kind == EditableObjectKind.movingWall &&
          selected?.id == mw.id;
      for (var i = 1; i < nodes.length; i++) {
        final wp = nodes[i];
        final wpIdx = i - 1;
        final isSelectedWp = isSelectedMw && selectedWaypointIndex == wpIdx;
        final er = viewport.rectToScreen(
          MazeRect(wp.x, wp.y, mw.rect.w, mw.rect.h),
        );
        if (isSelectedWp) {
          p.color = AppTheme.cyanAccent.withValues(alpha: 0.22);
          canvas.drawRect(er, p);
          _drawBorder(canvas, er.inflate(1), AppTheme.cyanAccent, 2.2);
          _drawDashedRect(canvas, er.deflate(1), Colors.white, 1.2);
        } else {
          _drawDashedRect(
            canvas,
            er,
            isSelectedMw
                ? const Color(0xFFFFB74D).withValues(alpha: 0.9)
                : const Color(0xFFE08A3C).withValues(alpha: 0.65),
            isSelectedMw ? 1.8 : 1.4,
          );
        }
        if (s >= 16) {
          _drawCenteredText(
            canvas,
            '$i',
            er.center,
            isSelectedWp ? AppTheme.cyanAccent : const Color(0xFFFFCC80),
            math.max(7.5, s * 0.24),
          );
        }
      }
      if (sprites?.isCustom(SpriteAssetPaths.tileMovingWall) ?? false) {
        drawCustomCellSprite(
          sprites![SpriteAssetPaths.tileMovingWall]!,
          r,
        );
      } else {
        p.color = const Color(0xFFE08A3C);
        canvas.drawRect(r, p);
      }
      _drawBorder(
        canvas,
        r.deflate(1),
        mw.phaseCompatible
            ? const Color(0xFFB47CFF)
            : (mw.bouncy ? const Color(0xFFFF8A50) : const Color(0xFF7A4310)),
        2.0,
      );
      if (s >= 18) {
        _drawCenteredText(
          canvas,
          mw.id,
          r.center,
          Colors.black,
          math.max(7.0, s * 0.22),
        );
      }
    }

    // 10. Static walls & Barriers
    final wallImg = sprites?[SpriteAssetPaths.tileWall];
    final customBarrier =
        (sprites?.isCustom(SpriteAssetPaths.tileBarrierPhase) ?? false)
            ? sprites![SpriteAssetPaths.tileBarrierPhase]
            : null;
    for (final w in level.walls) {
      final r = viewport.rectToScreen(w.rect);
      if (w.isBarrier) {
        if (customBarrier != null) {
          drawCustomCellSprite(customBarrier, r, opacity: 0.78);
        } else {
          p.color = const Color(0xFFB47CFF).withValues(alpha: 0.35);
          canvas.drawRect(r, p);
        }
        _drawDashedRect(canvas, r.deflate(1), const Color(0xFFB47CFF), 2.0);
      } else if (wallImg != null &&
          w.id.startsWith('grid_wall_') &&
          !w.bouncy &&
          !w.phaseCompatible) {
        canvas.drawImageRect(
          wallImg,
          Rect.fromLTWH(0, 0, wallImg.width.toDouble(), wallImg.height.toDouble()),
          r,
          spritePaint,
        );
      } else if ((sprites?.isCustom(SpriteAssetPaths.tileWall) ?? false) &&
          wallImg != null) {
        drawCustomCellSprite(wallImg, r);
        if (w.phaseCompatible) {
          _drawDashedRect(canvas, r.deflate(2), const Color(0xFFB47CFF), 2.0);
        } else if (w.bouncy) {
          _drawBorder(canvas, r.deflate(1), const Color(0xFFFF8A50), 2.0);
        }
      } else {
        p.color = const Color(0xFF8A93A6);
        canvas.drawRect(r, p);
        if (w.phaseCompatible) {
          _drawDashedRect(canvas, r.deflate(2), const Color(0xFFB47CFF), 2.0);
        } else if (w.bouncy) {
          _drawBorder(canvas, r.deflate(1), const Color(0xFFFF8A50), 2.0);
        }
      }
    }

    // 11. Spikes
    final mwById = {for (final m in level.movingWalls) m.id: m};
    for (final sp in level.spikes) {
      final wr = sp.isAttached
          ? sp.resolveWorldRect(mwById[sp.parentWallId]?.rect)
          : sp.rect;
      final r = viewport.rectToScreen(wr);
      p.color = const Color(0xFFFF5252);
      canvas.drawRect(r.deflate(1), p);
      _drawBorder(canvas, r, Colors.white, 1.2);
    }

    // 11.5 Run 1 / Run 2 existence badges for objects restricted to a single run
    void drawRunBadge(MazeRect rect, RunAvailability avail) {
      if (avail == RunAvailability.both) return;
      final r = viewport.rectToScreen(rect);
      final badgeColor = avail == RunAvailability.run1Only
          ? AppTheme.cyanAccent
          : AppTheme.amberAccent;
      final tagRect = Rect.fromLTWH(r.left + 1, r.top + 1, 16, 10);
      canvas.drawRect(tagRect, Paint()..color = const Color(0xDD0C0E13));
      _drawCenteredText(canvas, avail.shortBadge, tagRect.center, badgeColor, 7.5);
    }

    for (final w in level.walls) {
      drawRunBadge(w.rect, w.runAvailability);
    }
    for (final p in level.pits) {
      drawRunBadge(p.rect, p.runAvailability);
    }
    for (final p in level.plates) {
      drawRunBadge(p.rect, p.runAvailability);
    }
    for (final d in level.doors) {
      drawRunBadge(d.rect, d.runAvailability);
    }
    for (final m in level.movingWalls) {
      drawRunBadge(m.rect, m.runAvailability);
    }
    for (final sp in level.spikes) {
      final wr = sp.isAttached
          ? sp.resolveWorldRect(mwById[sp.parentWallId]?.rect)
          : sp.rect;
      drawRunBadge(wr, sp.runAvailability);
    }
    for (final tw in level.tripwires) {
      drawRunBadge(tw.rect, tw.runAvailability);
    }
    for (final a in level.arrows) {
      drawRunBadge(a.rect, a.runAvailability);
    }
    for (final cp in level.checkpoints) {
      drawRunBadge(cp.rect, cp.runAvailability);
    }
    for (final dt in level.diceTiles) {
      drawRunBadge(dt.rect, dt.runAvailability);
    }

    // 12. Temporary (selection) & Permanent trigger highlights, link lines, and conditions
    _paintTriggerHighlightsAndConditions(canvas, s);

    // 13. Hover cell highlight & Drag-to-size preview
    if (hoverGrid != null && previewRect == null) {
      final hr = viewport.rectToScreen(
        MazeRect(hoverGrid!.dx, hoverGrid!.dy, snapStep, snapStep),
      );
      p.color = Colors.white.withValues(alpha: 0.12);
      canvas.drawRect(hr, p);
    }

    if (previewRect != null) {
      final pr = viewport.rectToScreen(previewRect!);
      final c = previewColor ?? Colors.white;
      p.color = Colors.white.withValues(alpha: 0.18);
      canvas.drawRect(pr, p);
      _drawBorder(canvas, pr, c, 2.0);
      _drawCenteredText(
        canvas,
        '${previewRect!.w.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '')}'
        'x'
        '${previewRect!.h.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '')}',
        pr.center,
        Colors.white,
        10.0,
      );
    }

    // 14. Selection dashed outline + bottom-right resize handle (`8x8`)
    if (selected != null) {
      final selRect = LevelEditorOps.getObjectRect(level, selected!);
      if (selRect != null) {
        final sr = viewport.rectToScreen(selRect);
        _drawDashedRect(canvas, sr.inflate(2), Colors.white, 1.6);
        final handle = Rect.fromCenter(
          center: sr.bottomRight,
          width: 10,
          height: 10,
        );
        p.color = Colors.white;
        canvas.drawRect(handle, p);
      }
    }

    // Outer board frame
    _drawBorder(canvas, boardRect, const Color(0xFF4A5268), 2.0);

    if (pickEndMode) {
      final tp = TextPainter(
        text: const TextSpan(
          text: 'Tap map to add Moving Wall waypoint',
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFFFFEB3B),
            backgroundColor: Color(0xCC0C0E13),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, const Offset(12, 10));
    }
  }

  void _paintTriggerHighlightsAndConditions(Canvas canvas, double s) {
    final highlightedIds = <String>{};
    final visibleDoors = <DoorDef>[];
    final visiblePlates = <PressurePlateDef>[];
    final visibleTripwires = <TripwireDef>[];
    final incomingTargetPlates = <PressurePlateDef>[];

    if (permanentHighlights) {
      visibleDoors.addAll(level.doors);
      visiblePlates.addAll(level.plates);
      visibleTripwires.addAll(level.tripwires);
      for (final d in level.doors) {
        highlightedIds.add(d.id);
      }
      for (final p in level.plates) {
        highlightedIds.add(p.id);
      }
      for (final t in level.tripwires) {
        highlightedIds.add(t.id);
      }
    } else if (selected != null) {
      final sel = selected!;
      switch (sel.kind) {
        case EditableObjectKind.door:
          final door = level.doors.where((d) => d.id == sel.id).firstOrNull;
          if (door != null) {
            visibleDoors.add(door);
            highlightedIds.add(door.id);
            for (final pid in door.linkedPlateIds) {
              final pl = level.plates.where((p) => p.id == pid).firstOrNull;
              if (pl != null) {
                visiblePlates.add(pl);
                highlightedIds.add(pl.id);
              }
            }
            for (final tw in level.tripwires) {
              if (tw.action == TripwireAction.openDoor &&
                  tw.targetDoorId == door.id) {
                visibleTripwires.add(tw);
                highlightedIds.add(tw.id);
              }
            }
          }
        case EditableObjectKind.plate:
          final plate = level.plates.where((p) => p.id == sel.id).firstOrNull;
          if (plate != null) {
            visiblePlates.add(plate);
            highlightedIds.add(plate.id);
            for (final d in level.doors) {
              if (d.linkedPlateIds.contains(plate.id)) {
                visibleDoors.add(d);
                highlightedIds.add(d.id);
                for (final otherPid in d.linkedPlateIds) {
                  final other =
                      level.plates.where((p) => p.id == otherPid).firstOrNull;
                  if (other != null) {
                    if (!visiblePlates.any((x) => x.id == other.id)) {
                      visiblePlates.add(other);
                    }
                    highlightedIds.add(other.id);
                  }
                }
                for (final tw in level.tripwires) {
                  if (tw.action == TripwireAction.openDoor &&
                      tw.targetDoorId == d.id) {
                    if (!visibleTripwires.any((x) => x.id == tw.id)) {
                      visibleTripwires.add(tw);
                    }
                    highlightedIds.add(tw.id);
                  }
                }
              }
            }
            for (final tid in plate.linkedTargetIds) {
              highlightedIds.add(tid);
              for (final other in level.plates) {
                if (other.id != plate.id &&
                    other.linkedTargetIds.contains(tid)) {
                  if (!visiblePlates.any((x) => x.id == other.id)) {
                    visiblePlates.add(other);
                  }
                  highlightedIds.add(other.id);
                }
              }
            }
          }
        case EditableObjectKind.tripwire:
          final tw = level.tripwires.where((t) => t.id == sel.id).firstOrNull;
          if (tw != null) {
            visibleTripwires.add(tw);
            highlightedIds.add(tw.id);
            if (tw.action == TripwireAction.openDoor) {
              final d =
                  level.doors.where((x) => x.id == tw.targetDoorId).firstOrNull;
              if (d != null) {
                visibleDoors.add(d);
                highlightedIds.add(d.id);
                for (final pid in d.linkedPlateIds) {
                  final pl = level.plates.where((p) => p.id == pid).firstOrNull;
                  if (pl != null) {
                    visiblePlates.add(pl);
                    highlightedIds.add(pl.id);
                  }
                }
                for (final otherTw in level.tripwires) {
                  if (otherTw.id != tw.id &&
                      otherTw.action == TripwireAction.openDoor &&
                      otherTw.targetDoorId == d.id) {
                    visibleTripwires.add(otherTw);
                    highlightedIds.add(otherTw.id);
                  }
                }
              }
            }
            for (final pl in level.plates) {
              if (pl.linkedTargetIds.contains(tw.id)) {
                incomingTargetPlates.add(pl);
                if (!visiblePlates.any((x) => x.id == pl.id)) {
                  visiblePlates.add(pl);
                }
                highlightedIds.add(pl.id);
              }
            }
          }
        case EditableObjectKind.pit:
        case EditableObjectKind.arrow:
        case EditableObjectKind.spike:
        case EditableObjectKind.movingWall:
          highlightedIds.add(sel.id);
          for (final pl in level.plates) {
            if (pl.linkedTargetIds.contains(sel.id)) {
              incomingTargetPlates.add(pl);
              if (!visiblePlates.any((x) => x.id == pl.id)) {
                visiblePlates.add(pl);
              }
              highlightedIds.add(pl.id);
            }
          }
        case EditableObjectKind.wallBox:
        case EditableObjectKind.barrier:
        case EditableObjectKind.checkpoint:
        case EditableObjectKind.diceTile:
          break;
      }
    }

    if (visibleDoors.isEmpty &&
        visiblePlates.isEmpty &&
        visibleTripwires.isEmpty &&
        incomingTargetPlates.isEmpty) {
      return;
    }

    // Highlight frames on connected objects (except the primary selected object which draws its own handle).
    void drawObjectHighlight(MazeRect rect, Color color) {
      final sr = viewport.rectToScreen(rect).inflate(2.5);
      canvas.drawRect(
        sr,
        Paint()
          ..color = color.withValues(alpha: permanentHighlights ? 0.10 : 0.18),
      );
      _drawBorder(canvas, sr, color, permanentHighlights ? 1.5 : 2.2);
    }

    for (final d in visibleDoors) {
      if (selected?.id != d.id) {
        drawObjectHighlight(d.rect, const Color(0xFFFFEB3B));
      }
      final dc = viewport.rectToScreen(d.rect).center;
      for (final pid in d.linkedPlateIds) {
        final pl = level.plates.where((p) => p.id == pid).firstOrNull;
        if (pl != null) {
          _drawDashedLine(
            canvas,
            dc,
            viewport.rectToScreen(pl.rect).center,
            const Color(0xFFFFEB3B),
            1.7,
          );
        }
      }
      for (final tw in level.tripwires) {
        if (tw.action == TripwireAction.openDoor && tw.targetDoorId == d.id) {
          _drawDashedLine(
            canvas,
            viewport.rectToScreen(tw.rect).center,
            dc,
            const Color(0xFFFF9800),
            1.7,
          );
        }
      }
    }

    for (final pl in visiblePlates) {
      if (selected?.id != pl.id) {
        drawObjectHighlight(pl.rect, const Color(0xFFFFEB3B));
      }
      final pc = viewport.rectToScreen(pl.rect).center;
      for (final tid in pl.linkedTargetIds) {
        final rect = _findTargetRect(tid);
        if (rect != null) {
          if (selected?.id != tid) {
            drawObjectHighlight(rect, AppTheme.cyanAccent);
          }
          _drawDashedLine(
            canvas,
            pc,
            viewport.rectToScreen(rect).center,
            AppTheme.cyanAccent,
            1.7,
          );
        }
      }
    }

    for (final tw in visibleTripwires) {
      if (selected?.id != tw.id) {
        drawObjectHighlight(
          tw.rect,
          tw.action == TripwireAction.openDoor
              ? const Color(0xFFFF9800)
              : AppTheme.redAccent,
        );
      }
    }

    if (s < 14) return;

    // Trigger condition pills
    for (final d in visibleDoors) {
      final twCount = level.tripwires
          .where((t) =>
              t.action == TripwireAction.openDoor && t.targetDoorId == d.id)
          .length;
      final cond = _doorConditionText(d, twCount);
      final dr = viewport.rectToScreen(d.rect);
      _drawConditionPill(
        canvas,
        Offset(dr.center.dx, dr.top - 9),
        cond,
        const Color(0xFFFFEB3B),
      );
    }

    for (final pl in visiblePlates) {
      final cond = _plateConditionText(pl);
      final pr = viewport.rectToScreen(pl.rect);
      _drawConditionPill(
        canvas,
        Offset(pr.center.dx, pr.bottom + 9),
        cond,
        pl.linkedTargetIds.isNotEmpty
            ? AppTheme.cyanAccent
            : const Color(0xFFFFEB3B),
      );
    }

    for (final tw in visibleTripwires) {
      final cond = _tripwireConditionText(tw);
      final tr = viewport.rectToScreen(tw.rect);
      _drawConditionPill(
        canvas,
        Offset(tr.center.dx, tr.top - 9),
        cond,
        tw.action == TripwireAction.openDoor
            ? const Color(0xFFFF9800)
            : AppTheme.redAccent,
      );
    }
  }

  String _doorConditionText(DoorDef d, int tripwireCount) {
    final parts = <String>[];
    final logicStr = d.logicMode == PlateLogicMode.or ? 'OR' : 'AND';
    if (d.linkedPlateIds.isNotEmpty || tripwireCount > 0) {
      parts.add('$logicStr(${d.linkedPlateIds.length}P+$tripwireCount TW)');
    } else {
      parts.add('NO LINK');
    }
    if (d.openInRun1) parts.add('R1:OPEN');
    if (d.phaseCompatible) parts.add('PHS');
    return parts.join(' ');
  }

  String _plateConditionText(PressurePlateDef p) {
    final parts = <String>[];
    if (p.minWeight != 1.0) {
      parts.add('w>=${_fmtNum(p.minWeight)}');
    }
    if (p.requiredDwellSeconds > 0.0) {
      parts.add('dwell ${_fmtNum(p.requiredDwellSeconds)}s');
    }
    if (p.activationDelaySeconds > 0.0) {
      parts.add('delay ${_fmtNum(p.activationDelaySeconds)}s');
    }
    final modeTag = switch (p.durationMode) {
      PlateDurationMode.whileHeld => 'HELD',
      PlateDurationMode.timed => 'TIMED ${_fmtNum(p.effectDurationSeconds)}s',
      PlateDurationMode.permanent => 'PERM',
      PlateDurationMode.semiPermanent => 'SEMI-P',
    };
    parts.add(modeTag);
    if (p.linkedTargetIds.isNotEmpty &&
        p.targetAction == PlateTargetAction.rotateArrow) {
      final deg = p.arrowRotationDelta.round();
      parts.add('rot${deg > 0 ? '+' : ''}$deg°');
    }
    return parts.join(' • ');
  }

  String _tripwireConditionText(TripwireDef tw) {
    if (tw.action == TripwireAction.openDoor) {
      final dur = tw.openDuration > 0 ? '${_fmtNum(tw.openDuration)}s' : 'perm';
      return 'TW->${tw.targetDoorId} ($dur)';
    }
    return tw.lowSensor ? 'TW RESET (LOW)' : 'TW RESET';
  }

  String _fmtNum(double v) =>
      v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');

  void _drawConditionPill(
    Canvas canvas,
    Offset center,
    String text,
    Color color,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'monospace',
          fontSize: 8.5,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final pillRect = Rect.fromCenter(
      center: center,
      width: tp.width + 8,
      height: tp.height + 4,
    );
    canvas.drawRect(
      pillRect,
      Paint()..color = const Color(0xE60A0C12),
    );
    _drawBorder(canvas, pillRect, color.withValues(alpha: 0.85), 1.0);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  MazeRect? _findTargetRect(String id) {
    for (final p in level.pits) {
      if (p.id == id) return p.rect;
    }
    for (final a in level.arrows) {
      if (a.id == id) return a.rect;
    }
    for (final t in level.tripwires) {
      if (t.id == id) return t.rect;
    }
    for (final s in level.spikes) {
      if (s.id == id) return s.rect;
    }
    for (final m in level.movingWalls) {
      if (m.id == id) return m.rect;
    }
    return null;
  }

  void _drawBorder(Canvas canvas, Rect rect, Color color, double width) {
    final border = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..isAntiAlias = false;
    canvas.drawRect(rect, border);
  }

  void _drawDashedRect(Canvas canvas, Rect r, Color color, double width) {
    _drawDashedLine(canvas, r.topLeft, r.topRight, color, width);
    _drawDashedLine(canvas, r.topRight, r.bottomRight, color, width);
    _drawDashedLine(canvas, r.bottomRight, r.bottomLeft, color, width);
    _drawDashedLine(canvas, r.bottomLeft, r.topLeft, color, width);
  }

  void _drawDashedLine(
    Canvas canvas,
    Offset a,
    Offset b,
    Color color,
    double width,
  ) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..isAntiAlias = false;
    final dx = b.dx - a.dx;
    final dy = b.dy - a.dy;
    final dist = math.sqrt(dx * dx + dy * dy);
    if (dist < 1.0) return;
    final ux = dx / dist;
    final uy = dy / dist;
    const dash = 5.0;
    const gap = 4.0;
    for (double t = 0; t < dist; t += dash + gap) {
      final t2 = math.min(t + dash, dist);
      canvas.drawLine(
        Offset(a.dx + ux * t, a.dy + uy * t),
        Offset(a.dx + ux * t2, a.dy + uy * t2),
        paint,
      );
    }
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
  bool shouldRepaint(covariant LevelEditorPainter oldDelegate) =>
      oldDelegate.level != level ||
      oldDelegate.sprites != sprites ||
      oldDelegate.selected != selected ||
      oldDelegate.selectedWaypointIndex != selectedWaypointIndex ||
      oldDelegate.snapStep != snapStep ||
      oldDelegate.hoverGrid != hoverGrid ||
      oldDelegate.previewRect != previewRect ||
      oldDelegate.pickEndMode != pickEndMode ||
      oldDelegate.permanentHighlights != permanentHighlights ||
      oldDelegate.viewport.scale != viewport.scale ||
      oldDelegate.viewport.offsetX != viewport.offsetX ||
      oldDelegate.viewport.offsetY != viewport.offsetY;
}
