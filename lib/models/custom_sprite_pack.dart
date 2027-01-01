import 'package:flutter/material.dart';

import '../app/theme.dart';
import '../game/sprite_atlas.dart';

/// Groups customizable game sprites into clear sections for the Custom Sprites UI.
enum SpriteCategory {
  actors('Balls & Ghost', Icons.circle_outlined),
  tiles('Tiles', Icons.grid_on),
  objects('Puzzle Objects', Icons.widgets_outlined);

  const SpriteCategory(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Metadata describing one customizable sprite slot backed by a canonical asset key.
class SpriteSlot {
  const SpriteSlot({
    required this.assetPath,
    required this.title,
    required this.subtitle,
    required this.category,
    required this.accentColor,
    this.isCircular = false,
  });

  final String assetPath;
  final String title;
  final String subtitle;
  final SpriteCategory category;
  final Color accentColor;

  /// Whether custom photos in this slot should be masked as a circle with a ring.
  final bool isCircular;

  /// Safe filename slug for saving cropped local PNG overrides.
  String get fileSlug => assetPath
      .replaceAll('assets/sprite/', '')
      .replaceAll('.png', '')
      .replaceAll(RegExp(r'[^a-zA-Z0-9]+'), '_');
}

/// Complete catalog of customizable in-game sprites matching [SpriteAssetPaths].
class SpriteSlotCatalog {
  SpriteSlotCatalog._();

  static const List<SpriteSlot> all = [
    // Balls & Ghost
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallNormal,
      title: 'Normal Ball',
      subtitle: 'Run 1 & asleep Run 2 base form',
      category: SpriteCategory.actors,
      accentColor: AppTheme.cyanAccent,
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallSticky,
      title: 'Sticky (#1) Ball',
      subtitle: 'Clings to moving walls, ignores arrows',
      category: SpriteCategory.actors,
      accentColor: Color(0xFF9CCC65),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallShrink,
      title: 'Shrink (#2) Ball',
      subtitle: 'Small & light, immune to tripwires',
      category: SpriteCategory.actors,
      accentColor: Color(0xFFFFD54F),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallGlide,
      title: 'Glide (#3) Ball',
      subtitle: 'Low friction & arrow chains',
      category: SpriteCategory.actors,
      accentColor: Color(0xFF80DEEA),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallGrow,
      title: 'Grow (#4) Ball',
      subtitle: 'Heavyweight, resists walls & 1xN pits',
      category: SpriteCategory.actors,
      accentColor: Color(0xFFEF5350),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallBounce,
      title: 'Bounce (#5) Ball',
      subtitle: 'Wall rebound + jump immunity arc',
      category: SpriteCategory.actors,
      accentColor: Color(0xFFFF8A50),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorBallPhase,
      title: 'Phase (#6) Ball',
      subtitle: 'Passes through phase barriers',
      category: SpriteCategory.actors,
      accentColor: Color(0xFFBA68C8),
      isCircular: true,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.actorGhost,
      title: 'Run 2 Ghost',
      subtitle: 'Recorded Run 1 echo companion',
      category: SpriteCategory.actors,
      accentColor: AppTheme.cyanAccent,
      isCircular: true,
    ),

    // Tiles
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileFloorA,
      title: 'Floor Tile A',
      subtitle: 'Even checkerboard chamber floor',
      category: SpriteCategory.tiles,
      accentColor: Color(0xFF64748B),
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileFloorB,
      title: 'Floor Tile B',
      subtitle: 'Odd checkerboard chamber floor',
      category: SpriteCategory.tiles,
      accentColor: Color(0xFF475569),
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileWall,
      title: 'Solid Wall',
      subtitle: 'Standard maze boundary & wall blocks',
      category: SpriteCategory.tiles,
      accentColor: Color(0xFF94A3B8),
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tilePit,
      title: 'Hazard Pit',
      subtitle: 'Bottomless pit trap',
      category: SpriteCategory.tiles,
      accentColor: AppTheme.redAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileSpawn,
      title: 'Spawn Pad',
      subtitle: 'Chamber starting tile',
      category: SpriteCategory.tiles,
      accentColor: AppTheme.greenAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileExit,
      title: 'Exit Portal',
      subtitle: 'Chamber completion goal',
      category: SpriteCategory.tiles,
      accentColor: AppTheme.greenAccent,
    ),

    // Puzzle Objects
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileMovingWall,
      title: 'Moving Wall',
      subtitle: 'Patrolling ferry / crusher wall',
      category: SpriteCategory.objects,
      accentColor: AppTheme.orangeAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileBarrierPhase,
      title: 'Phase Barrier',
      subtitle: 'Passable only by Phase (#6)',
      category: SpriteCategory.objects,
      accentColor: AppTheme.purpleAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileDoorClosed,
      title: 'Door (Closed)',
      subtitle: 'Locked puzzle door',
      category: SpriteCategory.objects,
      accentColor: AppTheme.orangeAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileDoorOpen,
      title: 'Door (Open)',
      subtitle: 'Unlocked door threshold',
      category: SpriteCategory.objects,
      accentColor: AppTheme.greenAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tilePlateIdle,
      title: 'Plate (Idle)',
      subtitle: 'Unpressed pressure plate',
      category: SpriteCategory.objects,
      accentColor: AppTheme.amberAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tilePlatePressed,
      title: 'Plate (Pressed)',
      subtitle: 'Activated pressure plate',
      category: SpriteCategory.objects,
      accentColor: AppTheme.greenAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tilePlateHeavy,
      title: 'Heavy Plate',
      subtitle: 'Requires Grow (#4) mass',
      category: SpriteCategory.objects,
      accentColor: AppTheme.redAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileArrowRight,
      title: 'Arrow Pad',
      subtitle: 'Directional boost tile (rotated by angle)',
      category: SpriteCategory.objects,
      accentColor: Color(0xFF38BDF8),
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileTripwire,
      title: 'Laser / Tripwire',
      subtitle: 'Standard sensor or laser hazard',
      category: SpriteCategory.objects,
      accentColor: AppTheme.redAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileTripwireLow,
      title: 'Low Laser Sensor',
      subtitle: 'Low-mounted tripwire hazard',
      category: SpriteCategory.objects,
      accentColor: AppTheme.redAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileCheckpointIdle,
      title: 'Checkpoint (Idle)',
      subtitle: 'Inactive rewind anchor',
      category: SpriteCategory.objects,
      accentColor: AppTheme.cyanAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileCheckpointActive,
      title: 'Checkpoint (Active)',
      subtitle: 'Saved rewind anchor',
      category: SpriteCategory.objects,
      accentColor: AppTheme.greenAccent,
    ),
    SpriteSlot(
      assetPath: SpriteAssetPaths.tileDiceTrigger,
      title: 'Dice Tile Base',
      subtitle: 'Underlay for authored & placed dice pads',
      category: SpriteCategory.objects,
      accentColor: AppTheme.amberAccent,
    ),
  ];

  static final Map<String, SpriteSlot> byPath = {
    for (final s in all) s.assetPath: s,
  };

  static List<SpriteSlot> forCategory(SpriteCategory category) =>
      all.where((s) => s.category == category).toList(growable: false);
}

