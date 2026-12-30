import 'package:flutter/material.dart';

/// The sentient six-sided die's deterministic physical profiles.
///
/// Mapping follows `GameConcept/Ball_Mechanics.md`:
/// 1 = Sticky, 2 = Shrink, 3 = Glide, 4 = Grow, 5 = Bounce, 6 = Phase.
enum DiceEffect {
  none,
  sticky,
  shrink,
  glide,
  grow,
  bounce,
  phase;

  String get displayName => switch (this) {
        DiceEffect.none => 'Normal',
        DiceEffect.sticky => 'Sticky',
        DiceEffect.shrink => 'Shrink',
        DiceEffect.glide => 'Glide',
        DiceEffect.grow => 'Grow',
        DiceEffect.bounce => 'Bounce',
        DiceEffect.phase => 'Phase',
      };

  String get shortCode => switch (this) {
        DiceEffect.none => 'NRM',
        DiceEffect.sticky => 'STK',
        DiceEffect.shrink => 'SHK',
        DiceEffect.glide => 'GLD',
        DiceEffect.grow => 'GRW',
        DiceEffect.bounce => 'BNC',
        DiceEffect.phase => 'PHS',
      };

  String get shortDescription => switch (this) {
        DiceEffect.none => 'Normal lab creature (Speed 3, Friction 3)',
        DiceEffect.sticky => 'Attaches to moving walls, ignores arrows',
        DiceEffect.shrink => 'Small & light, immune to tripwires',
        DiceEffect.glide => 'Low friction, wall boost & arrow chains',
        DiceEffect.grow => 'Heavy, resists walls & crosses 1xN pits',
        DiceEffect.bounce => 'Rebounds + 24f pit/arrow immunity',
        DiceEffect.phase => 'Passes phase-tagged barriers & doors',
      };

  int get pipCount => switch (this) {
        DiceEffect.none => 0,
        DiceEffect.sticky => 1,
        DiceEffect.shrink => 2,
        DiceEffect.glide => 3,
        DiceEffect.grow => 4,
        DiceEffect.bounce => 5,
        DiceEffect.phase => 6,
      };

  Color get color => switch (this) {
        DiceEffect.none => const Color(0xFF4FC3F7),
        DiceEffect.sticky => const Color(0xFF9CCC65),
        DiceEffect.shrink => const Color(0xFFFFD54F),
        DiceEffect.glide => const Color(0xFF80DEEA),
        DiceEffect.grow => const Color(0xFFEF5350),
        DiceEffect.bounce => const Color(0xFFFF8A50),
        DiceEffect.phase => const Color(0xFFBA68C8),
      };

  /// All playable six dice-face profiles in face order (1..6).
  static const List<DiceEffect> allFaces = [
    DiceEffect.sticky,
    DiceEffect.shrink,
    DiceEffect.glide,
    DiceEffect.grow,
    DiceEffect.bounce,
    DiceEffect.phase,
  ];

  static DiceEffect fromName(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    return DiceEffect.values.firstWhere(
      (e) => e.name == normalized,
      orElse: () => DiceEffect.none,
    );
  }

  static DiceEffect fromFace(int face) {
    return switch (face) {
      1 => DiceEffect.sticky,
      2 => DiceEffect.shrink,
      3 => DiceEffect.glide,
      4 => DiceEffect.grow,
      5 => DiceEffect.bounce,
      6 => DiceEffect.phase,
      _ => DiceEffect.none,
    };
  }
}

/// A dice-changing tile placed by the player during Run 1 and active in Run 2.
class PlacedDiceTile {
  const PlacedDiceTile({
    required this.id,
    required this.tileX,
    required this.tileY,
    required this.effect,
    required this.order,
    required this.placedAtTick,
    this.triggerOnce = true,
  });

  final String id;
  final int tileX;
  final int tileY;
  final DiceEffect effect;
  final int order;
  final int placedAtTick;
  final bool triggerOnce;

  int get face => effect.pipCount;

  bool containsPoint(double x, double y) =>
      x >= tileX && x < tileX + 1.0 && y >= tileY && y < tileY + 1.0;

  bool overlapsCircle(double cx, double cy, double r) {
    final px = cx.clamp(tileX.toDouble(), tileX + 1.0);
    final py = cy.clamp(tileY.toDouble(), tileY + 1.0);
    final dx = cx - px;
    final dy = cy - py;
    return dx * dx + dy * dy < r * r;
  }
}
