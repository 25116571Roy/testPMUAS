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
    this.strength = 1.5,
    this.attachable = true,
    this.phaseCompatible = false,
    this.bouncy = false,
  });

  final String id;
  final SolidKind kind;
  final MazeRect rect;
  final double vx;
  final double vy;
  final double strength;
  final bool attachable;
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

class MovingWallHit {
  const MovingWallHit({
    required this.wallId,
    required this.nx,
    required this.ny,
    required this.vx,
    required this.vy,
    required this.attachable,
    required this.strength,
  });

  final String wallId;
  final double nx;
  final double ny;
  final double vx;
  final double vy;
  final bool attachable;
  final double strength;
}

class CollisionResult {
  const CollisionResult({
    required this.hitCount,
    required this.bounced,
    this.bouncedSolidIsBouncy = false,
    this.bounceNormalX,
    this.bounceNormalY,
    this.lastSolidKind,
    this.lastHitX,
    this.lastHitY,
    this.lastNormalX,
    this.lastNormalY,
    this.movingWallHits = const [],
  });

  final int hitCount;
  final bool bounced;
  final bool bouncedSolidIsBouncy;
  final double? bounceNormalX;
  final double? bounceNormalY;
  final SolidKind? lastSolidKind;
  final double? lastHitX;
  final double? lastHitY;
  final double? lastNormalX;
  final double? lastNormalY;
  final List<MovingWallHit> movingWallHits;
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
    EffectiveBallParams params, {
    bool canTriggerBounce = false,
    double growStrengthTolerance = 0.3,
  }) {
    var hits = 0;
    var bouncedAny = false;
    var bouncedOnBouncyPad = false;
    double? bounceNx;
    double? bounceNy;
    SolidKind? lastKind;
    double? lastHitX;
    double? lastHitY;
    double? lastNx;
    double? lastNy;
    final mwHits = <MovingWallHit>[];
    final seenMwIds = <String>{};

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

      if (bestSolid.kind == SolidKind.movingWall &&
          seenMwIds.add(bestSolid.id)) {
        mwHits.add(
          MovingWallHit(
            wallId: bestSolid.id,
            nx: bestHit.nx,
            ny: bestHit.ny,
            vx: bestSolid.vx,
            vy: bestSolid.vy,
            attachable: bestSolid.attachable,
            strength: bestSolid.strength,
          ),
        );
      }

      final nx = bestHit.nx;
      final ny = bestHit.ny;
      var solidVx = bestSolid.vx;
      var solidVy = bestSolid.vy;
      if (params.usesGrowPitRule && bestSolid.kind == SolidKind.movingWall) {
        final diff = params.mass - bestSolid.strength;
        if (diff > growStrengthTolerance) {
          // Stronger Grow halts this moving wall rather than getting batted away.
          solidVx = 0.0;
          solidVy = 0.0;
        } else if (diff.abs() <= growStrengthTolerance) {
          // Comparable mass/strength gently resists the moving wall's push.
          solidVx *= 0.35;
          solidVy *= 0.35;
        }
      }
      final rvx = ball.vx - solidVx;
      final rvy = ball.vy - solidVy;
      final vn = rvx * nx + rvy * ny;

      if (canTriggerBounce && !bouncedAny) {
        // Instant bounce trigger on any solid wall touch (preserving tangential velocity
        // & scaling rebound normal speed from incoming impact + wall velocity).
        final tx = -ny;
        final ty = nx;
        final vt = rvx * tx + rvy * ty;
        final incomingNormal = vn < 0 ? -vn : 0.0;
        final rest = bestSolid.bouncy
            ? params.bouncySurfaceRestitution
            : params.restitution;
        final kick = bestSolid.bouncy
            ? params.bouncySurfaceWallKick
            : params.normalWallKick;
        final minLaunch = bestSolid.bouncy
            ? params.bouncySurfaceMinLaunchSpeed
            : params.bounceMinLaunchSpeed;
        final launchNormal =
            math.max(minLaunch, incomingNormal * rest + kick);
        ball.vx = solidVx + launchNormal * nx + vt * tx;
        ball.vy = solidVy + launchNormal * ny + vt * ty;
        bouncedAny = true;
        bouncedOnBouncyPad = bestSolid.bouncy;
        bounceNx = nx;
        bounceNy = ny;
      } else if (vn < 0) {
        ball.vx -= vn * nx;
        ball.vy -= vn * ny;
      }

      hits++;
      lastKind = bestSolid.kind;
      lastNx = nx;
      lastNy = ny;
      lastHitX = ball.x - nx * ball.radius;
      lastHitY = ball.y - ny * ball.radius;
    }

    return CollisionResult(
      hitCount: hits,
      bounced: bouncedAny,
      bouncedSolidIsBouncy: bouncedOnBouncyPad,
      bounceNormalX: bounceNx,
      bounceNormalY: bounceNy,
      lastSolidKind: lastKind,
      lastHitX: lastHitX,
      lastHitY: lastHitY,
      lastNormalX: lastNx,
      lastNormalY: lastNy,
      movingWallHits: mwHits,
    );
  }

  /// Detects when the ball remains pinched between two opposing solids after
  /// iterative collision resolution (for example, pushed against a wall by a moving wall).
  static bool detectCrush(
    Ball ball,
    List<SolidRect> solids,
    EffectiveBallParams params, {
    double minResidualPenetration = 0.015,
  }) {
    final residualHits = <(SolidRect, CircleRectHit)>[];
    final nearContacts = <(SolidRect, CircleRectHit)>[];

    for (final s in solids) {
      if (params.isPhase && s.phaseCompatible) continue;
      final r = s.rect;
      final probeR = ball.radius + minResidualPenetration;
      if (ball.x + probeR < r.x ||
          ball.x - probeR > r.right ||
          ball.y + probeR < r.y ||
          ball.y - probeR > r.bottom) {
        continue;
      }
      final touchHit = circleVsRect(ball.x, ball.y, probeR, r);
      if (touchHit != null) {
        nearContacts.add((s, touchHit));
        final deepHit = circleVsRect(ball.x, ball.y, ball.radius, r);
        if (deepHit != null && deepHit.penetration > minResidualPenetration) {
          residualHits.add((s, deepHit));
        }
      }
    }

    if (residualHits.isEmpty) return false;
    for (final (sA, hA) in residualHits) {
      for (final (sB, hB) in nearContacts) {
        if (identical(sA, sB) || sA.id == sB.id) continue;
        final dot = hA.nx * hB.nx + hA.ny * hB.ny;
        if (dot < -0.35) {
          return true;
        }
      }
    }
    return false;
  }
}
