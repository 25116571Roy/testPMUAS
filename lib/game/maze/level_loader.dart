import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import '../mechanics/dice_effect.dart';
import 'level_definition.dart';
import 'maze_map.dart';
import 'tile.dart';

/// Loads [LevelDefinition] instances from JSON data or Flutter assets.
class LevelLoader {
  LevelLoader._();

  static Future<LevelDefinition> loadFromAsset(String assetPath) async {
    final raw = await rootBundle.loadString(assetPath);
    return fromJsonString(raw);
  }

  static LevelDefinition fromJsonString(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Level JSON root must be an object');
    }
    return fromJson(decoded);
  }

  static LevelDefinition fromJson(Map<String, dynamic> json) {
    final rowsRaw = json['grid'];
    final MazeMap mazeMap;
    if (rowsRaw is List && rowsRaw.isNotEmpty) {
      mazeMap = MazeMap.fromAsciiRows(rowsRaw.map((e) => e.toString()).toList());
    } else {
      final w = (json['width'] as num?)?.toInt() ?? 12;
      final h = (json['height'] as num?)?.toInt() ?? 16;
      mazeMap = MazeMap(
        width: w,
        height: h,
        tiles: List.generate(h, (_) => List.filled(w, TileType.floor)),
      );
    }

    final walls = <WallDef>[];
    final pits = <PitDef>[];
    MazeRect? spawnRect;
    MazeRect? exitRect;

    // Extract base tiles from MazeMap grid.
    for (var y = 0; y < mazeMap.height; y++) {
      for (var x = 0; x < mazeMap.width; x++) {
        final t = mazeMap.tileAt(x, y);
        final rect = MazeRect(x.toDouble(), y.toDouble(), 1.0, 1.0);
        switch (t) {
          case TileType.wall:
            walls.add(WallDef(id: 'grid_wall_${x}_$y', rect: rect));
          case TileType.pit:
            pits.add(PitDef(id: 'grid_pit_${x}_$y', rect: rect));
          case TileType.spawn:
            spawnRect ??= rect;
          case TileType.exit:
            exitRect ??= rect;
          case TileType.floor:
          case TileType.plate:
          case TileType.door:
          case TileType.hazard:
            break;
        }
      }
    }

    final plates = <PressurePlateDef>[];
    final doors = <DoorDef>[];
    final movingWalls = <MovingWallDef>[];
    final tripwires = <TripwireDef>[];
    final arrows = <ArrowTileDef>[];
    final checkpoints = <CheckpointDef>[];
    final diceTriggers = <DiceTriggerDef>[];

    final objectsRaw = json['objects'];
    if (objectsRaw is List) {
      var autoIdx = 1;
      for (final item in objectsRaw) {
        if (item is! Map<String, dynamic>) continue;
        final type = item['type']?.toString() ?? '';
        final id = item['id']?.toString() ?? '${type}_${autoIdx++}';
        final rect = MazeRect.fromJson(item);
        final props = (item['props'] as Map<String, dynamic>?) ?? const {};

        switch (type) {
          case 'spawn':
            spawnRect = rect;
          case 'exit':
            exitRect = rect;
          case 'wall':
          case 'barrier':
            walls.add(WallDef(
              id: id,
              rect: rect,
              phaseCompatible: props['phase'] == true || type == 'barrier',
              bouncy: props['bouncy'] as bool? ?? (type == 'wall'),
              isBarrier: type == 'barrier',
            ));
          case 'pit':
            pits.add(PitDef(
              id: id,
              rect: rect,
              crossSpeed: (props['crossSpeed'] as num?)?.toDouble() ?? 0.0,
            ));
          case 'plate':
            plates.add(PressurePlateDef(
              id: id,
              rect: rect,
              minWeight: (props['minWeight'] as num?)?.toDouble() ?? 1.0,
              requiredDwellSeconds:
                  (props['requiredDwell'] as num?)?.toDouble() ?? 0.0,
              label: props['label']?.toString(),
            ));
          case 'door':
            final linkedRaw = props['plates'];
            final linked = linkedRaw is List
                ? linkedRaw.map((e) => e.toString()).toList()
                : <String>[];
            doors.add(DoorDef(
              id: id,
              rect: rect,
              linkedPlateIds: List.unmodifiable(linked),
              phaseCompatible: props['phase'] == true,
              openInRun1: props['openInRun1'] == true,
            ));
          case 'mwall':
            movingWalls.add(MovingWallDef(
              id: id,
              rect: rect,
              toX: (props['toX'] as num?)?.toDouble() ?? rect.x,
              toY: (props['toY'] as num?)?.toDouble() ?? rect.y,
              speed: (props['speed'] as num?)?.toDouble() ?? 2.0,
              duration: (props['duration'] as num?)?.toDouble() ?? 0.0,
              pause: (props['pause'] as num?)?.toDouble() ?? 0.5,
              phaseCompatible: props['phase'] == true,
              bouncy: props['bouncy'] as bool? ?? true,
            ));
          case 'tripwire':
            final actionStr = props['action']?.toString() ?? 'reset';
            tripwires.add(TripwireDef(
              id: id,
              rect: rect,
              action: actionStr == 'door'
                  ? TripwireAction.openDoor
                  : TripwireAction.reset,
              targetDoorId: props['target']?.toString() ?? '',
              openDuration: (props['duration'] as num?)?.toDouble() ?? 0.0,
              lowSensor: props['lowSensor'] == true,
            ));
          case 'arrow':
            arrows.add(ArrowTileDef(
              id: id,
              rect: rect,
              angleDegrees: props['angle'] is num
                  ? (props['angle'] as num).toDouble()
                  : ArrowTileDef.parseDirection(props['dir']?.toString()),
              force: (props['force'] as num?)?.toDouble() ?? 30.0,
            ));
          case 'checkpoint':
            checkpoints.add(CheckpointDef(id: id, rect: rect));
          case 'trigger':
            final modeStr = props['mode']?.toString() ?? 'sequence';
            diceTriggers.add(DiceTriggerDef(
              id: id,
              rect: rect,
              mode: modeStr == 'fixed'
                  ? DiceTriggerMode.fixed
                  : DiceTriggerMode.sequence,
              fixedEffect: DiceEffect.fromName(props['effect']?.toString()),
              once: props['once'] as bool? ?? true,
            ));
        }
      }
    }

    final hintsRaw = json['tutorialHints'];
    final hints = hintsRaw is List
        ? hintsRaw.map((e) => e.toString()).toList()
        : const <String>[];

    return LevelDefinition(
      id: json['id']?.toString() ?? 'level_custom',
      order: (json['order'] as num?)?.toInt() ?? 1,
      name: json['name']?.toString() ?? 'Untitled Chamber',
      subtitle: json['subtitle']?.toString() ?? '',
      mazeMap: mazeMap,
      spawnRect: spawnRect ?? const MazeRect(1, 1, 1, 1),
      exitRect: exitRect ??
          MazeRect(
            (mazeMap.width - 2).toDouble(),
            (mazeMap.height - 2).toDouble(),
            1,
            1,
          ),
      walls: List.unmodifiable(walls),
      pits: List.unmodifiable(pits),
      plates: List.unmodifiable(plates),
      doors: List.unmodifiable(doors),
      movingWalls: List.unmodifiable(movingWalls),
      tripwires: List.unmodifiable(tripwires),
      arrows: List.unmodifiable(arrows),
      checkpoints: List.unmodifiable(checkpoints),
      diceTriggers: List.unmodifiable(diceTriggers),
      diceSequence:
          DiceSequenceConfig.fromJson(json['sequence'] as Map<String, dynamic>?),
      tutorialHints: List.unmodifiable(hints),
    );
  }
}
