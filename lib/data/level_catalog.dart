import '../game/maze/level_definition.dart';
import '../game/maze/level_loader.dart';

class LevelEntry {
  const LevelEntry({
    required this.id,
    required this.order,
    required this.name,
    required this.subtitle,
    required this.assetPath,
    this.code = '',
  });

  final String id;
  final int order;
  final String name;
  final String subtitle;
  final String assetPath;
  final String code;

  String get displayCode =>
      code.isNotEmpty ? code : (order < 10 ? '0$order' : '$order');
}

/// Registry of all handcrafted chambers (`01`, `1B`, `2A–6C`, `07–15`).
class LevelCatalog {
  LevelCatalog._();

  static const List<LevelEntry> entries = [
    LevelEntry(
      id: 'level_1_first_loop',
      order: 1,
      code: '01',
      name: 'Chamber 01: First Loop',
      subtitle: 'Two-run recording, ghost plate & door basics',
      assetPath: 'assets/levels/level_1_first_loop.json',
    ),
    LevelEntry(
      id: 'level_1b_dice_toybox',
      order: 2,
      code: '1B',
      name: 'Chamber 1B: Dice Toybox',
      subtitle: 'Interactive sandbox: place dice in Run 1 & test faces in Run 2',
      assetPath: 'assets/levels/level_1b_dice_toybox.json',
    ),
    LevelEntry(
      id: 'level_2a_sticky_hands',
      order: 3,
      code: '2A',
      name: 'Chamber 2A: Sticky Hands',
      subtitle: 'Sticky (#1) attaches to moving walls & ignores arrow winds',
      assetPath: 'assets/levels/level_2a_sticky_hands.json',
    ),
    LevelEntry(
      id: 'level_2b_sticky_situation',
      order: 4,
      code: '2B',
      name: 'Chamber 2B: Sticky Situation',
      subtitle: 'Stick to the moving bridge to cross the 5x2 pit safely',
      assetPath: 'assets/levels/level_2b_sticky_situation.json',
    ),
    LevelEntry(
      id: 'level_2c_ghost_ferry',
      order: 5,
      code: '2C',
      name: 'Chamber 2C: Ghost Ferry',
      subtitle: 'Sticky bridge ride + Ghost-held plate gate',
      assetPath: 'assets/levels/level_2c_ghost_ferry.json',
    ),
    LevelEntry(
      id: 'level_3a_slip_and_boost',
      order: 6,
      code: '3A',
      name: 'Chamber 3A: Slip & Boost',
      subtitle: 'Glide (#3) gets boosted by moving walls & chains arrows',
      assetPath: 'assets/levels/level_3a_slip_and_boost.json',
    ),
    LevelEntry(
      id: 'level_3b_keep_rolling',
      order: 7,
      code: '3B',
      name: 'Chamber 3B: Beat the Laser',
      subtitle: 'Glide (#3) arrow chaining + coasting through timed Door D1',
      assetPath: 'assets/levels/level_3b_keep_rolling.json',
    ),
    LevelEntry(
      id: 'level_3c_corner_slingshot',
      order: 8,
      code: '3C',
      name: 'Chamber 3C: Corner Slingshot',
      subtitle: 'Glide arrow chain + Ghost rotating a corner arrow into exit',
      assetPath: 'assets/levels/level_3c_corner_slingshot.json',
    ),
    LevelEntry(
      id: 'level_4a_heavyweight',
      order: 9,
      code: '4A',
      name: 'Chamber 4A: Heavyweight',
      subtitle: 'Grow (#4) stops weak moving walls & presses heavy plates',
      assetPath: 'assets/levels/level_4a_heavyweight.json',
    ),
    LevelEntry(
      id: 'level_4b_pit_shapes',
      order: 10,
      code: '4B',
      name: 'Chamber 4B: Pit Geometry',
      subtitle: 'Grow (#4) rule: width=1 OR height=1 is safe; 2x2 is fatal',
      assetPath: 'assets/levels/level_4b_pit_shapes.json',
    ),
    LevelEntry(
      id: 'level_4c_bigger_problems',
      order: 11,
      code: '4C',
      name: 'Chamber 4C: Bigger Problems',
      subtitle: 'Combine Grow (#4) wall strength, heavy plate & 5x1 pit',
      assetPath: 'assets/levels/level_4c_bigger_problems.json',
    ),
    LevelEntry(
      id: 'level_5a_mousehole_laser',
      order: 12,
      code: '5A',
      name: 'Chamber 5A: Mousehole & Laser',
      subtitle: 'Shrink (#2) squeezes 0.4-cell cracks & passes tripwires',
      assetPath: 'assets/levels/level_5a_mousehole_laser.json',
    ),
    LevelEntry(
      id: 'level_5b_narrow_way',
      order: 13,
      code: '5B',
      name: 'Chamber 5B: Too Light to Click',
      subtitle: 'Shrink (#2) low mass (0.4) fails P1 — plan Ghost timing',
      assetPath: 'assets/levels/level_5b_narrow_way.json',
    ),
    LevelEntry(
      id: 'level_5c_wind_squeeze',
      order: 14,
      code: '5C',
      name: 'Chamber 5C: Wind Tunnel Squeeze',
      subtitle: 'Light Shrink (#2) rockets on arrows through timed gate & crack',
      assetPath: 'assets/levels/level_5c_wind_squeeze.json',
    ),
    LevelEntry(
      id: 'level_6a_first_ricochet',
      order: 15,
      code: '6A',
      name: 'Chamber 6A: First Ricochet',
      subtitle: 'Bounce (#5) rebounds off any wall with 0.4s pit immunity',
      assetPath: 'assets/levels/level_6a_first_ricochet.json',
    ),
    LevelEntry(
      id: 'level_6b_cooldown_rhythm',
      order: 16,
      code: '6B',
      name: 'Chamber 6B: Ping, Wait, Pong',
      subtitle: 'Time two Bounce (#5) wall hops across separated pits',
      assetPath: 'assets/levels/level_6b_cooldown_rhythm.json',
    ),
    LevelEntry(
      id: 'level_6c_velocity_slingshot',
      order: 17,
      code: '6C',
      name: 'Chamber 6C: Velocity Slingshot',
      subtitle: '2-Dice Combo: Glide (#3) arrow speed -> Bounce (#5) launch',
      assetPath: 'assets/levels/level_6c_velocity_slingshot.json',
    ),
    LevelEntry(
      id: 'level_7_through_the_barrier',
      order: 18,
      code: '07',
      name: 'Chamber 07: Through the Barrier',
      subtitle: 'Phase (#6) passes only the purple phase barrier',
      assetPath: 'assets/levels/level_7_through_the_barrier.json',
    ),
    LevelEntry(
      id: 'level_8_three_keys',
      order: 19,
      code: '08',
      name: 'Chamber 08: Three Keys',
      subtitle: 'Anchor (1->4), Shrink (2), & Glide (3) unlock three wing latches',
      assetPath: 'assets/levels/level_8_three_keys.json',
    ),
    LevelEntry(
      id: 'level_9_the_long_safe_way',
      order: 20,
      code: '09',
      name: 'Chamber 09: The Long Safe Way',
      subtitle: 'Long Slingshot (2->3), Phase (6), & Grow (4) wings around Hub 2x2 pit',
      assetPath: 'assets/levels/level_9_the_long_safe_way.json',
    ),
    LevelEntry(
      id: 'level_10_a_wall_that_helps',
      order: 21,
      code: '10',
      name: 'Chamber 10: A Wall That Helps',
      subtitle: 'Sticky rides the ferry wall, Glide is launched by the plunger',
      assetPath: 'assets/levels/level_10_a_wall_that_helps.json',
    ),
    LevelEntry(
      id: 'level_11_weight_of_a_ghost',
      order: 22,
      code: '11',
      name: 'Chamber 11: The Weight of a Ghost',
      subtitle: 'Hold two Ghost dwell plates in sequence + Grow heavy plate',
      assetPath: 'assets/levels/level_11_weight_of_a_ghost.json',
    ),
    LevelEntry(
      id: 'level_12_dont_stop_here',
      order: 23,
      code: '12',
      name: 'Chamber 12: Don\'t Stop Here',
      subtitle: 'Glide (#3) beats timed door D_RACE, Sticky (#1) brakes past wind',
      assetPath: 'assets/levels/level_12_dont_stop_here.json',
    ),
    LevelEntry(
      id: 'level_13_very_narrow_escape',
      order: 24,
      code: '13',
      name: 'Chamber 13: A Very Narrow Escape',
      subtitle: 'Shrink (#2) fits slit + laser, Grow (#4) presses HVY & 5x1 pit',
      assetPath: 'assets/levels/level_13_very_narrow_escape.json',
    ),
    LevelEntry(
      id: 'level_14_bounce_is_the_key',
      order: 25,
      code: '14',
      name: 'Chamber 14: The Bounce Is the Key',
      subtitle: 'Time two Bounce (#5) 0.4s arcs over hazard winds & separated pits',
      assetPath: 'assets/levels/level_14_bounce_is_the_key.json',
    ),
    LevelEntry(
      id: 'level_15_the_wrong_profile',
      order: 26,
      code: '15',
      name: 'Chamber 15: The Wrong Profile',
      subtitle: 'Grow crosses the 5x1 pit, but only Shrink fits the 0.4 exit slit',
      assetPath: 'assets/levels/level_15_the_wrong_profile.json',
    ),
  ];

  static LevelEntry? entryById(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  static LevelEntry? nextAfter(int order) {
    for (final e in entries) {
      if (e.order == order + 1) return e;
    }
    return null;
  }

  static Future<LevelDefinition> loadLevel(LevelEntry entry) {
    return LevelLoader.loadFromAsset(entry.assetPath);
  }
}
