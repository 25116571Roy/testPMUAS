import 'dart:math' as math;

import '../maze/level_definition.dart';
import 'ball.dart';
import 'movement_config.dart';

enum SolidKind { wall, barrier, door, movingWall, bounds }

class SolidRect {
  const SolidRect({
    required this.id,
    required this.kind,
    required this.rect,
    this.vx = 0.0,
    this.vy = 0.0,
    this.phaseCompatible = false,
    this.bouncy = true,
  });

  final String id;
  final SolidKind kind;
  final MazeRect rect;
  final double vx;
  final double vy;
  final bool phaseCompatible;
  final bool bouncy;
}

class CircleRectHit {
  const CircleRectHit({
    required this.nx,
    required this.ny,
    required this.penetration,
  });

  final double nx;
  final double ny;
  final double penetration;
}

class CollisionResult {
  const CollisionResult({
    required this.hitCount,
    required this.bounced,
    this.lastSolidKind,
  });

  final int hitCount;
  final bool bounced;
  final SolidKind? lastSolidKind;
}

/// Simple, deterministic circle-vs-AABB collision detector and solver.
class CollisionSystem {
  CollisionSystem._();

  static CircleRectHit? circleVsRect(
    double cx,
    double cy,
    double r,
    MazeRect rect,
  ) {
    final px = cx.clamp(rect.x, rect.right);
    final py = cy.clamp(rect.y, rect.bottom);
    final dx = cx - px;
    final dy = cy - py;
    final d2 = dx * dx + dy * dy;
    if (d2 >= r * r) return null;
    if (d2 > 1e-12) {
      final d = math.sqrt(d2);
      return CircleRectHit(nx: dx / d, ny: dy / d, penetration: r - d);
    }
    // Center is inside rect: push out along nearest edge.
    final left = cx - rect.x;
    final right = rect.right - cx;
    final top = cy - rect.y;
    final bottom = rect.bottom - cy;
    final minEdge = math.min(math.min(left, right), math.min(top, bottom));
    if (minEdge == left) {
      return CircleRectHit(nx: -1.0, ny: 0.0, penetration: r + left);
    }
    if (minEdge == right) {
      return CircleRectHit(nx: 1.0, ny: 0.0, penetration: r + right);
    }
    if (minEdge == top) {
      return CircleRectHit(nx: 0.0, ny: -1.0, penetration: r + top);
    }
    return CircleRectHit(nx: 0.0, ny: 1.0, penetration: r + bottom);
  }

  static CollisionResult resolve(
    Ball ball,
    List<SolidRect> solids,
    EffectiveBallParams params,
  ) {
    var hits = 0;
    var bouncedAny = false;
    SolidKind? lastKind;

    for (var iter = 0; iter < 6; iter++) {
      CircleRectHit? bestHit;
      SolidRect? bestSolid;
      var bestPen = 1e-9;

      for (final s in solids) {
        if (params.isPhase && s.phaseCompatible) continue;
        final r = s.rect;
        if (ball.x + ball.radius < r.x ||
            ball.x - ball.radius > r.right ||
            ball.y + ball.radius < r.y ||
            ball.y - ball.radius > r.bottom) {
          continue;
        }
        final hit = circleVsRect(ball.x, ball.y, ball.radius, r);
        if (hit != null && hit.penetration > bestPen) {
          bestPen = hit.penetration;
          bestHit = hit;
          bestSolid = s;
        }
      }

      if (bestHit == null || bestSolid == null) break;

      ball.x += bestHit.nx * (bestHit.penetration + 1e-6);
      ball.y += bestHit.ny * (bestHit.penetration + 1e-6);

      final rvx = ball.vx - bestSolid.vx;
      final rvy = ball.vy - bestSolid.vy;
      final vn = rvx * bestHit.nx + rvy * bestHit.ny;

      if (vn < 0) {
        if (params.isBouncy && bestSolid.bouncy) {
          final k = 1.0 + params.restitution;
          ball.vx -= k * vn * bestHit.nx;
          ball.vy -= k * vn * bestHit.ny;
          if (ball.boostTimer <= 0.0 && params.boostMult > 1.0) {
            ball.vx *= params.boostMult;
            ball.vy *= params.boostMult;
            ball.boostTimer = params.boostDuration;
            ball.boostMult = params.boostMult;
          }
          bouncedAny = true;
        } else {
          ball.vx -= vn * bestHit.nx;
          ball.vy -= vn * bestHit.ny;
        }
      }

      hits++;
      lastKind = bestSolid.kind;
    }

    return CollisionResult(
      hitCount: hits,
      bounced: bouncedAny,
      lastSolidKind: lastKind,
    );
  }
}