/// Immutable global custom sprite override configuration persisted locally.
class CustomSpritePack {
  CustomSpritePack({
    Map<String, String> customPaths = const {},
    this.enabled = true,
  }) : customPaths = Map.unmodifiable(customPaths);

  /// Maps canonical `SpriteAssetPaths.*` key to a cropped local PNG file path.
  final Map<String, String> customPaths;

  /// Global toggle allowing instant switch back to original sprites without deleting files.
  final bool enabled;

  int get customCount => customPaths.length;

  bool get hasAnyCustom => customPaths.isNotEmpty;

  String? customFileFor(String assetPath) => customPaths[assetPath];

  /// Active overrides passed to [SpriteAtlas.loadAll] when [enabled] is true.
  Map<String, String> get effectiveOverrides =>
      enabled ? customPaths : const {};

  CustomSpritePack withSlot(String assetPath, String localFilePath) {
    final next = Map<String, String>.from(customPaths);
    next[assetPath] = localFilePath;
    return CustomSpritePack(customPaths: next, enabled: enabled);
  }

  CustomSpritePack withoutSlot(String assetPath) {
    if (!customPaths.containsKey(assetPath)) return this;
    final next = Map<String, String>.from(customPaths)..remove(assetPath);
    return CustomSpritePack(customPaths: next, enabled: enabled);
  }

  CustomSpritePack withEnabled(bool value) =>
      CustomSpritePack(customPaths: customPaths, enabled: value);

  CustomSpritePack cleared() => CustomSpritePack(customPaths: const {}, enabled: enabled);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! CustomSpritePack || other.enabled != enabled) return false;
    if (other.customPaths.length != customPaths.length) return false;
    for (final entry in customPaths.entries) {
      if (other.customPaths[entry.key] != entry.value) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
        enabled,
        Object.hashAllUnordered(
          customPaths.entries.map((e) => Object.hash(e.key, e.value)),
        ),
      );
}
