import '../game/maze/level_definition.dart';
import '../game/maze/level_loader.dart';

class LevelEntry {
  const LevelEntry({
    required this.id,
    required this.order,
    required this.name,
    required this.subtitle,
    required this.assetPath,
  });

  final String id;
  final int order;
  final String name;
  final String subtitle;
  final String assetPath;
}

/// Registry of the three handcrafted MVP levels.
class LevelCatalog {
  LevelCatalog._();

  static const List<LevelEntry> entries = [
    LevelEntry(
      id: 'level_1_tutorial',
      order: 1,
      name: 'Chamber 01: First Echo',
      subtitle: 'Controls, recording & ghost plates',
      assetPath: 'assets/levels/level_1_tutorial.json',
    ),
    LevelEntry(
      id: 'level_2_attic',
      order: 2,
      name: 'Chamber 02: The Attic',
      subtitle: 'Shrink gaps, Bounce & pits',
      assetPath: 'assets/levels/level_2_attic.json',
    ),
    LevelEntry(
      id: 'level_3_cellar',
      order: 3,
      name: 'Chamber 03: The Cellar',
      subtitle: 'Sensors, arrows, moving wall & Phase',
      assetPath: 'assets/levels/level_3_cellar.json',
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
